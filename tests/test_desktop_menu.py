#!/usr/bin/env python3
"""What the menu, the keys, the launchers and the skills offer exists: every command is held or comes
from a package tinkero requires, every submenu has rows, and no two bindings claim the same keys.
The bindings are loaded by lua with a stand-in for Hyprland (CI installs lua; without it they are
skipped). No command of the desktop is run."""
import glob
import json
import os
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "desktop")
SKILLS = os.path.join(D, "default/agents/skills")
COMMANDS = sorted(os.listdir(os.path.join(D, "bin")))
HELD = set(COMMANDS) | set(os.listdir(os.path.join(ROOT, "bin")))

# The programs that the desktop runs: what tinkero.spec.in requires for each.
REQUIRED = {p: package for package, programs in {
    "hyprpicker": "hyprpicker", "uwsm": "uwsm-app uwsm", "foot": "foot", "grim": "grim", "slurp": "slurp", "omasnap": "omasnap",
    "wl-clipboard": "wl-copy wl-paste", "xdg-utils": "xdg-open xdg-settings", "herdr": "herdr", "tmux": "tmux", "nautilus": "nautilus",
    "gpu-screen-recorder": "gpu-screen-recorder", "/usr/bin/ffmpeg": "ffmpeg ffplay ffprobe", "v4l-utils": "v4l2-ctl",
    "tesseract": "tesseract", "ImageMagick": "magick", "file": "file", "ripgrep": "rg", "hyprsunset": "hyprsunset",
    "pulseaudio-utils": "pactl", "pipewire-utils": "pw-link pw-dump", "upower": "upower", "iw": "iw", "iproute": "ip",
    "iputils": "ping", "dbus-tools": "dbus-monitor dbus-update-activation-environment", "libxkbcommon-utils": "xkbcli",
    "dconf": "dconf", "procps-ng": "pgrep pkill ps", "gawk": "awk", "libsecret": "secret-tool", "vim-minimal": "vi",
    "python3": "python3", "hostname": "hostname",
}.items() for p in programs.split()}
# What a command of the menu or the keys needs to do its work.
NEEDS = {c: programs.split() for c, programs in {
    "omarchy-capture-screenrecording": "gpu-screen-recorder ffmpeg ffplay ffprobe v4l2-ctl pactl",
    "omarchy-capture-screenrecording-with-webcam": "", "omarchy-capture-webcam-list": "v4l2-ctl",
    "omarchy-capture-text": "tesseract grim slurp hyprpicker wl-copy", "omarchy-capture-region": "slurp", "omarchy-capture-screenshot": "omasnap",
    "omarchy-transcode": "magick ffmpeg file wl-copy", "omarchy-theme-bg-generate": "magick", "omarchy-bar-text-color": "magick",
    "omarchy-menu-share": "localsend wl-paste", "omarchy-plugin-clone": "rg", "omarchy-menu-keybindings": "xkbcli",
    "omarchy-launch-files": "nautilus", "omarchy-launch-files-cwd": "nautilus", "omarchy-launch-editor": "vi",
    "omarchy-audio-output-switch": "pactl", "omarchy-audio-output-sink": "pw-link pactl", "omarchy-battery-status": "upower",
    "omarchy-network-status": "iw ip ping", "omarchy-system-sleep-monitor": "dbus-monitor", "omarchy-agent-account-remove": "secret-tool",
    "omarchy-theme-set-gnome": "dconf", "omarchy-theme-set-herdr-machines": "hostname", "omarchy-menu-herdr-keybindings": "herdr awk",
    "omarchy-toggle-nightlight": "hyprsunset pgrep ps", "omarchy-system": "uwsm",
}.items()}
# Programs of Fedora's own base system.
BASE = {"systemctl", "grep", "eject"}
# Programs nothing requires: what names one is offered only where it is installed.
OPTIONAL = {"btop", "localsend"}
SHELL_WORDS = {"!", "if", "then", "else", "elif", "fi", "do", "done", "{", "}"}
BUILTINS = {"test", "[", "echo", "compgen", "command"}
# These run the command given to them as arguments.
IN_TERMINAL = "omarchy-launch-floating-terminal-with-presentation"
WRAPPERS = {IN_TERMINAL, "omarchy-launch-tui", "omarchy-launch-or-focus-tui",
            "uwsm-app"}

AGENTS = "agy amp claude codex copilot crush cursor-agent grok muse omp opencode pi qwen".split()
GONE = """appearance.dock appearance.branding appearance.workspace-layout.floating appearance.icons
    trigger.tests trigger.hardware.touchpad-haptics trigger.share.receive trigger.hardware.hybrid-gpu-on
    setup.default.dictation setup.default.editor.plain setup.region setup.network setup.git
    remove.icons remove.factory-reset remove.gaming remove.webapp remove.ai update.channel update.config.dock
    install.gaming install.webapp install.ai.desktop install.package system.snapshots learn.community""".split()


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def menu():
    """The default menu, read as MenuModel.js reads it."""
    text = re.sub(r"^\s*//[^\n]*(\n|$)", "", read(os.path.join(D, "default/omarchy/omarchy-menu.jsonc")), flags=re.M)

    def no_repeats(pairs):
        assert len(pairs) == len(dict(pairs)), "an id is there twice"
        return dict(pairs)
    return json.loads(re.sub(r",(\s*[}\]])", r"\1", text), object_pairs_hook=no_repeats)


def commands(text):
    """The programs a shell expression runs."""
    found = []
    text = re.sub(r"\$'(?:[^'\\]|\\.)*'", "VALUE", text, flags=re.S)   # bash's quotes with escapes
    while True:
        inner = re.search(r"\$\(([^()]*)\)", text)
        if not inner:
            break
        found += commands(inner.group(1))
        text = text[:inner.start()] + "VALUE" + text[inner.end():]
    lexer = shlex.shlex(text.replace("\n", " ; "), posix=True, punctuation_chars=";&|")
    lexer.whitespace_split = True
    lexer.commenters = ""
    start, test, wrapped = True, False, False
    for word in lexer:
        if test:
            test = word != "]]"
        elif set(word) <= set(";&|"):
            start, wrapped = True, False
        elif wrapped:
            if not word.startswith("-"):
                inside = commands(word)
                found += inside
                wrapped = inside[-1:] == [word] and word in WRAPPERS
        elif start and word == "[[":
            start, test = False, True
        elif start and word in BUILTINS:
            start = False
        elif start and word not in SHELL_WORDS and not re.match(r"\w+=", word):
            found.append(word)
            start, wrapped = False, word in WRAPPERS
    return found


def metadata(name):
    """The "# omarchy:key=value" lines at the top of a command."""
    found = {}
    for line in read(os.path.join(D, "bin", name)).split("\n")[:80]:
        if line.strip() and not line.startswith("#"):
            break
        m = re.match(r"#\s*omarchy:([\w-]+)=(.*)$", line)
        if m:
            found[m.group(1)] = m.group(2)
    return found


def routes():
    """Every spaced form that the omarchy command answers to, as it registers them, and the command behind it."""
    found = {}
    for name in COMMANDS:
        if not name.startswith("omarchy-"):
            continue
        group, _, rest = name[len("omarchy-"):].partition("-")
        facts = metadata(name)
        for route in [" ".join(["omarchy", group] + rest.split("-")),
                      " ".join(["omarchy", facts.get("group", group), facts.get("name", rest.replace("-", " "))]),
                      *(facts.get("aliases", "") + "|" + facts.get("alias", "")).split("|")]:
            if route.strip():
                found.setdefault(route.strip(), name)
    return found


def wrong_call(words):
    """What is wrong with `omarchy WORDS`: no such route, or a word that its omarchy:args does not list. A route
    whose next argument is one of some fixed words, as <on|off>, takes no other."""
    for n in range(len(words), 0, -1):
        name = ROUTES.get(" ".join(["omarchy"] + words[:n]))
        if not name:
            continue
        rest = [w for w in words[n:] if not w.startswith("-")]
        choice = re.match(r"(?:\[--[^]]*\] )*[<[]([a-z][a-z0-9-]*(?:\|[a-z][a-z0-9-]*)+)[\]>]", metadata(name).get("args", ""))
        if rest and choice and re.fullmatch(r"[a-z][a-z0-9-]*", rest[0]) and rest[0] not in choice.group(1).split("|"):
            return f"{name} takes {choice.group(1)}, not {rest[0]}"
        return ""
    groups = {" ".join(r.split()[1:][:n]) for r in ROUTES for n in range(1, len(r.split()) - 1)}
    return "" if " ".join(words) in groups or words[0] == "commands" else "no such command"


def interactive():
    """The commands that ask something or become root."""
    found = set()
    for name in COMMANDS:
        text = re.sub(r"^\s*#.*$", "", read(os.path.join(D, "bin", name)), flags=re.M)
        if metadata(name).get("requires-sudo") == "true" or re.search(
                r"^\s*(?:if |! |while )*(?:sudo|pkexec|elevate) |\bgum (?:confirm|input|choose|write|filter)\b|\bread (?:-\w+ )*-\w*p\b", text, re.M):
            found.add(name)
    return found


def outside_terminal(text):
    """The interactive commands that TEXT starts where nobody sees them."""
    text = re.sub(IN_TERMINAL + r" (?:'[^']*'|\S+)", "", text)
    return set(commands(text)) & INTERACTIVE


def plugins():
    """Every plugin of the shell: its id and the folder it lives in."""
    return {json.loads(read(path))["id"]: os.path.dirname(path)
            for path in glob.glob(os.path.join(D, "shell/plugins/**/*manifest.json"), recursive=True)}


ROUTES = routes()
INTERACTIVE = interactive()
PLUGINS = plugins()
QML = {path: read(path) for path in glob.glob(os.path.join(D, "shell/**/*.qml"), recursive=True)}


def ipc_answers(target, method):
    """Does a handler with this name, or the plugin with this id, have this function?"""
    function = re.compile(r"\bfunction %s\(" % re.escape(method))
    for path, text in QML.items():
        mine = 'target: "%s"' % target in text or path.startswith(PLUGINS.get(target, "\0") + os.sep)
        if mine and function.search(text):
            return True
    return False


class Case(unittest.TestCase):
    def check(self, owner, text, optional=()):
        """Everything TEXT runs is there."""
        for name in commands(text):
            self.assertTrue(name in optional or name in HELD or name in REQUIRED or name in BASE, f"{owner}: {name} is not there")
        for plugin in re.findall(r"omarchy-shell (?:-q )?shell (?:summon|toggle) '?([A-Za-z0-9.-]+)", text):
            self.assertIn(plugin, PLUGINS, owner)
        for target, method in re.findall(r"omarchy-shell (?:-q )?'?((?!shell )[a-z][A-Za-z0-9.-]+)'? '?([A-Za-z]+)", text):
            self.assertTrue(ipc_answers(target, method), f"{owner}: {target} has no {method}")

    def route(self, owner, name):
        rows = menu()
        aliases = {a for row in rows.values() for a in row.get("aliases", [])}
        self.assertTrue(name == "root" or name in rows or name in aliases, f"{owner}: no menu route {name}")


class Reader(unittest.TestCase):
    """The reader above finds what a row runs."""

    def test_reader(self):
        for text, want in {
            "a && ! b x || c": "a b c", "[[ $(a get) == \"x\" ]] && b": "a b", "pkill p || q -a": "pkill q",
            "omarchy-launch-tui btop x": "omarchy-launch-tui btop",
            "omarchy-launch-floating-terminal-with-presentation 'a b; c'": "omarchy-launch-floating-terminal-with-presentation a c",
            "if a; then X=1; else b; fi; c \"$X\"": "a b c", "uwsm-app -- a b": "uwsm-app a",
            "a $'b\\'c\n' && d": "a d", "[[ -f ~/x ]]": "", "test -f /x": "",
        }.items():
            self.assertEqual(" ".join(commands(text)), want, text)

    def test_calls(self):
        for call, right in {"system logout": True, "system nap": False, "menu plugin clone": True, "menu plugin eat": False,
                            "theme set nord": True, "no such thing": False, "brightness keyboard up": True,
                            "brightness keyboard sideways": False, "theme": True, "commands": True}.items():
            self.assertEqual(wrong_call(call.split()) == "", right, call)

    def test_outside_terminal(self):
        add = "omarchy-plugin-add"
        self.assertEqual(outside_terminal(f"{IN_TERMINAL} '{add} x'"), set())
        self.assertEqual(outside_terminal(f"{IN_TERMINAL} {add}"), set())
        self.assertEqual(outside_terminal(f"a && {add} x"), {add})


class Menu(Case):
    def setUp(self):
        self.rows = menu()

    def under(self, prefix):
        return [i for i in self.rows if i.startswith(prefix + ".")]

    def test_required_programs(self):
        spec = read(os.path.join(ROOT, "tinkero.spec.in"))
        required = set(" ".join(re.findall(r"^Requires:(.*)$", spec, re.M)).split())
        self.assertEqual(set(REQUIRED.values()) - required, set())
        self.assertEqual(OPTIONAL & required, set(), "no longer optional")
        self.assertIn("tesseract-langpack-eng", required, "the language that omarchy-capture-text reads")

    def test_perl_modules(self):
        """Fedora packages Perl's modules one by one: each one that is used is required by its name."""
        used = set()
        for folder, _, names in os.walk(D):
            for name in names:
                with open(os.path.join(folder, name), encoding="utf-8", errors="replace") as f:
                    for line in f:
                        if re.match(r"\s*perl ", line):
                            used |= set(re.findall(r" -M([A-Z][\w:]+)", line))
        self.assertIn("JSON::PP", used)
        required = re.findall(r"perl\(([\w:]+)\)", read(os.path.join(ROOT, "tinkero.spec.in")))
        self.assertEqual(used - set(required), set())

    def test_needs(self):
        """What a command runs is required, or every row that offers the command asks for it."""
        for command, programs in NEEDS.items():
            script = re.sub(r"^\s*#.*$", "", read(os.path.join(D, "bin", command)), flags=re.M)
            rows = {name: row for name, row in self.rows.items() if command in commands(row.get("action", ""))}
            for program in programs:
                with self.subTest(command=command, program=program):
                    self.assertRegex(script, r"(?<![\w-])%s(?![\w-])" % re.escape(program))
                    if program not in REQUIRED:
                        self.assertIn(program, OPTIONAL)
                        self.assertTrue(rows)
                        for name, row in rows.items():
                            self.assertIn("omarchy-cmd-present " + program, row.get("when", ""), name)

    def test_notification_buttons(self):
        """The program behind a button of a notification is there."""
        seen = 0
        for name in COMMANDS:
            for program in re.findall(r'--action "(?:[^"\\(]|\\.|\$\([^)]*\))*" ([\w-]+)', read(os.path.join(D, "bin", name))):
                seen += 1
                with self.subTest(command=name, program=program):
                    self.assertTrue(program in HELD or program in REQUIRED)
        self.assertGreater(seen, 0)

    def test_terminal(self):
        """A command that asks something, or that needs a password, is opened in a terminal."""
        self.assertTrue({"omarchy-setup-security-fingerprint", "omarchy-remove-security-fingerprint", "omarchy-plugin-add"} <= INTERACTIVE)
        for name, row in self.rows.items():
            with self.subTest(row=name):
                self.assertEqual(outside_terminal(row.get("action", "")), set())
        self.assertEqual(self.rows["setup.security.fingerprint"]["action"], IN_TERMINAL + " omarchy-setup-security-fingerprint")

    def test_nothing_to_remove(self):
        """omarchy-theme-remove says in a terminal only that there is no theme to remove."""
        self.assertIn(".config/omarchy/themes/", self.rows["remove.theme"].get("when", ""))

    def test_commands(self):
        for name, row in self.rows.items():
            here = [p for p in OPTIONAL if "omarchy-cmd-present " + p in row.get("when", "")]
            for field in ("action", "when", "checked", "disabled"):
                with self.subTest(row=name, field=field):
                    self.check(f"{name} {field}", row.get(field, ""), here)
                    for call in re.findall(r"(?<![\w./-])omarchy ([a-z][^;|&'\"]*)", row.get(field, "")):
                        self.assertEqual(wrong_call(call.split()), "", name)

    def test_providers(self):
        known = set(re.findall(r'^    "([a-z-]+)": \{$', read(os.path.join(D, "shell/plugins/menu/Menu.qml")), re.M)) | {"apps"}
        used = {row["provider"] for row in self.rows.values() if "provider" in row}
        self.assertIn("fonts", known)
        self.assertEqual(used - known, set())

    def test_tree(self):
        for name, row in self.rows.items():
            with self.subTest(row=name):
                parent = name.rpartition(".")[0]
                if parent:
                    self.assertIn(parent, self.rows, "no parent")
                if not row.get("action") and not row.get("provider"):
                    self.assertTrue(self.under(name), "empty")
                if "alt" in row:
                    self.assertIn(row["alt"], self.rows)
                self.assertFalse(row.get("provider") and row.get("action"), "a row with an action does not open its provider")

    def test_gone(self):
        for name in GONE:
            with self.subTest(row=name):
                self.assertNotIn(name, self.rows)
                self.assertEqual(self.under(name), [])

    def test_sections(self):
        self.assertEqual([i for i in self.under("install") if not i.startswith("install.ai")], [])
        self.assertEqual(sorted(self.under("remove")), ["remove.security", "remove.security.fingerprint", "remove.theme", "remove.tui"])
        self.assertEqual(len(self.under("appearance.workspace-layout")), 2)
        self.assertIn("/etc/pam.d/omarchy-lock-fingerprint", self.rows["remove.security.fingerprint"]["when"])

    def test_links(self):
        self.assertIn("tinkero-update", commands(self.rows["update.omarchy"]["action"]))
        for name, url in {"omarchy": "https://github.com/dromeropa/tinkero", "hyprland": "https://wiki.hypr.land/",
                          "fedora": "https://docs.fedoraproject.org/"}.items():
            with self.subTest(row=name):
                self.assertRegex(self.rows["learn." + name]["action"], "^omarchy-launch-browser '?" + re.escape(url))

    def test_agents(self):
        found = []
        for name in self.under("install.ai.cli"):
            agent = self.rows[name]["action"].split()[-1].strip("'")
            found.append(agent)
            with self.subTest(row=name):
                self.assertEqual(self.rows[name].get("disabled"), "omarchy-install-ai-cli --check " + agent)
        self.assertEqual(sorted(found), AGENTS)

    def test_defaults(self):
        """A program is offered as the default where the command that sets it finds it installed."""
        for kind, variable in {"browser": "command", "terminal": "terminal", "editor": "editor"}.items():
            script = read(os.path.join(D, "bin/omarchy-default-" + kind))
            choices = {}
            for names, body in re.findall(r"^([a-z_ |-]+)\) (.*;;)$", script, re.M):
                program = re.search(r'\b%s="([^"]+)"' % variable, body)
                if program:
                    choices.update({n: program.group(1) for n in names.split(" | ")})
            self.assertGreater(len(choices), 3)
            rows = self.under("setup.default." + kind)
            self.assertGreater(len(rows), 3)
            for name in rows:
                with self.subTest(row=name):
                    choice = self.rows[name]["action"].split()[1]
                    self.assertIn(choice, choices)
                    self.assertEqual(self.rows[name].get("when"), "omarchy-cmd-present " + choices[choice])
                    if kind == "editor":   # the command prints the program, not the choice
                        choice = choices[choice]
                    self.assertEqual(self.rows[name]["checked"], f'[[ "$(omarchy-default-{kind})" == "{choice}" ]]')

    def test_routes(self):
        """Every menu that something else opens is there."""
        files = list(QML) + glob.glob(os.path.join(D, "bin/*")) + glob.glob(os.path.join(ROOT, "bin/*"))
        seen = 0
        for path in files:
            for line in read(path).split("\n"):
                if re.match(r"\s*(#|//)", line):
                    continue
                for name in re.findall(r"omarchy[- ]menu (?:toggle|summon|open) ([a-z][a-z.-]+)", line):
                    seen += 1
                    self.route(os.path.relpath(path, ROOT), name)
        self.assertGreater(seen, 0)

    def test_named_paths(self):
        """Text that sends a person to a row names one that is there."""
        labels = {name: row["label"] for name, row in self.rows.items()}
        paths = {" > ".join(labels.get(".".join(name.split(".")[:n + 1]), "") for n in range(name.count(".") + 1)) for name in labels}
        named = re.compile(r"\b(?:Appearance|Trigger|Setup|Install|Remove|Update|Learn|System)(?: > [A-Z][A-Za-z-]*(?: [A-Z][a-z]+)*)+")
        seen = 0
        for folder, _, names in os.walk(D):
            for name in names:
                path = os.path.join(folder, name)
                if not name.endswith((".md", ".json", ".py", ".lua", ".sh")) and os.path.basename(folder) not in ("bin", "uwsm"):
                    continue
                for text in named.findall(read(path)):
                    seen += 1
                    with self.subTest(file=os.path.relpath(path, ROOT)):
                        self.assertTrue(any(path.startswith(text) for path in paths), text)
        self.assertGreater(seen, 0)


STAND_IN = r"""
-- A stand-in for Hyprland: prints every binding as tab-separated fields.
local noop = {}
setmetatable(noop, {
  __index = function(_, key) if type(key) == "number" then return nil end return noop end,
  __call = function() return noop end, __len = function() return 0 end,
  __lt = function() return false end, __le = function() return false end,
  __concat = function() return "" end, __tostring = function() return "" end,
})
local function dispatchers(path)
  return setmetatable({}, {
    __index = function(_, key) return dispatchers(path .. "." .. key) end,
    __call = function(_, first) return { path = path, first = first } end,
  })
end
hl = setmetatable({
  dsp = dispatchers("dsp"),
  bind = function(keys, what, options)
    local kind, value = "lua", ""
    if type(what) == "table" then
      if what.path == "dsp.exec_cmd" then kind, value = "exec", what.first
      elseif what.path == "dsp.global" then kind, value = "global", what.first end
    elseif o.bind_commands[what] then kind, value = "exec", o.bind_commands[what] end
    print(keys, tostring((options or {}).release == true), kind, (value:gsub("\n", " ")))
    return noop
  end,
}, { __index = function() return noop end })
package.path = os.getenv("OMARCHY_PATH") .. "/?.lua;" .. package.path
for word in ("helpers monitor-workspaces workspace-modes bindings"):gmatch("%S+") do require("default.hypr." .. word) end
"""


@unittest.skipUnless(shutil.which("lua"), "lua is not installed")
class Keys(Case):
    def load(self, installed=()):
        """The default bindings on a US keyboard, with these optional programs installed."""
        with tempfile.TemporaryDirectory() as home:
            os.makedirs(home + "/bin")
            os.makedirs(home + "/.config/omarchy/defaults")
            for name in installed:
                with open(f"{home}/bin/{name}", "w", encoding="utf-8") as f:
                    f.write("#!/bin/sh\n")
            for name, text in {"keyboard-layouts": "XKBLAYOUT=us\n", "defaults/dictation": "voxtype\n"}.items():
                with open(f"{home}/.config/omarchy/{name}", "w", encoding="utf-8") as f:
                    f.write(text)
            # the few programs the configuration's own loader asks, and nothing else of the host
            for name in ("sh", "find", "sort", "ls", "mkdir"):
                os.symlink(shutil.which(name), f"{home}/bin/{name}")
            run = subprocess.run([shutil.which("lua"), "-"], input=STAND_IN, text=True, capture_output=True,
                                 env={"HOME": home, "PATH": home + "/bin", "OMARCHY_PATH": D})
            self.assertEqual((run.returncode, run.stderr), (0, ""))
            binds = [line.split("\t") for line in run.stdout.splitlines()]
            self.assertGreater(len(binds), 150)
            return binds

    def test_targets(self):
        shortcuts = {tuple(line.split()) for line in read(os.path.join(D, "default/omarchy/shortcuts")).splitlines()
                     if line and not line.startswith("#")}
        for installed in ((), ("btop", "localsend", "voxtype")):
            for keys, _, kind, value in self.load(installed):
                with self.subTest(keys=keys, installed=installed):
                    if kind == "exec":
                        self.check(keys, value, installed)
                        self.assertEqual(outside_terminal(value), set())
                        for name in re.findall(r"omarchy-menu toggle '?([a-z.-]+)", value):
                            self.route(keys, name)
                    elif kind == "global":
                        self.assertIn(tuple(value[len("omarchy:"):].split(".", 1)), shortcuts)

    def test_shortcuts(self):
        for line in read(os.path.join(D, "default/omarchy/shortcuts")).splitlines():
            if not line or line.startswith("#"):
                continue
            kind, name = line.split()
            with self.subTest(shortcut=line):
                if kind == "menu":
                    self.route(line, name)
                elif kind == "panel":
                    self.assertIn(name, PLUGINS)
                elif kind == "ipc":
                    target, _, method = name.rpartition(".")
                    self.assertTrue(ipc_answers(target, method))
                else:
                    self.assertIn(kind, ("audio", "brightness", "panelAt"))

    def test_one_binding_per_chord(self):
        seen = {}
        for keys, release, _, value in self.load(("btop", "localsend", "voxtype")):
            *mods, key = [part.strip() for part in keys.split("+")]
            chord = (tuple(sorted(m.upper() for m in mods)), key.upper(), release)
            with self.subTest(keys=keys):
                self.assertNotIn(chord, seen, f"{value!r} and {seen.get(chord)!r}")
            seen[chord] = value

    def test_chosen_keys(self):
        binds = {keys: value for keys, release, _, value in self.load()}
        self.assertEqual(binds["SUPER + L"], "omarchy-hyprland-workspace-layout-toggle")
        self.assertEqual(metadata("omarchy-hyprland-workspace-layout-toggle")["args"], "[back|dwindle|scrolling]")
        self.assertEqual(binds.get("SUPER + ALT + RETURN"), "omarchy-launch-terminal-tmux")
        self.assertEqual(binds.get("SUPER + CTRL + RETURN"), "omarchy-launch-terminal-herdr")
        self.assertEqual(binds["SUPER + ALT + SPACE"], "omarchy:menu.apps")

    def test_seeded_files(self):
        """The files a person edits offer no switch for what is not there."""
        for path in glob.glob(os.path.join(D, "config/hypr/*.lua")):
            with self.subTest(file=os.path.basename(path)):
                self.assertNotRegex(read(path), "preinstalled|web ?app")


class Launchers(Case):
    def test_launchers(self):
        # foot brings its own icon; the others are in adwaita-icon-theme-legacy, which adwaita-icon-theme requires.
        icons = {"foot", "utilities-terminal", "web-browser", "accessories-text-editor", "applications-development", "applications-system"}
        paths = glob.glob(os.path.join(D, "applications/*.desktop")) + glob.glob(os.path.join(D, "default/applications/*.desktop"))
        self.assertGreater(len(paths), 15)
        for path in paths:
            with self.subTest(launcher=os.path.basename(path)):
                text = read(path)
                self.assertNotIn("X-Omarchy-", text)
                self.assertIn(re.search(r"^Icon=(.*)$", text, re.M).group(1), icons)
                tried = re.findall(r"^TryExec=(.*)$", text, re.M)
                for line in re.findall(r"^Exec=(.*)$", text, re.M):
                    self.check(path, line, [p for p in OPTIONAL if p in tried])


class Skills(Case):
    """Every command a skill names is one the desktop has."""

    @classmethod
    def setUpClass(cls):
        cls.files = glob.glob(os.path.join(SKILLS, "**/*.md"), recursive=True) + [os.path.join(ROOT, "distro/fedora/skills/host.md")]

    def spans(self, path):
        """The code in a page: the lines of its blocks and its inline spans."""
        text = read(path)
        for block in re.findall(r"^ *```[a-z]*\n(.*?)^ *```", text, re.M | re.S):
            yield from block.split("\n")
        for span in re.findall(r"`([^`]+)`", re.sub(r"^ *```.*?^ *```", "", text, flags=re.M | re.S)):
            yield " ".join(span.split())

    def test_commands(self):
        seen = 0
        for path in self.files:
            page = os.path.relpath(path, ROOT)
            for span in self.spans(path):
                code = re.split(r"\s#", span)[0]
                for call in re.findall(r"(?<![\w./-])omarchy((?: [a-z][a-z0-9-]*(?![\w./=-]))+)", code):
                    seen += 1
                    with self.subTest(page=page, call=call):
                        self.assertEqual(wrong_call(call.split()), "")
                for name in re.findall(r"(?<![\w./-])omarchy-[a-z0-9-]*[a-z0-9](?![\w.*<-])", code):
                    with self.subTest(page=page, command=name):
                        self.assertTrue(name in HELD or os.path.isdir(os.path.join(SKILLS, name)))
        self.assertGreater(seen, 60)

    def test_skill_names(self):
        for path in self.files:
            for name in re.findall(r"\bomarchy-(?:make|contribute|diagnose)[a-z-]*", read(path)):
                with self.subTest(page=os.path.relpath(path, ROOT), skill=name):
                    self.assertTrue(name in HELD or os.path.isdir(os.path.join(SKILLS, name)))

    def test_left_out(self):
        gone = re.compile(r"(?i)pacman|\byay\b|\bparu\b|archlinux|omarchy update|copr enable|add-repo|snapshot|speed ?test|"
                          r"background intro|bg intro|web ?apps?\b|\bdock\b|tailscale|factory.reset|video background")
        for path in self.files:
            with self.subTest(page=os.path.relpath(path, ROOT)):
                self.assertEqual(gone.findall(read(path)), [])

    def test_host(self):
        sudo = read(os.path.join(SKILLS, "omarchy/SKILL.md"))
        self.assertNotRegex(sudo, "(?i)passwordless")
        host = read(os.path.join(ROOT, "distro/fedora/skills/host.md"))
        for setting in ("ipv4.dns", "ipv4.ignore-auto-dns yes", "ipv6.dns", "ipv6.ignore-auto-dns yes"):
            self.assertIn(setting, host)

    def test_links(self):
        for path in self.files:
            for name in re.findall(r"\]\(([a-z-]+\.md)\)", read(path)):
                with self.subTest(page=os.path.relpath(path, ROOT), link=name):
                    self.assertTrue(name == "host.md" or os.path.exists(os.path.join(os.path.dirname(path), name)))


if __name__ == "__main__":
    unittest.main()
