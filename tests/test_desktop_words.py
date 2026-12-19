#!/usr/bin/env python3
"""The words of the desktop: every English string in default/i18n/en has a reader, every lookup has a
string, and the few names that two files must agree on are the same in both. That nothing a person
reads says Omarchy is ci/gate-branding's work, on the installed payload."""
import json
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "desktop")
EN = os.path.join(D, "default/i18n/en")

# Strings that no file names in full, each with the place that reads or builds it.
READ_ELSEWHERE = {
    "cli": {
        "capture.screenshotSaved": "omasnap --notify reads it from cli.json (bin/omarchy-capture-screenshot)",
        "capture.screenshotSavedCopied": "omasnap --notify (bin/omarchy-capture-screenshot)",
        "capture.screenshotOpen": "omasnap --notify (bin/omarchy-capture-screenshot)",
        "capture.screenshotEdit": "omasnap --notify (bin/omarchy-capture-screenshot)",
    },
    "shell": {},
    "menu": {"root": "the first page's title, menuCatalog.root in shell/plugins/menu/Menu.qml"},
}
# omarchy-i18n calls whose key is only known at run time, each with the reason it is safe.
BUILT_FOR_CLI = {
    "bin/omarchy-agent-account-state": "tr(lookup, english) there: every caller writes its key as 'omarchy-i18n <key>', which the check reads",
}
KEY = r"[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)+"
COMMENT = re.compile(r"^\s*(#|//)")


def read(*path):
    with open(os.path.join(D, *path), encoding="utf-8") as f:
        return f.read()


def catalog(name):
    with open(os.path.join(EN, name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def sources():
    """(path, text without its comment lines) of every text file but the strings themselves."""
    for folder, _, names in os.walk(D):
        if folder == EN:
            continue
        for name in names:
            path = os.path.join(folder, name)
            try:
                with open(path, encoding="utf-8") as f:
                    text = f.read()
            except UnicodeDecodeError:
                continue
            if name != "origin.tsv":
                yield os.path.relpath(path, D), "\n".join(line for line in text.split("\n") if not COMMENT.match(line))


def rows():
    """{id: row} of the menu file: one row a line."""
    found = {}
    for line in read("default/omarchy/omarchy-menu.jsonc").split("\n"):
        m = re.match(r'\s*"([a-z0-9.-]+)"\s*:\s*(\{.*\}),?\s*$', line)
        if m:
            found[m[1]] = json.loads(m[2])
    return found


class Strings(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.used = {"cli": set(), "shell": set(), "menu": set(rows())}
        cls.literal, cls.built, cls.built_cli = set(), [], set()
        for path, text in sources():
            cls.used["cli"] |= set(re.findall(r'omarchy-i18n(?:\s+--count\s+\S+)?\s+"?(' + KEY + ")", text))
            # a key that holds a "$", in shell, or a name instead of a string, in a list of arguments
            if re.search(r'omarchy-i18n(?:\s+--count\s+\S+)?\s+"?[^"\s)]*\$|[\'"]omarchy-i18n[\'"]\s*,\s*[A-Za-z_]', text):
                cls.built_cli.add(path)
            if path.startswith("shell/") and path.endswith((".qml", ".js")):
                cls.used["shell"] |= set(re.findall("[\"'](" + KEY + ")[\"']", text))
                cls.literal |= set(re.findall(r'I18n\.tn?\(\s*"(' + KEY + ')"', text))
                cls.built += [(path, call) for call in re.findall(r"I18n\.tn?\(\s*[^\"'\s)][^\n]*", text)]

    def test_the_catalogs(self):
        self.assertEqual(sorted(os.listdir(EN)), ["cli.json", "menu.json", "shell.json"])   # a file nobody opens is not held

    def test_every_string_is_read(self):
        for name in ("cli", "shell", "menu"):
            with self.subTest(catalog=name):
                unused = sorted(set(catalog(name)) - self.used[name] - set(READ_ELSEWHERE[name]))
                self.assertEqual(unused, [], f"{name}.json: {len(unused)} strings nobody reads")

    def test_the_written_list_is_needed(self):
        for name, keys in READ_ELSEWHERE.items():
            for key in keys:
                with self.subTest(key=key):
                    self.assertIn(key, catalog(name))
                    self.assertNotIn(key, self.used[name], "a file names it: take it off the list")

    def test_every_lookup_has_a_string(self):
        self.assertGreater(len(self.used["cli"]), 150)
        self.assertGreater(len(self.literal), 200)
        self.assertEqual(sorted(self.used["cli"] - set(catalog("cli"))), [])
        self.assertEqual(sorted(self.literal - set(catalog("shell"))), [])
        self.assertEqual(self.built, [], "a key built at run time: give its strings rows in READ_ELSEWHERE, and allow it here")

    def test_command_keys_built_at_run_time_are_written_down(self):
        self.assertEqual(sorted(self.built_cli), sorted(BUILT_FOR_CLI))

    def test_the_menu_strings_are_the_rows(self):
        strings = catalog("menu")
        for name, row in rows().items():
            with self.subTest(row=name):
                self.assertEqual({k: row[k] for k in ("label", "title", "description") if k in row}, strings.get(name))


class Names(unittest.TestCase):
    def test_cursor(self):
        self.assertEqual(rows()["setup.default.editor.cursor"]["label"], "Cursor")
        self.assertRegex(read("bin/omarchy-default-editor"), r'(?m)^cursor\) .*name="Cursor"')
        self.assertNotIn("Grok Build", read("bin/omarchy-theme-set-vscode"))

    def test_nothing_local_is_offered(self):
        self.assertNotRegex(catalog("shell")["agents.addKinds"], "(?i)local")

    def test_every_described_group_has_a_command(self):
        described = set(re.findall(r"(?m)^GROUP_DESCRIPTIONS\[(\w+)\]=", read("bin/omarchy")))
        held = set()
        for name in os.listdir(os.path.join(D, "bin")):
            if name.startswith("omarchy-"):
                group = re.search(r"(?m)^# *omarchy:group=(\S+)", read("bin", name))
                held.add(group[1] if group else name.split("-")[1])
        self.assertGreater(len(described), 30)
        self.assertEqual(sorted(described - held), [])

    def test_the_input_method_theme_names_its_origin(self):
        self.assertIn("Author=Tinkero (from Omarchy)", read("default/themed/fcitx5-theme.conf.tpl"))

    def test_the_menu_key_sorts_first(self):
        label = re.search(r'o\.bind\("SUPER \+ SPACE", "([^"]+)"', read("default/hypr/bindings/utilities.lua"))[1]
        self.assertEqual(label, "Tinkero menu")
        self.assertIn(f"match(line, /{label}/)", read("bin/omarchy-menu-keybindings"))

    def test_vscode_theme(self):
        text = read("bin/omarchy-theme-set-vscode")
        self.assertEqual(re.search(r'"label": "([^"]+)"', text)[1], "Tinkero")
        self.assertIn('theme_name="Tinkero"', text)          # the setting names the theme by its label

    def test_pi_mark(self):
        mark = re.findall(r'^  "([#.]+)",$', read("default/agents/pi/extensions/backdrop.ts"), re.M)
        self.assertEqual({len(r) for r in mark}, {len(mark)})
        self.assertEqual(mark[0], "#" * len(mark))            # branding/mark.svg is a T: a bar,
        self.assertEqual(len(set(mark)), 2)                   # and one stem under its middle
        self.assertRegex(mark[-1], r"^\.+#+\.+$")
        self.assertEqual(mark[-1], mark[-1][::-1])

    def test_manifests(self):
        seen = 0
        for path, text in sources():
            if path.startswith("shell/plugins/") and path.endswith("manifest.json"):
                with self.subTest(manifest=path):
                    seen += 1
                    self.assertEqual(json.loads(text)["author"], "Tinkero (from Omarchy)")
        self.assertGreater(seen, 20)

    def test_boot_splash_and_left_out_apps(self):
        for path, text in sources():
            if "splash_accent" in text:
                self.fail(f"{path}: splash_accent has no reader")
        for path in ("default/hypr/looknfeel.lua", "default/hypr/apps/omarchy-shell.lua"):
            self.assertNotRegex(read(path), "(?i)boot.splash|plymouth|startup_hold_layer")
        for path in ("shell/Commons/Util.qml", "shell/services/AppLibrary.qml"):
            self.assertNotRegex(read(path), "omaview|omacut")

    def test_logos_are_in_branding(self):
        for name in ("logo.txt", "logo.svg", "icon.txt", "icon.png"):
            self.assertFalse(os.path.exists(os.path.join(D, name)), f"desktop/{name}: upstream's; branding/ has ours")


if __name__ == "__main__":
    unittest.main()
