#!/usr/bin/env python3
"""What the menu offers exists: every command is held or comes from a package tinkero requires, and
every submenu has rows. No command of the desktop is run."""
import glob
import json
import os
import re
import shlex
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "desktop")
COMMANDS = sorted(os.listdir(os.path.join(D, "bin")))
HELD = set(COMMANDS) | set(os.listdir(os.path.join(ROOT, "bin")))

# Programs a row, a key or a launcher runs by itself: the package that tinkero.spec.in requires for it.
REQUIRED = {"hyprpicker": "hyprpicker", "uwsm-app": "uwsm", "foot": "foot"}
# Programs of Fedora's own base system.
BASE = {"systemctl", "pkill", "grep", "eject"}
# Programs nothing requires: what names one is offered only where it is installed.
OPTIONAL = {"btop", "localsend"}
SHELL_WORDS = {"!", "if", "then", "else", "elif", "fi", "do", "done", "{", "}"}
BUILTINS = {"test", "[", "echo", "compgen", "command"}
# These run the command given to them as arguments.
WRAPPERS = {"omarchy-launch-floating-terminal-with-presentation", "omarchy-launch-tui", "omarchy-launch-or-focus-tui",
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


def plugins():
    """Every plugin of the shell: its id and the folder it lives in."""
    return {json.loads(read(path))["id"]: os.path.dirname(path)
            for path in glob.glob(os.path.join(D, "shell/plugins/**/*manifest.json"), recursive=True)}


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

    def test_commands(self):
        for name, row in self.rows.items():
            here = [p for p in OPTIONAL if "omarchy-cmd-present " + p in row.get("when", "")]
            for field in ("action", "when", "checked", "disabled"):
                with self.subTest(row=name, field=field):
                    self.check(f"{name} {field}", row.get(field, ""), here)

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


if __name__ == "__main__":
    unittest.main()
