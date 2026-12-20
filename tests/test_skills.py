#!/usr/bin/env python3
"""The skills, which are the guides a coding agent reads and then follows with the user's rights, say
only what is true here: every command in them exists and takes the arguments shown, every path and
link leads to something that is installed, and every other program and package they name is on a
checked list (tests/fixtures/skill-programs.tsv). Nothing is run: the commands are read from the
"# omarchy:" lines in desktop/bin, the way the omarchy command itself finds them."""
import glob
import itertools
import os
import re
import shlex
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESKTOP = os.path.join(ROOT, "desktop")
SKILLS = os.path.join(DESKTOP, "default/agents/skills")
HOST = os.path.join(ROOT, "distro/fedora/skills")   # build/install-desktop puts these into the omarchy skill
PROGRAMS = os.path.join(ROOT, "tests/fixtures/skill-programs.tsv")
PKGMAP = os.path.join(ROOT, "distro/fedora/pkgmap.tsv")

# What a command takes beyond its "# omarchy:args=" line, or where that line is too short to check
# by. The words must stand in the command's own file.
ARGS = {
    "omarchy-capture-screenshot": "[smart|region|windows|fullscreen|scroll] [copy|save] [--editor=<overlay|window>]",
    "omarchy-battery-limit": "[status [--shell]|on|off|once|toggle]",
    "omarchy-display-text-size": "[<size>|reset]",
    "omarchy-menu-keybindings": "[--print]",
    "omarchy-menu": "[toggle|summon|close|refresh|ping] <route>",
}
# ... except these, which omarchy-capture-screenshot hands to omasnap as they are.
PASSED_ON = {"--editor", "overlay", "window"}
PLACEMENT = "[--section <left|centerBegin|center|centerEnd|tray|right>] [--index <n>] [--before <id>] [--after <id>]"
# Lower-case words in code that are neither a program nor a package: a new one is put here, or on the
# list of programs, by a person who looked.
WORDS = set("""
accent background blue brown cyan foreground green magenta mode muted orange red selection yellow
active center copy enabled few left many none off one opacity other pt right save state status text tray
eng+deu visible width x disabled export import property disable-feature with-fingerprint tea-house
""".split())
# Ways to speak of the commands as a whole.
GENERAL = {"omarchy-*", "omarchy <group> <action>", "omarchy <group> --help", "omarchy --help"}
SEP, ANY = "\x1f", "\x01"


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def guides():
    """{path as installed under default/agents/skills: text}"""
    found = {}
    for path in glob.glob(SKILLS + "/**/*.md", recursive=True):
        found[os.path.relpath(path, SKILLS)] = read(path)
    for path in glob.glob(HOST + "/*.md"):
        found["omarchy/" + os.path.basename(path)] = read(path)
    return found


def installed(path):
    """Whether PATH, which may hold a * or a <placeholder>, is in the package."""
    path = re.sub(r"<[^>]*>", "*", path).rstrip("/.")
    for place, source in (("/usr/share/tinkero/pkgmap.tsv", "distro/fedora/pkgmap.tsv"),
                          ("/usr/share/tinkero/session/applications", "desktop/applications"),
                          ("/usr/share/tinkero/fastfetch", "desktop/etc/fastfetch"),
                          ("/usr/share/tinkero", None),
                          ("/usr/share/omarchy", "desktop")):
        if path == place or path.startswith(place + "/"):
            if source is None:
                return path == place
            rest = path[len(place):]
            if place == "/usr/share/omarchy" and re.match(r"/(etc|origin\.tsv)(/|$)", rest):
                return False   # build/install-desktop takes these out of the tree
            return bool(glob.glob(os.path.join(ROOT, source) + rest))
    return False


class Commands:
    def __init__(self):
        self.args, self.routes = {}, {}
        for path in glob.glob(DESKTOP + "/bin/omarchy-*"):
            name = os.path.basename(path)
            meta, subcommands = {}, []
            for key, value in re.findall(r"^# omarchy:([a-z-]+)=(.*)$", read(path), re.M):
                if key == "subcommand":
                    subcommands.append(value.split(" — ")[0])
                meta[key] = value
            self.args[name] = ARGS.get(name) or meta.get("args") or " | ".join(subcommands)
            first, _, rest = name[len("omarchy-"):].partition("-")
            route = ("omarchy " + meta.get("group", first) + " " + meta.get("name", rest.replace("-", " "))).strip()
            for r in [route] + [a.strip() for a in meta.get("aliases", meta.get("alias", "")).split("|") if a.strip()]:
                self.routes[r] = name

    def find(self, words):
        """(the command's file, its arguments) for a command line, or None."""
        if words[0].startswith("omarchy-"):
            return (words[0], words[1:]) if words[0] in self.args else None
        for n in range(len(words), 1, -1):
            if "omarchy-" + "-".join(words[1:n]) in self.args:
                return "omarchy-" + "-".join(words[1:n]), words[n:]
            if " ".join(words[:n]) in self.routes:
                return self.routes[" ".join(words[:n])], words[n:]
        return None

    def group(self, name):
        return any(r.startswith("omarchy " + name + " ") for r in self.routes)


# --- one notation for both sides: "a | b", "[optional]", "<placeholder>", "<one|two>", "more..."

def parse(spec):
    """SPEC as alternatives; each is a list of (kind, value, repeated)."""
    spec = spec.replace("[placement]", PLACEMENT).replace("property=value", "<property>=<value>")
    pos = 0

    def alternatives(end):
        nonlocal pos
        found = [[]]
        while pos < len(spec):
            c = spec[pos]
            if c == end:
                break
            if c == "|":
                pos += 1
                found.append([])
            elif c == " ":
                pos += 1
            elif c == "[" :
                pos += 1
                inner = alternatives("]")
                pos += 1
                found[-1].append(("optional", inner, repeated()))
            else:
                m = re.compile(r"(?:<[^>]*>|\[@?[A-Z@]+\]|[^\s|\[\]<])+").match(spec, pos)
                word = m[0]
                pos = m.end()
                more = word.endswith("...")
                word = word[:-3] if more else word
                found[-1].append(("word", word, more or repeated()))
        return found

    def repeated():
        nonlocal pos
        if spec.startswith("...", pos):
            pos += 3
            return True
        return False
    return alternatives(None)


def choices(word):
    """The literal words that WORD of a notation stands for, with ANY where a person puts a value."""
    parts = []
    for part in re.split(r"(<[^>]*>)", word):
        if part.startswith("<"):
            inner = part[1:-1]
            parts.append([w for w in inner.split("|") if w != "..."] if "|" in inner else [ANY])
        else:
            parts.append([part])
    return ["".join(p) for p in itertools.product(*parts)]


def pattern(alternatives, only=False):
    """A regular expression over SEP-ended words. ONLY: these stand alone in brackets, where a bare
    lower-case word is a placeholder ("[name]")."""
    found = []
    for sequence in alternatives:
        text = ""
        for kind, value, more in sequence:
            if kind == "optional":
                item = "(?:" + pattern(value, only=len(value) == 1 and len(value[0]) == 1) + ")"
                text += item + ("*" if more else "?")
                continue
            words = []
            for word in choices(value):
                if only and re.fullmatch(r"[a-z][a-z-]*", word):
                    word = ANY
                word = re.escape(word).replace(re.escape(ANY), "[^%s]+" % SEP)
                word = re.sub(r"[A-Z]{3,}|X|Y$", "[^%s]+" % SEP, re.sub(r"\\\[(.*?)\\\]", r"(?:\1)?", word))
                # a placeholder in the guide ("<name>") may stand for a word of the command's choice
                words.append(word if word.startswith(("\\-", "[", "-")) else word + "|" + ANY)
            text += "(?:(?:" + "|".join(words) + ")" + SEP + ")" + ("+" if more else "")
        found.append(text)
    return "(?:" + "|".join(found) + ")"


def sentences(alternatives):
    """Every command line that a notation in a guide stands for, as lists of words."""
    found = []
    for sequence in alternatives:
        items = []
        for kind, value, _ in sequence:
            items.append([[]] + sentences(value) if kind == "optional" else [[w] for w in choices(value)])
        found += [sum(combination, []) for combination in itertools.product(*items)]
    return found


def code(text):
    """(lines of the bash blocks, code in the text), comments of the blocks in the second as well."""
    blocks, prose = [], text
    for block in re.findall(r"(?ms)^[ \t]*```bash\n(.*?)^[ \t]*```", text):
        block = block.replace("\\\n", " ")
        for line in block.split("\n"):
            line, comment = split_comment(line.strip())
            blocks.append(line)
            prose += "\n" + comment
    prose = re.sub(r"(?ms)^[ \t]*```.*?^[ \t]*```", "", prose)
    spans = [" ".join(s.split()).replace("\\|", "|") for s in re.findall(r"`([^`]+)`", prose)]
    return [b for b in blocks if b], spans


def split_comment(line):
    quote = ""
    for i, c in enumerate(line):
        if quote:
            quote = "" if c == quote else quote
        elif c in "\"'":
            quote = c
        elif c == "#" and (i == 0 or line[i - 1] == " "):
            return line[:i].strip(), line[i:]
    return line, ""


def pieces(line):
    """The commands in one line of a block, with those inside $( )."""
    inner = re.findall(r"\$\(([^()]*)\)", line)
    line = re.sub(r"\$\([^()]*\)", "X", line)
    quoted = []
    line = re.sub(r"\"[^\"]*\"|'[^']*'", lambda m: (quoted.append(m[0]), "\x02%d\x02" % (len(quoted) - 1))[1], line)
    parts = re.split(r"\s+\|\s+|\s*&&\s*|;\s*", line)
    return inner + [re.sub("\x02(\\d+)\x02", lambda m: quoted[int(m[1])], p).strip() for p in parts if p.strip()]


def programs_in(words):
    """The programs and packages one command names: its first word, the command that sudo or pkexec
    runs, and what dnf and flatpak are told to install or remove. Placeholders are skipped."""
    found, words = [], list(words)
    name = r"[a-z][a-z0-9+-]*[a-z0-9]|[a-z]"
    while words and re.fullmatch(name, words[0]) and not words[0].startswith(("omarchy", "tinkero")):
        found.append(words[0])
        first, words = words[0], words[1:]
        if first in ("sudo", "pkexec"):
            while words and words[0].startswith("-"):
                words = words[2:] if words[0] in ("-u", "--user") else words[1:]
            continue
        rest = [w for w in words if not w.startswith("-")]
        if first == "dnf" and rest[:1] in (["install"], ["remove"]):
            found += [w for w in rest[1:] if re.fullmatch(r"[a-z0-9][a-z0-9._+-]*", w)]
        if first == "flatpak" and rest[:1] == ["install"]:
            found += [w for w in rest[1:] if w != "flathub" and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", w)]
        break
    return found


def our_calls(text):
    """(call, whether it stands in the prose) for every command of ours in a guide, as written there."""
    blocks, spans = code(text)
    lines = [p for line in blocks for p in pieces(line)]
    nested = re.findall(r'run\("(omarchy-[^"]*)"\)', text)
    return [(x, x in spans) for x in lines + spans + nested if re.match(r"(omarchy|tinkero)[- ]", x)]


class Skills(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.guides, cls.commands = guides(), Commands()
        cls.skills = {name.split("/")[0] for name in cls.guides}
        cls.programs = {}
        for line in read(PROGRAMS).split("\n"):
            if line and not line.startswith("#"):
                kind, name, package = line.split("\t")
                cls.programs[name] = (kind, package)

    def problem(self, call, prose=False):
        """What is wrong with one call, or None. In PROSE a command may be named without its arguments."""
        if call in GENERAL:
            return None
        if call.startswith("tinkero-"):
            name, *rest = call.split()
            path = next((p for p in ("bin/", "distro/fedora/bin/") if os.path.exists(os.path.join(ROOT, p + name))), None)
            if path is None:
                return "no such command"
            missing = [w for w in rest if w.startswith("--") and w not in read(os.path.join(ROOT, path + name))]
            return "does not take " + " ".join(missing) if missing else None
        call = re.sub(r"^(omarchy \S+) <app>$", r"\1 ...", call)
        quoted = []
        call = re.sub(r"\"[^\"]*\"|'[^']*'", lambda m: (quoted.append(m[0]), ANY)[1], call)
        words = call.split()
        if words[-1] == "...":
            return None if len(words) == 3 and self.commands.group(words[1]) else self.problem(" ".join(words[:-1]), prose)
        words = [w for w in words if not re.match(r"\d?>", w)]
        if words[:2] == ["omarchy", "commands"]:
            return None if set(words[2:]) <= {"--all", "--json", "--markdown", "--check"} else "unknown option"
        if len(words) == 2 and self.commands.group(words[1]):
            return None
        if words[-1] == "--help":
            return None if self.commands.find(words[:-1]) or len(words) == 3 and self.commands.group(words[1]) else "no such command"
        # A placeholder for several words ("<script>") never belongs to the command's own name; a choice
        # can ("monitor scaling|resolution|rotate"), so the notation is written out first.
        line = re.sub(r"(?<![^ ])([a-z-]+(?:\|[a-z-]+)+)(?![^ ])", r"<\1>", " ".join(words))
        for sentence in sentences(parse(line)):
            found = self.commands.find(sentence)
            if found is None:
                return "no such command: " + " ".join(sentence).replace(ANY, "X")
            name, rest = found
            if prose and not rest:
                continue
            if name == "omarchy-shell":
                fault = self.ipc([w for w in rest if w != "-q"])
                if fault:
                    return fault
                continue
            if name == "omarchy-toggle" and rest and not self.toggle(rest[0]):
                return "nothing reads the toggle " + rest[0]
            spec = self.commands.args[name]
            if not re.fullmatch(pattern(parse(spec)), "".join(w + SEP for w in rest)):
                return "%s takes: %s, not: %s" % (name, spec or "nothing", " ".join(rest).replace(ANY, "X"))
        return None

    def ipc(self, words):
        """omarchy-shell TARGET FUNCTION ...: the shell has both."""
        if not words:
            return None
        files = [read(p) for p in glob.glob(DESKTOP + "/shell/**/*.qml", recursive=True)]
        holders = [t for t in files if 'target: "%s"' % words[0] in t]
        if not any(re.search(r"function %s\(" % re.escape(words[1]), t) for t in holders):
            return "the shell has no %s %s" % (words[0], words[1])
        return None

    def toggle(self, flag):
        return any(flag in read(p) for p in glob.glob(DESKTOP + "/bin/*") if not p.endswith("/omarchy-toggle"))

    def test_the_commands_exist_and_take_these_arguments(self):
        checked = 0
        for guide, text in sorted(self.guides.items()):
            for call, prose in our_calls(text):
                if call in self.skills:
                    continue
                checked += 1
                with self.subTest(guide=guide, call=call):
                    self.assertIsNone(self.problem(call, prose))
        self.assertGreater(checked, 150, "the guides are read")

    def test_the_check_itself(self):
        for call, good in (
                ("omarchy theme set <name>", True), ("omarchy theme set", False), ("omarchy theme sets <name>", False),
                ("omarchy toggle bar [on|off]", True), ("omarchy toggle bar [on|of]", False),
                ("omarchy agent account copy", False), ("omarchy agent account transfer <id>", False),
                ("omarchy bar move omarchy.clock --section right", True), ("omarchy bar move omarchy.clock --section middle", False),
                ("omarchy hyprland monitor scaling|resolution --monitor <name> ...", True),
                ("omarchy hyprland monitor scale --monitor DP-1 1.5", False),
                ("omarchy-shell shell reloadPlugins", True), ("omarchy-shell shell reloadAll", False),
                ("omarchy toggle crash-capture", True), ("omarchy toggle crash-captures", False),
                ("omarchy update", False), ("omarchy pkg aur add <name>", False),
                ("tinkero-provision --plan", True), ("tinkero-provision --undo", False)):
            with self.subTest(call=call):
                self.assertEqual(self.problem(call) is None, good, self.problem(call))

    def test_words_beyond_the_args_line_are_in_the_command(self):
        for name, spec in ARGS.items():
            for word in re.findall(r"--?[a-z-]+|[a-z]{3,}", re.sub(r"<[a-z]+>", "", spec)):
                if word not in PASSED_ON:
                    self.assertIn(word, read(os.path.join(DESKTOP, "bin", name)), name)

    def test_every_name_of_ours_is_a_command_or_a_skill(self):
        for guide, text in self.guides.items():
            for name in set(re.findall(r"(?<![\w./~-])((?:omarchy|tinkero)-[a-z][a-z-]*[a-z])(?![\w.-]*/)", text)):
                with self.subTest(guide=guide, name=name):
                    ours = [os.path.join(ROOT, d, name) for d in ("desktop/bin", "bin", "distro/fedora/bin")]
                    # omarchy-menu.jsonc and the like are files in the tree
                    files = any(name + "." in f for _, _, fs in os.walk(DESKTOP) for f in fs)
                    self.assertTrue(name in self.skills or files or any(map(os.path.exists, ours)))

    def test_the_paths_are_installed(self):
        checked = 0
        for guide, text in self.guides.items():
            text = text.replace("$OMARCHY_PATH", "/usr/share/omarchy")
            for path in re.findall(r"/usr/share/(?:omarchy|tinkero)(?:/(?:<[^>]*>|[\w.*/-])*)?", text):
                checked += 1
                with self.subTest(guide=guide, path=path):
                    self.assertTrue(path.endswith("/host.md") or installed(path))
        self.assertGreater(checked, 25)
        self.assertFalse(installed("/usr/share/omarchy/migrations"))
        self.assertFalse(installed("/usr/share/omarchy/origin.tsv"))

    def test_the_links_lead_somewhere(self):
        for guide, text in self.guides.items():
            here = os.path.dirname(guide)
            for label, target in re.findall(r"\[([^\]]*)\]\(([^)]*)\)", text):
                with self.subTest(guide=guide, link=target):
                    if not target.startswith("https://"):
                        self.assertIn(os.path.normpath(os.path.join(here, target)), self.guides)
            for name in set(re.findall(r"[\w-]+\.md\b", text)) - {"AGENTS.md"}:
                with self.subTest(guide=guide, name=name):
                    self.assertTrue(here + "/" + name in self.guides or "omarchy/" + name in self.guides)

    def test_the_skills_can_be_found(self):
        for skill in self.skills:
            head = re.match(r"---\nname: (\S+)\ndescription: >\n((?:  .*\n)+)---\n", self.guides[skill + "/SKILL.md"])
            self.assertIsNotNone(head, skill)
            self.assertEqual(head[1], skill)

    def named(self):
        """{program or package the guides name outside our own: guide}, and how it is used."""
        found = {}
        agents = set(re.findall(r"[a-z-]+", self.commands.args["omarchy-default-agent"]))
        for guide, text in self.guides.items():
            blocks, spans = code(text)
            for part in [p for line in blocks for p in pieces(line)] + spans:
                words = re.sub(r"^(?:[A-Z_]+=(?:\"[^\"]*\"|\S*)\s+)+|^\w+=\(", "", part).split()
                while words and words[0] in ("do", "done", "while", "for", "in"):
                    words = [] if words[0] == "for" else words[1:]
                for word in programs_in(words):
                    found[word] = guide
        return {w: g for w, g in found.items() if w not in WORDS | agents | BUILTINS}

    def test_every_program_is_on_the_checked_list(self):
        named = self.named()
        self.assertGreater(len(named), 40, "the guides name more than this: the reading has gone wrong")
        self.assertEqual({w: g for w, g in named.items() if w not in self.programs}, {},
                         "look each up in a Fedora 45 container and add it to " + os.path.relpath(PROGRAMS, ROOT))
        everything = "\n".join(self.guides.values())
        self.assertEqual([p for p in self.programs if not re.search(r"(?<![\w.+-])%s(?![\w+-])" % re.escape(p), everything)], [],
                         "on the list, in no guide")

    def test_the_packages_of_omarchy_pkg_are_mapped(self):
        mapped = {line.split("\t")[0] for line in read(PKGMAP).splitlines() if line and not line.startswith("#")}
        for guide, text in self.guides.items():
            blocks, spans = code(text)
            for part in [p for line in blocks for p in pieces(line)] + spans:
                words = part.split()
                if words[:3] in (["omarchy", "pkg", "add"], ["omarchy", "pkg", "drop"], ["omarchy-pkg-add"], ["omarchy-pkg-drop"]) or \
                        words[:1] in (["omarchy-pkg-add"], ["omarchy-pkg-drop"]):
                    names = words[1:] if words[0].startswith("omarchy-") else words[3:]
                    for name in names:
                        if re.fullmatch(r"[a-z0-9][a-z0-9.+_-]*", name):
                            self.assertIn(name, mapped, "%s: omarchy pkg knows no '%s' (distro/fedora/pkgmap.tsv)" % (guide, name))

    def test_the_check_of_programs_itself(self):
        """What the reading of a command finds, for the shapes that hide a name behind another."""
        cases = {
            "sudo apt-get install foo": {"sudo", "apt-get"},
            "sudo dnf install -y nonexistent": {"sudo", "dnf", "nonexistent"},
            "pkexec dnf remove -y a b": {"pkexec", "dnf", "a", "b"},
            "dnf install <package>": {"dnf"},
            "flatpak install flathub org.example.App": {"flatpak", "org.example.App"},
            "sudo -u alice ls": {"sudo", "ls"},
        }
        for line, want in cases.items():
            self.assertEqual(set(programs_in(line.split())), want, line)

    def test_no_promise_of_hot_reload(self):
        """The bar runs the code it first read from a plugin: an edit needs omarchy restart shell."""
        for guide, text in self.guides.items():
            for words in ("reload automatically", "reloads automatically", "reloadPlugins", "hot-reload on save"):
                self.assertNotIn(words, text, guide)

    def test_nothing_of_arch(self):
        for guide, text in self.guides.items():
            for word in ("pacman", "yay", "paru", "makepkg", "mkinitcpio", "limine", "archlinux", "snapper"):
                self.assertNotRegex(text.lower(), r"\b%s\b" % word, guide)

    def test_the_icons_come_from_the_installed_version(self):
        version = re.search(r"(?m)^Version:\s+(\S+)", read(os.path.join(ROOT, "distro/fedora/specs/tinkero-nerd-fonts.spec")))[1]
        self.assertEqual(re.findall(r"nerd-fonts/([^/]+)/glyphnames", self.guides["omarchy-make-plugin/SKILL.md"]), ["v" + version])

    def test_downloads_are_only_data(self):
        """What a guide fetches is read or saved, never run, and comes from addresses it names itself."""
        for guide, text in self.guides.items():
            self.assertNotRegex(text, r"(curl|wget)[^\n]*\|\s*(sudo |env )?(ba|z|)sh\b", guide)
            for line in code(text)[0]:
                for url in re.findall(r"https?://\S+", line):
                    self.assertRegex(url, r"^https://(raw\.githubusercontent\.com/ryanoasis/nerd-fonts/v|wallhaven\.cc/api/v1/search\?|"
                                          r"w\\\\\.wallhaven|debuginfod\.fedoraproject\.org/)", guide)


BUILTINS = set("cd echo trap read set exec".split())


if __name__ == "__main__":
    unittest.main()
