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
    else: answer = {"result": {"rateLimits": {"planType": "plus", "primary": {"usedPercent": 50, "windowDurationMins": 300, "resetsAt": int(time.time()) + 7200}}}}
    if shape: answer = {"result": json.loads(shape)}
  print(json.dumps({"id": ask["id"], **answer}), flush=True)
'''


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
        elif mode != "good":
            self.send(handler, int(mode), HTML.encode(), [("Content-Type", "text/html"), ("Retry-After", "60")])
        else:
            path = handler.path.split("?")[0]
            found = next((v for k, v in GOOD.items() if path.endswith(k)), None)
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
                "QUOTA": json.dumps(QUOTA), "HTML": HTML, "https_proxy": proxy, "http_proxy": proxy, **more}

    def read(self, reader, outside, *args, **more):
        """One run: (status, record or None, standard output and error, seconds)."""
        start = time.monotonic()
        run = subprocess.run([sys.executable, f"{BIN}/omarchy-agent-usage-{reader.split('-')[0]}", *args], env=self.env(outside.url, **more),
                             stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=100)
        took = time.monotonic() - start
        try:
            record = json.loads(run.stdout, parse_constant=lambda word: 1 / 0)
        except (ValueError, ZeroDivisionError):
            record = None
        return run.returncode, record, run.stdout + run.stderr, took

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
                with Home(reader) as home:
                    if kept:
                        record = self.check(reader, home.read(reader, outside, **{VARIABLE: good.url}), home)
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
                    # Python's own start and the local scan come on top, also on a slow machine.
                    self.assertLess(run[3], READERS[reader] + 6)
            self.each(work, [(r, m, k) for r in LIMITED for m in ("500", "silent") for k in (True, False)])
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

    def test_another_shape(self):
        """No answer of a new shape breaks a reader, and the numbers from before stay, as old."""
        bodies = ["[]", "{}", "null", '"text"', "7", '{"new": {"shape": 50}}', HTML] + [json.dumps({k: v for answer in GOOD.values() for k, v in answer.items()} | {key: value for answer in GOOD.values() for key in answer})
                                                             for value in ([], {}, "x", [[1]], -1, True, 10 ** 400)]
        # A number too large for a float, in the place of every half used limit.
        bodies.append(json.dumps({k: v for answer in GOOD.values() for k, v in answer.items()}).replace(": 50", f": {10 ** 400}").replace(": 0.5", f": {10 ** 400}").replace(": 500", f": {10 ** 400}"))
        with Server() as good, Server() as outside:
            def work(case):
                reader, body = case
                with Home(reader) as home, Server("shape", body=body) as odd:
                    home.read(reader, outside, **{VARIABLE: good.url})
                    shape = {} if body == HTML else {"SHAPE": body}
                    record = self.check(reader, home.read(reader, outside, "--force", **shape, **{VARIABLE: odd.url}), home)
                    # To Google's service, nothing at all is a plan without quotas.
                    if body in bodies[:6] and not (body == "{}" and reader.startswith("agy")):
                        self.assertEqual((record["limitsStale"], [e["percent"] for e in record["limits"]][:1]), (True, [0.5]))
                        self.assertNotEqual(record["authHelpText"], "")
            self.each(work, [(r, b) for r in LIMITED for b in bodies if not (b == HTML and r in ("codex", "agy"))])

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
        with Home() as home, Server() as outside:
            # As Tinkero leaves a home without an agent, on a computer with the gh command signed in.
            home.program("gh")
            write(f"{home.dir}/.config/gh/hosts.yml", "github.com:\n    user: dee\n")
            for path in (".agents", ".claude", ".codex", ".pi/agent", ".gemini/config", ".hermes"):
                os.makedirs(f"{home.dir}/{path}/skills")
            for flag in ([], ["--limits-only"], ["--force"]):
                run, records = self.update(home, outside, *flag)
                self.assertEqual((run.returncode, run.stderr), (0, ""))
                self.assertEqual(sorted(records), [f"{r}.json" for r in sorted(READERS) if r != "agy-pi"])
                self.assertFalse(any(record["ready"] for record in records.values()))
            self.assertEqual((outside.asked, home.started()), ([], []))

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
        # The two that ask through their own programs, whose addresses are not in the readers.
        self.assertEqual(named - {"chatgpt.com"}, set(HOSTS.values()))
        code = ""
        for name in os.listdir(BIN):
            if name.startswith("omarchy-agent-usage-"):
                with open(f"{BIN}/{name}") as handle:
                    code += handle.read()
        # A claim's name inside OpenAI's token, which nobody asks.
        self.assertEqual(set(re.findall(r"https?://([a-z0-9.-]+)", code)) - {"api.openai.com"}, set(HOSTS.values()))


if __name__ == "__main__":
    unittest.main()
