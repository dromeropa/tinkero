#!/usr/bin/env python3
"""The usage readers: omarchy-agent-usage-*, collectors.open_json and omarchy-agent-usage-update. A server
on this machine stands for every provider and stub programs for codex, agy, gh and the keyring. Every
sign-in is invented and holds the word TkSecret. A second server stands for the rest of the network: the
readers have it as their proxy, so what they ask anywhere else is written down there and goes nowhere."""
import base64
import concurrent.futures
import http.server
import importlib.util
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import unittest.mock
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESKTOP = os.path.join(ROOT, "desktop")
BIN = os.path.join(DESKTOP, "bin")
VARIABLE = "OMARCHY_AGENT_USAGE_TEST_URL"
SECRET = "TkSecret"
NOW = time.time()
SOON = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW + 7200))
HTML = "<!DOCTYPE html><html><head><title>500</title></head><body>Author: nobody. <b>Server Error</b></body></html>"

# The reader, and the longest it may take when nothing answers. agy has two ways to ask.
READERS = {"claude": 10, "codex": 11, "grok": 8, "cursor": 20, "copilot": 6, "muse": 10, "agy": 20, "agy-pi": 8, "opencode": 10, "qwen": 5}
BY_HTTP = [r for r in READERS if r not in ("codex", "agy", "qwen")]
LIMITED = [r for r in READERS if r != "qwen"]
# Where each one asks when no test has moved it.
HOSTS = {"claude": "api.anthropic.com", "grok": "cli-chat-proxy.grok.com", "cursor": "api2.cursor.sh", "copilot": "api.github.com",
         "muse": "api.meta.ai", "agy-pi": "daily-cloudcode-pa.googleapis.com", "opencode": "opencode.ai"}
QUOTA = {"groups": [{"displayName": "Gemini", "buckets": [{"window": "5h", "remainingFraction": 0.5, "resetTime": SOON}]}]}
# A good answer by the end of its path. The first limit is half used in each.
GOOD = {
    "/api/oauth/usage": {"five_hour": {"utilization": 50, "resets_at": SOON}, "seven_day": {"utilization": 20, "resets_at": SOON},
                         "limits": [{"kind": "weekly_scoped", "percent": 75, "resets_at": SOON, "scope": {"model": {"display_name": "Fable"}}}]},
    "/v1/billing": {"config": {"currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY", "end": SOON}, "creditUsagePercent": 50}},
    "/GetCurrentPeriodUsage": {"billingCycleEnd": str(int(NOW + 7200) * 1000), "planUsage": {"totalPercentUsed": 50}},
    "/GetPlanInfo": {"planInfo": {"planName": "Pro"}},
    "/GetAggregatedUsageEvents": {"aggregations": [{"modelIntent": "m", "inputTokens": "10", "outputTokens": "5"}]},
    "/copilot_internal/user": {"copilot_plan": "individual", "quota_reset_date_utc": SOON,
                               "quota_snapshots": {"premium_interactions": {"entitlement": 1000, "remaining": 500}}},
    "/muse-code/key": {"is_subs_active": True, "subs_tier_name": "Plus",
                       "subs_usage": {"window": {"used_percent": 50, "window_duration_mins": 300, "resets_at": int(NOW + 7200)}}},
    ":loadCodeAssist": {"paidTier": {"name": "Google AI Pro"}, "cloudaicompanionProject": "project"},
    ":retrieveUserQuotaSummary": QUOTA,
    ":retrieveUserQuota": {"buckets": []},
    "/zen/go/v1/usage": {"usage": {"rolling": {"percent": 50, "resetsAt": SOON}}},
}

CODEX = {"rateLimits": {"planType": "plus", "primary": {"usedPercent": 50, "windowDurationMins": 300, "resetsAt": int(NOW + 7200)}}}

# codex, agy, gh and secret-tool: each writes down that it was started, and $MODE is how it goes.
STUB = r'''#!/usr/bin/python3
import json, os, sys, time
name, mode = os.path.basename(sys.argv[0]), os.environ.get("MODE", "good")
open(os.environ["CALLS"], "a").write(" ".join([name] + sys.argv[1:]) + "\n")
if name == "secret-tool": sys.exit(1)
if name == "gh": print("TkSecret-copilot"); sys.exit()
shape = os.environ.get("SHAPE")
if name == "agy":
  if mode == "silent": time.sleep(60)
  if mode == "500": print(json.dumps({"status": "ERROR", "error": "500 Internal Server Error"})); sys.exit(1)
  print(shape if shape else json.dumps({"status": "SUCCESS", "command": {"data": json.loads(os.environ["QUOTA"])}})); sys.exit()
for line in sys.stdin:
  ask = json.loads(line)
  if "id" not in ask: continue
  answer = {"result": {}}
  if ask["method"] == "account/rateLimits/read":
    if mode == "silent": time.sleep(60)
    failed = "failed to fetch codex rate limits: "
    if mode == "500": answer = {"error": {"code": -32603, "message": failed + "GET https://chatgpt.com/backend-api/wham/usage failed: 500 Internal Server Error; content-type=text/html; body=" + os.environ["HTML"]}}
    elif mode == "401": answer = {"error": {"code": -32603, "message": failed + "GET https://chatgpt.com/backend-api/wham/usage failed: 401 Unauthorized; content-type=text/html; body=no"}}
    elif mode == "unreachable": answer = {"error": {"code": -32603, "message": failed + "error sending request for url (https://chatgpt.com/backend-api/wham/usage)"}}
    else: answer = {"result": json.loads(os.environ["CODEX"])}
    if shape: answer = {"result": json.loads(shape)}
  print(json.dumps({"id": ask["id"], **answer}), flush=True)
'''


# Starting Python, its modules and a reader takes half a second, hundreds of times over. This one process has them
# loaded and forks a reader for each run: a line on its input is one run, a line of its output how that one ended.
# The tests of omarchy-agent-usage-update start the readers as they are.
STARTER = r'''
import argparse, json, os, sys, traceback, types
where, *files = sys.argv[1:]
sys.path.insert(0, where)
import collectors
del sys.modules["collectors"]
sys.path.remove(where)
code = {file: compile(open(file).read(), file, "exec") for file in files}
for line in sys.stdin:
  run = json.loads(line)
  if os.fork(): continue
  child = os.fork()
  if child:
    status = os.waitstatus_to_exitcode(os.waitpid(child, 0)[1])
    os.write(1, (json.dumps([run["id"], status]) + "\n").encode())
    os._exit(0)
  for fd, path in ((0, "/dev/null"), (1, run["out"]), (2, run["err"])):
    os.dup2(os.open(path, os.O_RDWR | os.O_CREAT | os.O_TRUNC, 0o600), fd)
  os.environ.clear()
  os.environ.update(run["env"])
  sys.argv = run["argv"]
  main = sys.modules["__main__"] = types.ModuleType("__main__")
  main.__file__ = sys.argv[0]
  status = 0
  try:
    exec(code[sys.argv[0]], main.__dict__)
  except SystemExit as end:
    status = end.code or 0
  except BaseException:
    traceback.print_exc()
    status = 1
  sys.stdout.flush()
  sys.stderr.flush()
  os._exit(status)
'''


class Starter:
    def __init__(self):
        readers = [f"{BIN}/omarchy-agent-usage-{r}" for r in READERS if r != "agy-pi"]
        self.process = subprocess.Popen([sys.executable, "-B", "-c", STARTER, f"{DESKTOP}/shell/plugins/agents", *readers], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.lock, self.waiting, self.count = threading.Lock(), {}, 0
        self.listener = threading.Thread(target=self.listen, daemon=True)
        self.listener.start()

    def listen(self):
        for line in self.process.stdout:
            number, status = json.loads(line)
            self.waiting.pop(number).put(status)

    def run(self, argv, env, folder):
        """(status, standard output, standard error)"""
        answer = queue.Queue()
        with self.lock:
            self.count += 1
            number, out, err = self.count, f"{folder}/out{self.count}", f"{folder}/err{self.count}"
            self.waiting[number] = answer
            self.process.stdin.write(json.dumps({"id": number, "argv": argv, "env": env, "out": out, "err": err}) + "\n")
            self.process.stdin.flush()
        status = answer.get(timeout=100)
        with open(out) as handle, open(err) as errors:
            return status, handle.read(), errors.read()

    def stop(self):
        self.process.stdin.close()
        self.process.wait(10)
        self.listener.join(10)
        self.process.stdout.close()


def setUpModule():
    global STARTED
    STARTED = Starter()


def tearDownModule():
    STARTED.stop()


class Server:
    """A provider on this machine. `mode` says how it answers; `asked` holds every request."""

    def __init__(self, mode="good", **options):
        self.mode, self.options, self.asked, self.over = mode, options, [], threading.Event()
        outer = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *_):
                pass

            def answer(self):
                body = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
                outer.asked.append((self.command, self.path, dict(self.headers), body))
                try:
                    outer.reply(self)
                except OSError:
                    pass

            do_GET = do_POST = do_CONNECT = answer

        self.http = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.http.daemon_threads = True
        self.http.block_on_close = False
        self.url = f"http://127.0.0.1:{self.http.server_address[1]}"
        threading.Thread(target=self.http.serve_forever, args=(0.05,), daemon=True).start()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.over.set()
        self.http.shutdown()
        self.http.server_close()

    def send(self, handler, status, body, headers=()):
        handler.send_response(status)
        for name, value in headers:
            handler.send_header(name, value)
        handler.send_header("Content-Length", str(len(body)))
        handler.end_headers()
        handler.wfile.write(body)

    def reply(self, handler):
        mode, options = self.mode, self.options
        if handler.command == "CONNECT":
            self.send(handler, 502, b"")
        elif mode == "silent":
            self.over.wait(90)
        elif mode in ("drip-headers", "drip-body"):
            handler.wfile.write(b"HTTP/1.1 200 OK\r\n" + (b"Content-Length: 100000\r\n\r\n" if mode == "drip-body" else b"X-Slow: "))
            while not self.over.wait(0.05):
                handler.wfile.write(b" ")
        elif mode == "redirect":
            self.send(handler, options["status"], b"", [("Location", options["to"])])
        elif mode == "shape":
            self.send(handler, 200, options["body"].encode())
        elif mode not in ("good", "answers"):
            self.send(handler, int(mode), HTML.encode(), [("Content-Type", "text/html"), ("Retry-After", "60")])
        else:
            path = handler.path.split("?")[0]
            found = next((v for k, v in [*options.get("answers", {}).items(), *GOOD.items()] if path.endswith(k)), None)
            self.send(handler, 404 if found is None else 200, json.dumps(found).encode())


def write(path, value, mode=0o600):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as handle:
        handle.write(value if isinstance(value, str) else json.dumps(value))
    os.chmod(path, mode)


def jwt(**claims):
    return f"e30.{base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip('=')}.{SECRET}"


class Home:
    """A scratch home. PATH holds nothing of this computer but what the readers and the update need."""

    def __init__(self, *signed_in):
        self.dir = tempfile.mkdtemp()
        self.calls = f"{self.dir}/calls"
        write(self.calls, "")
        for tool in "bash cat chrt env ionice jq ln mkdir mktemp mv rm wc".split():
            if shutil.which(tool):
                os.makedirs(f"{self.dir}/bin", exist_ok=True)
                os.symlink(shutil.which(tool), f"{self.dir}/bin/{tool}")
        self.program("secret-tool")
        for reader in signed_in:
            self.sign_in(reader)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        shutil.rmtree(self.dir, ignore_errors=True)

    def program(self, name):
        write(f"{self.dir}/bin/{name}", STUB, 0o755)

    def sign_in(self, reader):
        home, token, later = self.dir, f"{SECRET}-{reader}", (NOW + 86400) * 1000
        if reader == "claude":
            write(f"{home}/.claude/.credentials.json", {"claudeAiOauth": {"accessToken": token, "refreshToken": token, "expiresAt": later, "subscriptionType": "max"}})
            write(f"{home}/.claude.json", {"oauthAccount": {"accountUuid": "dee"}})
        elif reader == "codex":
            self.program("codex")
            who = jwt(email="dee@example.invalid", **{"https://api.openai.com/auth": {"chatgpt_user_id": "dee"}})
            write(f"{home}/.codex/auth.json", {"tokens": {"id_token": who, "access_token": token, "account_id": "one"}})
        elif reader == "grok":
            write(f"{home}/.grok/auth.json", {"https://auth.invalid": {"key": token, "user_id": "dee", "expires_at": "2100-01-01T00:00:00Z"}})
        elif reader == "cursor":
            write(f"{home}/.config/cursor/auth.json", {"accessToken": jwt(sub="dee")})
        elif reader == "copilot":
            self.program("gh")
            write(f"{home}/.config/gh/hosts.yml", "github.com:\n    user: dee\n")
            os.makedirs(f"{home}/.copilot")
        elif reader == "muse":
            write(f"{home}/.config/muse/auth.json", {"providers": {"meta": {"access_token": token}}})
        elif reader == "agy":
            self.program("agy")
            write(f"{home}/.gemini/antigravity-cli/antigravity-oauth-token", {"token": {"access_token": token, "refresh_token": token}, "id_token_email": "dee@example.invalid"})
        elif reader == "agy-pi":
            write(f"{home}/.pi/agent/auth.json", {"google-antigravity": {"type": "oauth", "access": token, "refresh": token, "expires": later, "email": "dee@example.invalid"}})
        elif reader == "opencode":
            write(f"{home}/.local/share/opencode/auth.json", {"opencode-go": {"type": "api", "key": token}})
        elif reader == "qwen":
            write(f"{home}/.qwen/settings.json", {"security": {"auth": {"selectedType": "qwen-oauth"}}, "env": {"KEY": token}})

    def env(self, proxy, **more):
        return {"HOME": self.dir, "PATH": f"{self.dir}/bin", "OMARCHY_PATH": DESKTOP, "LANG": "C.UTF-8", "CALLS": self.calls, "PYTHONDONTWRITEBYTECODE": "1",
                "QUOTA": json.dumps(QUOTA), "CODEX": json.dumps(CODEX), "HTML": HTML, "https_proxy": proxy, "http_proxy": proxy, **more}

    def read(self, reader, outside, *args, **more):
        """One run: (status, record or None, standard output and error, seconds)."""
        start = time.monotonic()
        status, out, err = STARTED.run([f"{BIN}/omarchy-agent-usage-{reader.split('-')[0]}", *args], self.env(outside.url, **more), self.dir)
        took = time.monotonic() - start
        try:
            record = json.loads(out, parse_constant=lambda word: 1 / 0)
        except (ValueError, ZeroDivisionError):
            record = None
        return status, record, out + err, took

    def started(self):
        with open(self.calls) as handle:
            return [line for line in handle.read().splitlines() if not line.startswith("secret-tool")]


def at_once(work, items):
    """The readers side by side, since most of their time is waiting."""
    with concurrent.futures.ThreadPoolExecutor(16) as pool:
        return dict(zip(items, pool.map(work, items)))


def collectors():
    spec = importlib.util.spec_from_file_location("collectors", f"{DESKTOP}/shell/plugins/agents/collectors.py")
    module = importlib.util.module_from_spec(spec)
    sys.modules["collectors"] = module
    saved = sys.dont_write_bytecode, {k: os.environ.pop(k) for k in list(os.environ) if k.lower().endswith("_proxy")}
    sys.dont_write_bytecode = True
    spec.loader.exec_module(module)
    sys.dont_write_bytecode = saved[0]
    os.environ.update(saved[1])
    return module


class OpenJson(unittest.TestCase):
    """The one function that every request goes through."""

    @classmethod
    def setUpClass(cls):
        cls.c = collectors()

    def ask(self, url, timeout=5.0):
        start, answers = time.monotonic(), []

        def ask():
            try:
                answers.append(self.c.open_json(urllib.request.Request(url, headers={"Authorization": f"Bearer {SECRET}"}), timeout=timeout))
            except self.c.HttpError as error:
                answers.append(error)

        asking = threading.Thread(target=ask, daemon=True)
        asking.start()
        asking.join(15)
        self.assertEqual(len(answers), 1, "no end")
        return answers[0], time.monotonic() - start

    def test_a_good_answer(self):
        with Server() as provider:
            answer, _ = self.ask(provider.url + "/muse-code/key")
        self.assertEqual(answer, GOOD["/muse-code/key"])

    def test_an_error_keeps_its_status(self):
        for status in (401, 429, 500):
            with self.subTest(status), Server(str(status)) as provider:
                answer, _ = self.ask(provider.url)
                self.assertEqual((answer.status, answer.transport, answer.headers["retry-after"]), (status, False, "60"))

    def test_another_shape(self):
        for body in (HTML, "", "{", '{"a": ' * 100000):
            with self.subTest(body[:10]), Server("shape", body=body) as provider:
                answer, _ = self.ask(provider.url)
                self.assertTrue(answer.invalid)
        with Server("shape", body=" " * 2_000_000) as provider:
            self.assertTrue(self.ask(provider.url)[0].invalid)

    def test_no_answer_in_time(self):
        with Server("silent") as provider:
            answer, took = self.ask(provider.url, 0.4)
        self.assertTrue(answer.transport)
        self.assertLess(took, 2)

    def test_an_answer_that_never_ends(self):
        for mode in ("drip-body", "drip-headers"):
            with self.subTest(mode), Server(mode) as provider:
                answer, took = self.ask(provider.url, 0.4)
                self.assertIsInstance(answer, self.c.HttpError)
                self.assertEqual(answer.status, 0)
                self.assertLess(took, 3)

    def test_no_network(self):
        with Server() as provider:
            pass
        self.assertTrue(self.ask(provider.url)[0].transport)

    def test_a_redirect_does_not_take_the_token_along(self):
        for status in (301, 302, 303, 307, 308):
            with self.subTest(status), Server() as other, Server("redirect", status=status, to=other.url + "/muse-code/key") as provider:
                answer, _ = self.ask(provider.url)
                self.assertEqual(answer.status, status)
                self.assertEqual(other.asked, [])

    def test_only_an_address_on_this_machine_moves_a_reader(self):
        real = "https://api.example.invalid/a/b?c=d"
        for value, moved in (("http://127.0.0.1:81", "http://127.0.0.1:81/a/b?c=d"), ("http://127.9.9.9:81/", "http://127.9.9.9:81/a/b?c=d"), ("http://[::1]:81", "http://[::1]:81/a/b?c=d")):
            with self.subTest(value), unittest.mock.patch.dict(os.environ, {VARIABLE: value}):
                self.assertEqual(self.c.provider_url(real), moved)
        for value in ("", "x", "https://other.invalid", "http://127.0.0.1.other.invalid:81", "http://127.0.0.1@other.invalid", "http://127.0.0.1:81@other.invalid",
                      "http://a:b@127.0.0.1:81", "http://localhost.other.invalid", "http://localhost:81", "http://other.invalid/127.0.0.1", "http://other.invalid#@127.0.0.1",
                      "http://127.0.0.1:99999", "http://127.0.0.1", "http://[::1", "http://127.0.0.1\\@other.invalid:81", "http://10.0.0.1:81", "http://0.0.0.0:81", "file://127.0.0.1:81", "//127.0.0.1:81"):
            with self.subTest(value), unittest.mock.patch.dict(os.environ, {VARIABLE: value}):
                self.assertEqual(self.c.provider_url(real), real)


class RequireKnown(unittest.TestCase):
    def test_a_missing_limit_is_let_go(self):
        """With its window, and without a known end after a week, and after 32 days whatever the provider said."""
        c, day = collectors(), 86400
        far = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW + 900 * day))
        past = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 60))
        with tempfile.TemporaryDirectory() as folder:
            for reset, days, missed in ((SOON, 1, True), (past, 1, False), ("", 6, True), ("", 8, False), (far, 31, True), (far, 33, False)):
                with self.subTest(reset=reset, days=days):
                    write(f"{folder}/kept.json", {"fetchedAtMs": int((NOW - days * day) * 1000), "limits": [{"label": "Weekly", "percent": 0.5, "resetsAt": reset}]})
                    cache = c.LimitsCache.at(c.Path(f"{folder}/kept.json"))
                    c.require_known(cache, [{"label": "Weekly"}])
                    if missed:
                        self.assertRaises(c.BadAnswer, c.require_known, cache, [])
                    else:
                        c.require_known(cache, [])

    def test_the_message_says_how_to_end_it(self):
        """A plan that changed is the ordinary reason: the panel names the file to delete."""
        c = collectors()
        with tempfile.TemporaryDirectory() as folder:
            kept = {"fetchedAtMs": int(NOW * 1000), "limits": [{"label": "Weekly", "percent": 0.5, "resetsAt": SOON}]}
            for home, shown in ((f"{folder}/elsewhere", f"{folder}/kept.json"), (folder, "~/kept.json")):
                with self.subTest(home=home), unittest.mock.patch.dict(os.environ, {"HOME": home}):
                    write(f"{folder}/kept.json", kept)
                    with self.assertRaises(c.BadAnswer) as raised:
                        c.require_known(c.LimitsCache.at(c.Path(f"{folder}/kept.json")), [])
                    self.assertIn("lacks a limit that it had before", str(raised.exception))
                    self.assertIn(f"If the plan changed, delete {shown} ", str(raised.exception))


class Readers(unittest.TestCase):
    def check(self, reader, run, home, status=0):
        code, record, said, _ = run
        self.assertEqual(code, status, said)
        self.assertIsNotNone(record, said)
        self.assertEqual(record["id"], reader.split("-")[0])
        for key in ("name", "ready", "limits", "limitsStale", "usageStatusText", "authHelpText", "recentDays", "totalPrompts"):
            self.assertIn(key, record)
        for entry in record["limits"]:
            self.assertTrue(0 <= entry["percent"] <= 1, entry)
        self.assertNotIn(SECRET, said)
        self.assertNotIn("Traceback", said)
        self.assertNotIn("<", record["authHelpText"] + record["usageStatusText"])
        with open(home.calls) as calls:
            self.assertNotIn(SECRET, calls.read())
        for at, _, files in os.walk(f"{home.dir}/.cache"):
            for name in files:
                with open(f"{at}/{name}") as handle:
                    self.assertNotIn(SECRET, handle.read())
        return record

    def test_no_sign_in(self):
        with Server() as provider, Server() as outside:
            def work(reader):
                with Home() as home:
                    record = self.check(reader, home.read(reader, outside, "--force", **{VARIABLE: provider.url}), home)
                    return record["ready"], record["limits"], record["usageStatusText"], home.started()
            for reader, got in at_once(work, READERS).items():
                with self.subTest(reader):
                    self.assertEqual(got, (False, [], "", []))
        self.assertEqual(provider.asked + outside.asked, [])

    def test_a_good_answer_and_then_none(self):
        """500 and a time-out, with numbers kept from before and without any."""
        with Server() as good, Server("500") as broken, Server("silent") as silent, Server() as outside:
            def work(case):
                reader, mode, kept = case
                with Home(reader) as home, Home(reader) as other:
                    # What a run takes here and now when the provider answers: the machine's share of the time.
                    first = (home if kept else other).read(reader, outside, **{VARIABLE: good.url}) if kept or mode == "silent" else None
                    if kept:
                        record = self.check(reader, first, home)
                        self.assertEqual((record["limitsStale"], record["authHelpText"], record["usageStatusText"]), (False, "", ""))
                        self.assertEqual(record["limits"][0]["percent"], 0.5)
                        self.assertTrue(record["ready"])
                    run = home.read(reader, outside, "--force", MODE=mode, **{VARIABLE: (broken if mode == "500" else silent).url})
                    record = self.check(reader, run, home)
                    self.assertNotEqual(record["authHelpText"], "")
                    self.assertNotIn(record["usageStatusText"], ("Waiting for auth", "Sign-in expired"))
                    self.assertEqual(record.get("retryAdvised") is True, mode == "silent")
                    if kept:
                        self.assertEqual((record["limitsStale"], record["limits"][0]["percent"]), (True, 0.5))
                        self.assertGreater(record["limitsFetchedAt"], (NOW - 60) * 1000)
                    else:
                        self.assertEqual(record["limits"], [])
                        self.assertNotEqual(record["usageStatusText"], "")
                    if mode == "silent":
                        self.assertLess(run[3] - first[3], READERS[reader] + 4)
            for mode in ("500", "silent"):
                self.each(work, [(r, mode, kept) for r in sorted(LIMITED, key=READERS.get, reverse=True) for kept in (True, False)])
            self.assertEqual(outside.asked, [])
            for _, path, headers, _ in good.asked:
                self.assertIn(SECRET, headers["Authorization"], path)

    def each(self, work, cases):
        def tried(case):
            try:
                work(case)
            except Exception as error:
                return error
        for case, error in at_once(tried, cases).items():
            with self.subTest(case):
                if error:
                    raise error

    def test_refused(self):
        with Server() as good, Server("401") as refusing, Server() as outside:
            def work(reader):
                with Home(reader) as home:
                    home.read(reader, outside, **{VARIABLE: good.url})
                    record = self.check(reader, home.read(reader, outside, "--force", MODE="401", **{VARIABLE: refusing.url}), home)
                    self.assertIn(record["usageStatusText"], ("Waiting for auth", "Sign-in expired"))
                    self.assertEqual((record["limitsStale"], record["limits"][0]["percent"]), (True, 0.5))
            self.each(work, [r for r in LIMITED if r != "agy"])

    def odd(self, reader, home, outside, answers):
        """One run against `answers`, by the end of their path, which stand before the good ones."""
        with Server("answers", answers=answers) as provider:
            shape = {}
            if reader in ("codex", "agy"):
                shape["SHAPE"] = json.dumps(answers[""])
            return self.check(reader, home.read(reader, outside, "--force", **shape, **{VARIABLE: provider.url}), home)

    def is_old(self, record):
        self.assertEqual((record["limitsStale"], [e["percent"] for e in record["limits"]][:1]), (True, [0.5]), record["limits"])
        self.assertNotEqual(record["authHelpText"], "")

    def test_another_shape(self):
        """An answer that is something else altogether: the numbers from before stay, as old."""
        bodies = [[], {}, None, "text", 7, {"new": {"shape": 50}}] + [{key: value for answer in [CODEX, *GOOD.values()] for key in answer} for value in ([], "x", [[1]], -1, True, 10 ** 400)]
        with Server() as good, Server() as outside:
            def work(reader):
                with Home(reader) as home:
                    home.read(reader, outside, **{VARIABLE: good.url})
                    for body in bodies:
                        try:
                            self.is_old(self.odd(reader, home, outside, {"": body}))
                        except AssertionError as error:
                            raise AssertionError(f"{str(body)[:60]}: {error}") from None
                    if reader not in ("codex", "agy"):
                        with Server("shape", body=HTML) as page:
                            self.is_old(self.check(reader, home.read(reader, outside, "--force", **{VARIABLE: page.url}), home))
            self.each(work, LIMITED)

    # What each reader is told, by the end of its path. "" is the answer of a program.
    TOLD = {"claude": ["/api/oauth/usage"], "codex": [""], "grok": ["/v1/billing"], "cursor": ["/GetCurrentPeriodUsage"], "copilot": ["/copilot_internal/user"],
            "muse": ["/muse-code/key"], "agy": [""], "agy-pi": [":retrieveUserQuotaSummary"], "opencode": ["/zen/go/v1/usage"]}
    # The changes that leave the numbers right, so they stay current: (the field, the changes or None for all of them).
    HARMLESS = [
        # The name of the plan says nothing about how much is used.
        ("copilot_plan", None), ("subs_tier_name", None), ("planType", None),
        # A limit without a reset time is an answer of every provider: the percentage counts, the time is left out.
        (r"(resets_at|resetsAt|resetTime|billingCycleEnd|quota_reset_date_utc)", ("null", "renamed")),
        # Muse's word on the subscription counts only when there are no limits beside it.
        ("is_subs_active", None),
    ]

    def changes(self, answer, path=()):
        """Every field of an answer, at every depth, changed in one way at a time: (path, change, the new answer)."""
        for key in answer if isinstance(answer, dict) else range(len(answer)):
            value, here = answer[key], (*path, key)
            odd = {"null": None, "text": "x", "object": {}, "negative": -1}
            if isinstance(value, (dict, list)):
                del odd["negative"]
            for change, new in odd.items():
                copy = json.loads(json.dumps(answer))
                copy[key] = new
                yield here, change, copy
            if isinstance(key, str):
                yield here, "renamed", {key + "New" if k == key else k: v for k, v in answer.items()}
            if isinstance(value, (dict, list)):
                for where, change, inner in self.changes(value, here):
                    copy = json.loads(json.dumps(answer))
                    copy[key] = inner
                    yield where, change, copy

    def test_one_field_changed(self):
        """A field that cannot be read, or is gone, never passes for a current number: the last ones stay, as old."""
        good_by = {"codex": CODEX, "agy": QUOTA, **{r: GOOD[t[0]] for r, t in self.TOLD.items() if t[0]}}
        with Server() as good, Server() as outside:
            def work(case):
                reader, part = case
                wrong = []
                with Home(reader) as home:
                    first = self.check(reader, home.read(reader, outside, **{VARIABLE: good.url}), home)
                    for where, change, answer in list(self.changes(good_by[reader]))[part::3]:
                        harmless = any(re.fullmatch(field, str(where[-1])) and (ways is None or change in ways) for field, ways in self.HARMLESS)
                        told = {"status": "SUCCESS", "command": {"data": answer}} if reader == "agy" else answer
                        record = self.odd(reader, home, outside, {self.TOLD[reader][0]: told})
                        percents = [e["percent"] for e in record["limits"]]
                        current = (record["limitsStale"], record["authHelpText"]) == (False, "")
                        right = percents == [e["percent"] for e in first["limits"]]
                        if not right or current != harmless or not (current or record["limitsStale"] and record["authHelpText"]):
                            wrong.append(f"{'.'.join(map(str, where))} {change}: {percents} stale={record['limitsStale']} {record['authHelpText']!r}")
                            home.read(reader, outside, "--force", **{VARIABLE: good.url})
                self.assertEqual(wrong, [])
            self.each(work, [(r, part) for r in LIMITED for part in range(3)])

    # The good answer without its first limit, as a provider sends it that has no such limit.
    WITHOUT = {"claude": {"five_hour": None, "seven_day": {"utilization": 20, "resets_at": SOON}},
               "codex": {"rateLimits": {"planType": "plus", "primary": None, "secondary": {"usedPercent": 20, "windowDurationMins": 10080, "resetsAt": int(NOW + 7200)}}},
               "cursor": {"billingCycleEnd": str(int(NOW + 7200) * 1000), "planUsage": {"autoPercentUsed": 20}},
               "muse": {"is_subs_active": True, "subs_usage": {"weekly": {"used_percent": 20, "resets_at": int(NOW + 7200)}}},
               "agy": {"status": "SUCCESS", "command": {"data": {"groups": [{"displayName": "Gemini", "buckets": [{"window": "weekly", "remainingFraction": 0.8, "resetTime": SOON}]}]}}},
               "opencode": {"usage": {"weekly": {"percent": 20, "resetsAt": SOON}}}}

    def end_windows(self, home, reader):
        """Every kept limit's window has ended."""
        caches, ended = f"{home.dir}/.cache/omarchy/agent-usage", 0
        for name in os.listdir(caches):
            with open(f"{caches}/{name}") as handle:
                text = handle.read()
            if name.startswith(reader) and '"limits"' in text:
                kept = json.loads(text)
                for entry in kept["limits"]:
                    entry["resetsAt"] = "2026-01-01T00:00:00+00:00"
                    ended += 1
                write(f"{caches}/{name}", kept)
        self.assertGreater(ended, 0)

    def test_codex_accounts_do_not_stay_old(self):
        """Every account lets a limit go that is no more, and an API key after a plan has none to miss."""
        told = {"": self.WITHOUT["codex"]}
        with Server() as outside, Home("codex") as home:
            with open(f"{home.dir}/.codex/auth.json") as handle:
                login = handle.read()
            write(f"{home.dir}/work/auth.json", login.replace('"one"', '"two"'))
            write(f"{home.dir}/.local/state/omarchy/agents/accounts/codex.json", {"active": "main", "accounts": [
                {"id": "main", "label": "Main", "primary": True}, {"id": "work", "label": "Work", "home": f"{home.dir}/work"}]})
            accounts = lambda record: [(a["stale"], [e["percent"] for e in a["limits"]], a["authHelpText"] != "") for a in record["accounts"]]
            home.read("codex", outside)
            self.assertEqual(accounts(self.odd("codex", home, outside, told)), [(True, [0.5], True)] * 2)
            self.end_windows(home, "codex")
            self.assertEqual(accounts(self.odd("codex", home, outside, told)), [(False, [0.2], False)] * 2)
        with Server() as outside, Home("codex") as home:
            home.read("codex", outside)
            with open(f"{home.dir}/.codex/auth.json") as handle:
                write(f"{home.dir}/.codex/auth.json.new", json.loads(handle.read()) | {"auth_mode": "apikey", "OPENAI_API_KEY": "TkSecret-key"})
            os.replace(f"{home.dir}/.codex/auth.json.new", f"{home.dir}/.codex/auth.json")
            record = self.check("codex", home.read("codex", outside, "--force"), home)
            self.assertEqual((record["limitsStale"], record["limits"]), (False, []))

    def test_cursors_budget_turned_off(self):
        """A budget of zero is an answer; one that is gone is not."""
        usage = GOOD["/GetCurrentPeriodUsage"]
        with Server() as outside, Home("cursor") as home:
            first = self.odd("cursor", home, outside, {"/GetCurrentPeriodUsage": usage | {"spendLimitUsage": {"individualLimit": 1000, "individualUsed": 100}}})
            self.assertEqual([e["percent"] for e in first["limits"]], [0.5, 0.1])
            self.is_old(self.odd("cursor", home, outside, {"/GetCurrentPeriodUsage": usage}))
            record = self.odd("cursor", home, outside, {"/GetCurrentPeriodUsage": usage | {"spendLimitUsage": {"individualLimit": 0}}})
            self.assertEqual((record["limitsStale"], [e["percent"] for e in record["limits"]]), (False, [0.5]))

    def test_a_sign_in_that_does_not_say_whose_it_is(self):
        """Somebody else may have signed in since, so their answer is not held against the numbers from before."""
        unified = {"currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY", "end": SOON}, "isUnifiedBillingUser": True, "monthlyLimit": 1000, "used": 200, "billingPeriodEnd": SOON}
        told = {"claude": self.WITHOUT["claude"], "grok": {"config": unified}}
        with Server() as good, Server() as outside:
            def work(case):
                reader, registered = case
                with Home(reader) as home:
                    if reader == "claude":
                        os.remove(f"{home.dir}/.claude.json")
                    file = f"{home.dir}/.{reader}/{'.credentials.json' if reader == 'claude' else 'auth.json'}"
                    with open(file) as handle:
                        login = handle.read().replace('"user_id": "dee", ', "")
                    write(file, login)
                    if registered:
                        write(f"{home.dir}/work/{os.path.basename(file)}", login)
                        write(f"{home.dir}/.local/state/omarchy/agents/accounts/{reader}.json", {"active": "main", "accounts": [
                            {"id": "main", "label": "Main", "primary": True}, {"id": "work", "label": "Work", "home": f"{home.dir}/work", "accountId": "dee"}]})
                    first = self.check(reader, home.read(reader, outside, **{VARIABLE: good.url}), home)
                    self.assertEqual(first["limits"][0]["percent"], 0.5)
                    record = self.odd(reader, home, outside, {self.TOLD[reader][0]: told[reader]})
                    for entry in [{**record, "stale": record["limitsStale"]}, *record.get("accounts", [])]:
                        self.assertEqual((entry["stale"], [e["percent"] for e in entry["limits"]]), (False, [0.2]))
            self.each(work, [(r, registered) for r in told for registered in (False, True)])

    def test_groks_quota_arrives(self):
        """A new account's empty week stands in for a quota of zero, and is not missed once there is one."""
        new = {"currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY", "end": SOON}, "isUnifiedBillingUser": True, "monthlyLimit": 0, "used": 0, "billingPeriodEnd": SOON}
        with Server() as outside, Home("grok") as home:
            for config, limit in ((new, ("Weekly", 0)), (new | {"monthlyLimit": 1000, "used": 200}, ("Monthly", 0.2))):
                record = self.odd("grok", home, outside, {"/v1/billing": {"config": config}})
                self.assertEqual((record["limitsStale"], [(e["label"], e["percent"]) for e in record["limits"]], record["authHelpText"]), (False, [limit], ""))

    def test_a_limit_that_is_gone(self):
        """One that was never there is no trouble, and one that was is missed only until its window ends."""
        with Server() as good, Server() as outside:
            def work(reader):
                told = {self.TOLD[reader][0]: self.WITHOUT[reader]}
                with Home(reader) as home:
                    record = self.odd(reader, home, outside, told)
                    self.assertEqual((record["limitsStale"], [e["percent"] for e in record["limits"]], record["authHelpText"]), (False, [0.2], ""))
                with Home(reader) as home:
                    home.read(reader, outside, **{VARIABLE: good.url})
                    self.is_old(self.odd(reader, home, outside, told))
                    self.end_windows(home, reader)
                    record = self.odd(reader, home, outside, told)
                    self.assertEqual((record["limitsStale"], [e["percent"] for e in record["limits"]], record["authHelpText"]), (False, [0.2], ""))
            self.each(work, list(self.WITHOUT))

    def test_a_zero_that_is_left_out(self):
        """Grok's and Google's answers leave a zero out: it counts as one only beside nothing that is new."""
        bucket = {"window": "5h", "resetTime": SOON}
        period = {"currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY", "end": SOON}}
        cases = [("grok", {"config": period}, 0), ("agy-pi", {"groups": [{"displayName": "Gemini", "buckets": [bucket]}]}, 1),
                 ("agy", {"status": "SUCCESS", "command": {"data": {"groups": [{"displayName": "Gemini", "buckets": [bucket]}]}}}, 1)]
        with Server() as outside:
            for reader, answer, percent in cases:
                with self.subTest(reader), Home(reader) as home:
                    record = self.odd(reader, home, outside, {self.TOLD[reader][0]: answer})
                    self.assertEqual((record["limitsStale"], [e["percent"] for e in record["limits"]]), (False, [percent]))
                with self.subTest(reader, new=True), Home(reader) as home:
                    new = json.loads(json.dumps(answer).replace('"end"', '"news": 1, "end"').replace('"window"', '"news": 1, "window"').replace('{"config": {', '{"config": {"news": 1, '))
                    record = self.odd(reader, home, outside, {self.TOLD[reader][0]: new})
                    self.assertEqual([e["percent"] for e in record["limits"]], [])

    def test_several_accounts(self):
        """Each is asked with its own sign-in, and each says when its numbers are old."""
        with Server() as outside:
            def work(reader):
                with Home(reader) as home, Server() as provider:
                    file = {"claude": ".credentials.json"}.get(reader, "auth.json")
                    accounts = [{"id": "main", "label": "Main", "primary": True}]
                    for name in ("work", "job"):
                        with open(f"{home.dir}/.{reader}/{file}") as handle:
                            login = handle.read()
                        write(f"{home.dir}/{name}/{file}", login.replace(f"{SECRET}-{reader}", f"{SECRET}-{name}").replace('"dee"', f'"{name}"').replace('"one"', f'"{name}"'))
                        accounts.append({"id": name, "label": name, "home": f"{home.dir}/{name}"})
                    write(f"{home.dir}/.local/state/omarchy/agents/accounts/{reader}.json", {"active": "work", "accounts": accounts})
                    record = self.check(reader, home.read(reader, outside, **{VARIABLE: provider.url}), home)
                    self.assertEqual([(a["id"], a["active"], a["stale"], a["limits"][0]["percent"]) for a in record["accounts"]],
                                     [("main", False, False, 0.5), ("work", True, False, 0.5), ("job", False, False, 0.5)])
                    if reader != "codex":
                        self.assertEqual({a[2]["Authorization"] for a in provider.asked}, {f"Bearer {SECRET}-{who}" for who in (reader, "work", "job")})
                    provider.mode = "500"
                    record = self.check(reader, home.read(reader, outside, "--force", MODE="500", **{VARIABLE: provider.url}), home)
                    for entry in [*record["accounts"], {**record, "stale": record["limitsStale"]}]:
                        self.assertEqual((entry["stale"], entry["limits"][0]["percent"], entry["authHelpText"] != ""), (True, 0.5, True))
            self.each(work, ["claude", "codex", "grok"])
            self.assertEqual(outside.asked, [])

    def test_codex_without_a_network_is_asked_again_soon(self):
        with Home("codex") as home, Server() as outside:
            record = self.check("codex", home.read("codex", outside, MODE="unreachable"), home)
            self.assertIs(record.get("retryAdvised"), True)

    def test_a_token_goes_to_its_own_provider_only(self):
        """What the variable names elsewhere is not asked, and neither is a proxy for an address on this machine."""
        with Server() as provider, Server() as outside:
            def work(reader):
                asked = []
                for value in (None, "http://127.0.0.1.other.invalid:81", "https://other.invalid", "http://127.0.0.1@other.invalid:81"):
                    with Home(reader) as home, Server() as elsewhere:
                        self.check(reader, home.read(reader, elsewhere, **({VARIABLE: value} if value else {})), home)
                        asked += elsewhere.asked
                self.assertEqual({(a[0], a[1]) for a in asked}, {("CONNECT", HOSTS[reader] + ":443")})
                for _, _, headers, body in asked:
                    self.assertNotIn(SECRET, json.dumps(headers) + body)
                with Home(reader) as home:
                    home.read(reader, outside, **{VARIABLE: provider.url})
            self.each(work, BY_HTTP)
            self.assertEqual(outside.asked, [])
            self.assertEqual(len({a[1].split("?")[0] for a in provider.asked}), len(GOOD) - 1)

    def test_qwen_asks_nobody(self):
        with Home("qwen") as home, Server() as outside:
            self.check("qwen", home.read("qwen", outside, "--force"), home)
            self.assertEqual((outside.asked, home.started()), ([], []))


class Update(unittest.TestCase):
    """omarchy-agent-usage-update, which runs them all."""

    def update(self, home, outside, *args, **more):
        run = subprocess.run([shutil.which("bash"), f"{BIN}/omarchy-agent-usage-update", *args], env=home.env(outside.url, **more), stdin=subprocess.DEVNULL,
                             capture_output=True, text=True, timeout=100)
        records = {}
        usage = f"{home.dir}/.local/state/omarchy/agents/usage"
        for name in os.listdir(usage):
            with open(f"{usage}/{name}") as handle:
                records[name] = json.load(handle)
        return run, records

    def test_nothing_is_asked_for_an_agent_nobody_uses(self):
        with Server() as outside:
            def work(flag):
                with Home() as home:
                    # As Tinkero leaves a home without an agent, on a computer with the gh command signed in.
                    home.program("gh")
                    write(f"{home.dir}/.config/gh/hosts.yml", "github.com:\n    user: dee\n")
                    for path in (".agents", ".claude", ".codex", ".pi/agent", ".gemini/config", ".hermes"):
                        os.makedirs(f"{home.dir}/{path}/skills")
                    run, records = self.update(home, outside, *flag)
                    return run.returncode, run.stderr, sorted(records), any(record["ready"] for record in records.values()), home.started()
            for flag, got in at_once(work, [(), ("--limits-only",), ("--force",)]).items():
                with self.subTest(flag):
                    self.assertEqual(got, (0, "", [f"{r}.json" for r in sorted(READERS) if r != "agy-pi"], False, []))
            self.assertEqual(outside.asked, [])

    def test_a_reader_that_breaks_leaves_the_numbers_marked_as_old(self):
        with Home() as home, Server() as outside:
            os.makedirs(f"{home.dir}/omarchy/bin")
            reader = f"{home.dir}/omarchy/bin/omarchy-agent-usage-odd"
            record = {"id": "odd", "limits": [{"percent": 0.5}], "limitsStale": False, "authHelpText": "",
                      "accounts": [{"id": "a", "limits": [{"percent": 0.5}], "stale": False, "authHelpText": ""}]}
            write(reader, f"#!/usr/bin/env bash\ncat <<'J'\n{json.dumps(record)}\nJ\n", 0o755)
            run, records = self.update(home, outside, OMARCHY_PATH=f"{home.dir}/omarchy")
            self.assertEqual((run.returncode, records), (0, {"odd.json": record}))
            for broken in ("exit 1", "echo '{'", ":", "echo '{} {}'"):
                with self.subTest(broken):
                    write(reader, f"#!/usr/bin/env bash\n{broken}\n", 0o755)
                    run, records = self.update(home, outside, OMARCHY_PATH=f"{home.dir}/omarchy")
                    kept = records["odd.json"]
                    self.assertNotEqual(run.returncode, 0)
                    self.assertEqual((kept["limits"], kept["limitsStale"], kept["accounts"][0]["stale"]), (record["limits"], True, True))
                    self.assertTrue(kept["authHelpText"] and kept["accounts"][0]["authHelpText"])
                    self.assertEqual(sorted(records), ["odd.json"])


class Readme(unittest.TestCase):
    def test_the_readme_names_every_address(self):
        with open(f"{ROOT}/README.md") as handle:
            section = handle.read().split("\n## What the agents panel asks\n")[1].split("\n## ")[0]
        named = set(re.findall(r"`([a-z0-9-]+(?:\.[a-z0-9-]+)+)`", section))
        # Codex asks through its own program, whose addresses are not in the readers.
        self.assertEqual(named, set(HOSTS.values()))
        code = ""
        for name in os.listdir(BIN):
            if name.startswith("omarchy-agent-usage-"):
                with open(f"{BIN}/{name}") as handle:
                    code += handle.read()
        # A claim's name inside OpenAI's token, which nobody asks.
        self.assertEqual(set(re.findall(r"https?://([a-z0-9.-]+)", code)) - {"api.openai.com"}, set(HOSTS.values()))


if __name__ == "__main__":
    unittest.main()
