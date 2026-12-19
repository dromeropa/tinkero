# Tinkero 45 stage 2: the desktop

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tinkero's repository holds its own trimmed, Fedora-ready, Tinkero-branded desktop from Omarchy v4.6.1, and the `tinkero` 45.0 package builds from it.

**Architecture:** 854 chosen files are imported byte for byte into `desktop/`. The build switches to that folder straight away and the old patch machinery goes, so every later edit is an ordinary commit checked by one set of gates. The Fedora edits, menu and branding follow, and a VM check of the built package closes the stage.

**Tech Stack:** bash, Python standard library, QML and JavaScript (Quickshell), Lua (Hyprland), RPM, ImageMagick, podman, QEMU.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (sections 3, 4, 5 and 7), with `docs/research/tinkero-45-stage-0-findings.md`.

## Choices made here

Diego approved the plan on 2026-12-19 with one change, the screensaver (item 4). Everything else follows the approved design.

1. **Trimmed beyond the design**, because the design calls its count a ceiling. Each can come back later as a feature:
   - menu rows for Git setup, host name, time zone, Wi-Fi QR code and reading a QR code from the screen;
   - usage readers for AI providers whose agent Tinkero does not offer (DeepSeek, Devin, Fireworks, Grok Bot, Hermes, Kimchi, Kimi, MiniMax, OpenRouter, Synthetic, Vibe, Z.ai, Ollama);
   - theme colours for Hermes, T3 Code, Obsidian, and Asus, Framework and Razer keyboards.
2. **Agents offered**, thirteen, all of which mise can install: Pi, Oh My Pi, OpenCode, Claude Code, Codex, Crush, Grok, Antigravity, Copilot, Muse, Cursor, Qwen, Amp.
3. **The Install menu holds only those agents.** Choosing a default browser, editor or terminal lists the ones already installed. Programs come from GNOME Software, `dnf`, or asking the agent.
4. **The screensaver is in** (Diego, 2026-12-19). In v4.6.1 it is a separate program, `omarchy-screensaver` (Rust, MIT), which stage 0 missed. Task 7 packages it, drawing Tinkero's logo.
5. **Wallpapers need your eyes once.** Upstream re-encoded its pictures, so the design's checksum rule carries over only 11 of the 58 approved pictures it still ships. The other 47 look the same when compared as images. There are also 20 new ones. Task 6 makes one contact sheet of these 67 and stops until you answer. Until then, a theme with no approved picture shows a Tinkero wordmark.
6. **Nothing is published in this stage.** Version 45.0 and the screensaver go to COPR in stage 3, when a fresh install can also be set up properly.

## Global Constraints

- Source: Omarchy v4.6.1, commit `9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c`, archive SHA-256 `cc9150d902ff763d5b6fd2a6ce145732867087fc4eed35a7fdcacf41cc6da370`.
- Names stay: commands `omarchy-*`, tree `/usr/share/omarchy`, plugin ids. Nothing on screen says Omarchy. Its MIT licence and attribution ship.
- At most 292 commands in `desktop/bin` (281 imported plus Tinkero's own eight make 289).
- A call to something left out is removed or replaced in the file that makes it, never satisfied by importing more.
- No SELinux policy, sudoers, polkit or setuid additions. No unit ships an `[Install]` section. Nothing outside the Tinkero session changes GNOME. Omarchy's passwordless "curated" installs are not used.
- Allowlists restart from the new set in Task 2 and then only shrink.
- Shell: `set -euo pipefail` and ShellCheck clean for Tinkero's own scripts; imported scripts keep upstream's style and are not linted. Python standard library only. Tests never touch the network or run a real package manager. No em dashes in Tinkero's prose.
- Nothing from the imported tree runs on the host: containers or the VM only. Python that reads it runs with `-I`.
- One issue per task, landed in order, each a squash PR with `Closes #N` and green CI. `tinkero` stays out of `build-order.txt`; no task triggers `copr-build`.
- **Before Task 1:** #76 is merged, because until then `./dev check` can install software on the host.

## Review Focus

1. A menu row or key that does nothing, because its command was left out: every row and binding resolves to something Tinkero ships or requires (Task 5).
2. A command name built at run time, which a text search misses (`omarchy-agent-usage-$x`, the dictation and plugin commands): the missing command must fail a check, not fail silently on screen (Task 3).
3. A theme change that stops halfway or reports "Theme not applied everywhere" because a removed step is still expected: it finishes with exit 0 and no warning (Task 3).
4. An agent install with no network, or through npm with no Node: it says what failed, exits non-zero and leaves the default agent unchanged (Task 3).
5. An unreviewed, changed or previously rejected wallpaper getting into the package, or a theme left with none: the build refuses the first and renders a wordmark for the second (Task 6).

## File structure

| Path | Holds |
|---|---|
| `desktop/` | the desktop, laid out as upstream lays it out, edited directly |
| `desktop/origin.tsv` | `path`, `upstream path`, `tag`, `sha256 at import`, tab-separated, sorted by path, one header comment |
| `build/import-desktop` | imports listed files from an archive and writes their rows; stage 6's tools reuse it |
| `build/install-desktop` | replaces `build/assemble`: copies `desktop/` and Tinkero's files into a build root |
| `build/fetch-wallpapers` | replaces `build/fetch-upstream` |
| `versions.lock` | replaces `upstream.lock` |
| `ci/upstream-commands.txt` | the 689 command names of v4.6.1, one per line |
| `ci/gate-origin`, `ci/gate-missing-refs` | new checks; the second replaces `ci/gate-dropped-refs` |

## The fourteen patches

| Patch | Outcome | Why |
|---|---|---|
| 0001 version from RPM | carried, as Tinkero's own `omarchy-version` | the About screen calls it |
| 0002 debug inventory | dropped | `omarchy-debug` is not held; the skill's mentions go |
| 0003 reinstall configs | dropped | not held; `tinkero-provision --reset` does it |
| 0004 remove launcher entry | carried | the app library calls it |
| 0005 remove dev environment | dropped | its menu rows are left out |
| 0006 skill points to `host.md` | carried, rewritten for the new text | `SKILL.md`, `hooks.md`, `system.md` and `apps.md` name Arch tools |
| 0007 Fedora debug symbols | carried | in `omarchy-diagnose-crash` |
| 0008 About uses Tinkero's fastfetch file | carried | same reason as before |
| 0009 sshd and firewalld | dropped | the SSH rows are left out |
| 0010 menu guards through rpm | carried | `MenuModel.js` still asks pacman |
| 0011 `omarchy-apply-lock` fingerprint only | carried, and the new resume hook and stop-timeout drop-in are removed too | they write to `/etc` as root |
| 0012 browser family check | dropped | `omarchy-theme-set-browser` is left out |
| 0013 web app fallback | dropped | `omarchy-launch-webapp` is left out |
| 0014 fastfetch name | carried | the About screen |

---

### Task 1: Import the chosen files

**Files:**
- Create: `build/import-desktop`, `desktop/**`, `desktop/origin.tsv`, `ci/upstream-commands.txt`, `ci/gate-origin`, `tests/test-import.sh`
- Modify: `dev`, `.github/workflows/ci.yml` (ShellCheck list), `tests/test-gates.sh`

**Interfaces:**
- Consumes: `docs/superpowers/plans/2026-12-19-tinkero-45-stage-2-import.txt` (854 paths, sorted).
- Produces: `build/import-desktop ARCHIVE TAG LIST [DESKTOP]` and `ci/gate-origin DESKTOP`. Both exit 0 on success, 1 on a finding, 2 on bad usage.

- [ ] **Step 1: Write the failing tests.** `tests/test-import.sh`, on a small fixture archive: files arrive identical with their mode; each row holds the four columns with the right SHA-256; a listed path the archive lacks, an absolute path, a path with `..`, a symlink and an existing target each exit 1 and leave `DESKTOP` untouched; a second import adds its rows and keeps the file sorted. `tests/test-gates.sh`: `gate-origin` passes on a good folder, names a row whose file is gone, names a duplicate row, and accepts a file with no row.
- [ ] **Step 2: Run** `bash tests/test-import.sh; bash tests/test-gates.sh`. Expected: the new assertions fail, the old ones pass.
- [ ] **Step 3: Implement both tools.** Read the archive with Python's `tarfile`, one member at a time, never extracting it whole. `./dev gates` also runs `ci/gate-origin desktop`.
- [ ] **Step 4: Import**, after checking the archive against its SHA-256. Write `ci/upstream-commands.txt` from the archive's `bin/`.
- [ ] **Step 5: Verify.** `tail -n +2 desktop/origin.tsv | wc -l` and `find desktop -type f ! -name origin.tsv | wc -l` both print 854; `wc -l < ci/upstream-commands.txt` prints 689; every file still matches its row's SHA-256. `./dev check && ./dev gates` pass.
- [ ] **Step 6: Commit.** The PR changes nothing inside an imported file, so `git diff` against its squash commit shows every later edit.

### Task 2: Build from `desktop/`, and remove the old machinery

**Files:**
- Create: `build/install-desktop`, `versions.lock`, `ci/gate-missing-refs`, `tests/test-install-desktop.sh`, `systemd/tinkero-keyring.service`
- Modify: `tinkero.spec.in`, `build/render-spec`, `build/lib.sh`, `.copr/Makefile`, `dev`, `.github/workflows/ci.yml`, `bin/tinkero-provision`, `provision/session-units.list`, `install.sh` (comment), `ci/gate-arch-leak`, `ci/gate-branding`, `ci/gate-name-map`, `ci/allow/*`, and the tests that name the lock or the removed files
- Move: `distro/fedora/replacements/omarchy-{pkg-add,pkg-drop,pkg-present,pkg-missing,setup-security-fingerprint,remove-security-fingerprint}` to `desktop/bin/`
- Delete: `patches/`, `build/{assemble,drop.list,fetch-upstream}`, the other twelve replacements, `menu/`, `branding/{strings.tsv,apply-strings}`, `upstream.lock`, `ci/gate-dropped-refs`, `ci/allow/dropped-refs.allow`, and the tests of only these (`test-assemble.sh`, `test-fetch.sh`, `test-theme-set-browser.sh`, `test-launch-webapp.sh`, `test_menu.py`)

**Interfaces:**
- Consumes: `desktop/`, `ci/upstream-commands.txt`.
- Produces: `build/install-desktop DEST`; `ci/gate-missing-refs DEST COMMANDS ALLOW`, with findings as `path:command`. `versions.lock` holds `version=45.0`, `release=1`, `fedora=44` (paired with `install.sh` until stage 3), `hyprland=0.57.2`, `quickshell=0.3.2^7.git2b4501a`, its commit, `quickshell_release=1`. The provisioning release string is `45.0-1`.

- [ ] **Step 1: Write the failing tests.** `test-install-desktop.sh`: commands land in `/usr/bin` with only symlinks in the tree's `bin`; `origin.tsv` does not ship; units have no `[Install]`; `etc/fastfetch` goes to `/usr/share/tinkero/fastfetch` and nothing else from `etc/` ships except mise's `omarchy.toml`; the MIT text ships as `LICENSE.omarchy`; both PAM variants, the dconf profile, fonts, env files, session file and `versions.lock` are in their present places. `test-gates.sh`: `gate-missing-refs` reports a held script calling an upstream command that is not held, in shell, QML, Lua, JSONC and Markdown, including the spaced form `omarchy theme install`; it ignores comments, held commands and names that never were commands. `test-render-spec.sh`: version, release and pins come from `versions.lock`, and a malformed value is refused. `test-specs.sh`: the template requires `omasnap` and not `gnome-keyring`, `tensaku` or `ttfx`. `test-provision.sh`: passes with the new lock, with no mise and no tensaku step.
- [ ] **Step 2: Run** each of those files. Expected: the new assertions fail.
- [ ] **Step 3: Implement.** Keep `build/assemble`'s install steps and drop its patch, drop, replace, menu and string steps; the skill text and font rebuild stay. Every theme gets a rendered wordmark until Task 6. The spec loses the `imv` icon, says in its description that Tinkero is built from parts of Omarchy v4.6.1, and has no upstream tag. `tinkero-keyring.service` is a oneshot with `PartOf=graphical-session.target` that runs `systemctl --user start oo7-daemon.service` and succeeds when that unit does not exist.
- [ ] **Step 4: Restart the allowlists** with `./dev baseline`. Read them: every entry must belong to a file that Tasks 3 to 6 edit. Put the three counts in the PR.
- [ ] **Step 5: Verify.** In a `fedora:45` container, run every step of `ci.yml`, including the RPM rebuild, `ci/check-rpm` and `gates-at`. `git grep -nE 'drop\.list|patches/series|overrides\.jsonc|strings\.tsv|upstream\.lock' -- ':!docs'` prints nothing.
- [ ] **Step 6: Commit.**

### Task 3: Commands and session work on Fedora

**Files:**
- Create: `desktop/bin/omarchy-version`, `desktop/bin/omarchy-install-ai-cli`, `tests/test-agent-install.sh`, `tests/test-desktop-commands.sh`
- Modify: `desktop/bin/*` in the table, `desktop/default/hypr/{autostart,helpers,wide-gamut,workspace-modes}.lua`, `desktop/default/hypr/apps/omarchy-shell.lua`, `desktop/default/uwsm/default`, `desktop/default/uwsm/env.d/10-omarchy`, `desktop/etc/fastfetch/config.jsonc`, `desktop/install/user/**`, `bin/tinkero-provision`, `distro/fedora/pkgmap.tsv`, `ci/allow/*`

**Interfaces:**
- Produces: `omarchy-install-ai-cli [--check|--package] AGENT`. `--package` prints the mise tool name. An unknown agent exits 1 with a usage line. Task 4's panel and Task 5's menu call it.

| File | Edit |
|---|---|
| `omarchy-agent`, `-agent-usage-qwen`, `-agent-account-add`, `-agent-make`, `-default-agent` | remove local models, OpenClaw, Hermes, the games template and the Chromium helper. The roster is the thirteen agents |
| `omarchy-default-{browser,terminal,editor}`, `-setup-input` | no installing: if the program is missing, say so and exit 1 |
| `omarchy-default-dictation` | voxtype only |
| `omarchy-theme-set`, `-theme-set-templates`, `-theme-bg-set`, `-hyprland-corners` | remove splash, browser, icon-set, intro, keyboard, Hermes, T3 and Obsidian steps |
| `omarchy-theme-default`, `-theme-available` | the default theme is `tokyo-night`; remove region and device-tree lookups |
| `omarchy-launch-shell`, `autostart.lua`, `env.d/10-omarchy` | remove owner setup, next boot, boot splash, browser prewarm and drive automount. First run becomes `tinkero-provision --session` |
| `uwsm/default` | remove `omarchy-hibernation-encrypted` and `omarchy-hw-amd-gfx6-8` |
| `omarchy-network-captive-portal`, `helpers.lua` | open the default browser; remove the web-app helpers |
| `omarchy-notification-time`, `-menu-keybindings` | remove language lookups; English and the session's locale |
| `omarchy-system-lid-close`, `-system-sleep-lock` | remove the passwordless-login branch, so closing the lid always locks |
| `omarchy-brightness-display`, `wide-gamut.lua` | remove Apple hardware |
| `omarchy-hyprland-window-minimize`, `hypr/apps/omarchy-shell.lua` | remove dock and Wi-Fi QR references |
| `omarchy-hyprland-workspace-layout-*` | tiling and scrolling only |
| `default/hypr/workspace-modes.lua` | remove the titlebars plugin, a separate compiled program that belongs to the floating layout |
| `omarchy-remove-launcher-entry`, `-launch-about`, `-apply-lock`, `fastfetch/config.jsonc` | patches 0004, 0008, 0011 and 0014; remove upstream's channel, branch and package-count lines |

- [ ] **Step 1: Write the failing tests** with stub commands on `PATH`. `test-agent-install.sh`: each of the thirteen runs `mise use -g` with a name on a checked-in list taken from `mise registry` in the container; npm-backed ones first add `node` when it is absent; `--check` ignores the account dispatcher; when mise fails, the exit is non-zero, one line says what failed, and the default agent is unchanged. `test-desktop-commands.sh`: `omarchy-theme-set nord` in a scratch home exits 0 and prints no "not applied" warning; names built at run time for usage readers, dictation and plugins each have a held command, checked over the values the code can use; no held file outside the fingerprint pair and `omarchy-apply-lock` writes under `/etc`; the only path under `/usr/lib/omarchy-*` that a held file names is the screensaver's, and a command that reads `/usr/share/omarchy-platform` works when that folder does not exist; `desktop/bin` has at most 292 files. Move patch 0004's and 0011's old assertions to the files they now test.
- [ ] **Step 2: Run both.** Expected: fail.
- [ ] **Step 3: Implement** the table. Remove `pkgmap.tsv` rows that nothing passes any more.
- [ ] **Step 4: Verify.** Both files pass, then `./dev check` and `./dev gates`. The missing-refs and Arch allowlists name nothing under `desktop/bin`, `default/hypr`, `default/uwsm`, `etc` or `install`.
- [ ] **Step 5: Commit**, one commit per row or two of the table.

### Task 4: Bar and panels

**Files:**
- Create: `tests/test-shell-cuts.sh`
- Modify: `desktop/shell/shell.qml`, `desktop/shell/plugins/panels/network/**`, `desktop/shell/plugins/panels/clock/BarWidget.qml`, `desktop/shell/plugins/agents/**`, `desktop/shell/plugins/menu/{Menu.qml,MenuModel.js}`, `desktop/shell/plugins/bar/**`, `desktop/shell/plugins/image-picker/ImagePicker.qml`, `desktop/shell/plugins/clipboard/capture.sh`, `desktop/shell/services/{AppLibrary,BackgroundIntro}.qml`, `desktop/config/omarchy/shell.json`, `tests/test-menu-guards.sh`, `ci/allow/*`

**Interfaces:**
- Consumes: `omarchy-install-ai-cli` from Task 3.
- Produces: a shell whose every import resolves and which calls nothing left out.

- [ ] **Step 1: Write the failing tests.** `test-shell-cuts.sh`: every relative QML and JavaScript import, and every file a plugin manifest names, exists in `desktop/`; every plugin in `shell.json` has a folder; `shell.json` has no `dock`, elsewhen, weather, system-update, camera or mv7plus; no `OmarchyLoadPatch`; the network panel contains none of `omarchy-dns`, `omarchy-region` or `speedtest`. Extend `test-menu-guards.sh` to the new `MenuModel.js`: with stub `rpm` and `flatpak`, the guard batch answers as `omarchy-pkg-present` does, and `pacman` is never called.
- [ ] **Step 2: Run both.** Expected: fail.
- [ ] **Step 3: Implement.**
  - Network: remove the DNS switcher whole (state, model, rows, its stop in keyboard movement, about 25 places), the speed test and the region check. Up, Down and Tab must step from the last network row to the next control with nothing in between.
  - Agents: remove local-model entries and the Tailscale icon; copy Elsewhen's list-reordering helpers into the plugin; take the roster from Task 3, with no OpenClaw or Hermes.
  - Menu: patch 0010, and remove the boot, kernel, snapshot, language, DNS, dock, region and channel readers.
  - Rest: remove the theme intro, version lookup, time-zone action, update widget and the two passwordless indicators, with their manifest entries.
- [ ] **Step 4: Check it loads.** In a `fedora:45` container with the COPR's Quickshell, run upstream's `.qmllint.ini` settings over the edited files. Expected: no unresolved import or type that the import commit did not already report.
- [ ] **Step 5: Verify** `./dev check && ./dev gates`. The missing-refs and Arch allowlists name nothing under `desktop/shell` or `desktop/config`.
- [ ] **Step 6: Commit**, one commit per bullet.

### Task 5: Menu, keys and skills

**Files:**
- Create: `tests/test_desktop_menu.py`
- Modify: `desktop/default/omarchy/{omarchy-menu.jsonc,launcher.hides,shortcuts}`, `desktop/default/hypr/bindings/*.lua`, `desktop/config/hypr/*.lua`, `desktop/applications/*.desktop`, `desktop/default/agents/skills/**`, `distro/fedora/skills/host.md`, `bin/tinkero-provision` (the agent invitation), `ci/allow/*`

**Interfaces:**
- Consumes: the commands held after Task 3 and the panels held after Task 4.
- Produces: empty `ci/allow/missing-refs.allow`.

Rows, beyond those whose command is already left out:

| Rows | Outcome |
|---|---|
| `apps` | keeps its provider, loses the dock action |
| `appearance.dock*`, `appearance.branding*`, `appearance.workspace-layout.floating` | removed |
| `trigger.tests*`, `trigger.hardware.touchpad-haptics*`, `trigger.share.receive` (needs LocalSend) | removed |
| `setup.default.dictation*`, `setup.region*`, `setup.network*`, `remove.icons`, `remove.factory-reset`, `update.channel*`, `update.config.dock` | removed |
| `setup.default.{browser,terminal,editor}.*` | shown only when that program is installed |
| `install` | only `install.ai.cli.*` for the thirteen agents, with a row added for Pi. `disabled` uses `omarchy-install-ai-cli --check` |
| `remove` | themes, terminal launchers, and the fingerprint row with 4.0.4's condition on `/etc/pam.d/omarchy-lock-fingerprint` |
| `update.omarchy` | "Packages", runs `tinkero-update` |
| `learn.omarchy`, `learn.hyprland`, `learn.fedora` | Tinkero's README, the Hyprland wiki and Fedora's documentation, through `omarchy-launch-browser` |

- [ ] **Step 1: Write the failing test.** `test_desktop_menu.py`: the file parses; every command in `action`, `when`, `checked`, `disabled` and `provider` is in `desktop/bin`, in Tinkero's own `bin/`, or is a program on a short list in the test that `tinkero.spec.in` requires; every plugin summoned exists; no submenu is empty; the ids removed above are absent; there are thirteen `install.ai.cli` rows; every `exec` in `bindings/*.lua` and every `Exec` in `applications/` passes the same command check; `Super + L` offers two layouts.
- [ ] **Step 2: Run** `python3 -I -m unittest tests/test_desktop_menu.py`. Expected: fail.
- [ ] **Step 3: Edit the menu, bindings and launchers.** Keys for web apps, Docker, weather and Japanese and regional layouts go. The invitation to choose an agent opens `omarchy-shell omarchy.agents open`, since v4.6.1 has no such menu row.
- [ ] **Step 4: Edit the skills.** Patches 0006 and 0007. Remove every command not held from `SKILL.md`, `apps.md`, `capture.md`, `hooks.md`, `hyprland.md`, `shell.md`, `system.md`, `theming.md` and the theme skill. Installing software points to `omarchy pkg add`, then `host.md`. Add to `host.md`: passwords are kept by `oo7`; updates are `tinkero-update`; DNS and time zone are set in GNOME Settings.
- [ ] **Step 5: Verify.** `wc -l < ci/allow/missing-refs.allow` prints 0; the Arch allowlist holds only comments and text that says Arch is not used, each with its reason. `./dev check && ./dev gates` pass. Put the final row and command counts in the PR.
- [ ] **Step 6: Commit.**

### Task 6: Branding and wallpapers

**Files:**
- Create: `build/fetch-wallpapers`, `tests/test-wallpapers.sh`
- Modify: `desktop/default/i18n/en/*.json`, plugin manifests, `desktop/shell/**`, `desktop/default/hypr/**`, `desktop/default/omarchy/omarchy-menu.jsonc`, `desktop/{logo,icon}.*`, `branding/{images.tsv,inventory-images,contact-sheet,render-wallpapers,rewrite-manifests}`, `versions.lock`, `build/install-desktop`, `tinkero.spec.in`, `.copr/Makefile`, `ci/gate-branding`, `ci/allow/branding.allow`

**Interfaces:**
- Produces: `build/fetch-wallpapers [--out FILE]`, which prints the verified archive's path. `versions.lock` gains `wallpapers_commit=9296ce85bd77913e15ec20176d72e6d57d698295` and `wallpapers_sha256=3ff444c75b86e9305912bf62104c8f2350716240e36abc6fa6d6028262d4d473`. `ci/gate-branding DEST IMAGES ALLOW`.

- [ ] **Step 1: Write the failing tests.** `test-wallpapers.sh`, with fixture archives: a wrong checksum is refused and not kept; only `keep` rows whose SHA-256 matches are installed; an image with no row, a changed image and a `review` row each stop the build and are named; a `delete` image never ships; a theme with no `keep` image gets a rendered wordmark; the licence ships as `LICENSE.omarchy-themes-backgrounds`. Gate tests: a capitalised "Omarchy" in `default/i18n/en` is a finding.
- [ ] **Step 2: Run.** Expected: fail.
- [ ] **Step 3: Edit the words once, in the files**, including about 20 strings in `i18n/en`. Attribution stays: plugin author lines and the About screen say "built on Omarchy". Then delete `branding/rewrite-manifests`. Logos come from `branding/`; the icon font step is unchanged.
- [ ] **Step 4: Implement the wallpaper source.** Check first that the pinned archive's URL gives the recorded SHA-256. The spec gets it as `Source0`, as the old tree was. Paths in `images.tsv` become the new archive's. Carry over the 11 identical pictures as `keep`. Mark the 19 wordmarks `regenerate`. Keep `delete` for the four refused before: `lumon/01-united-in-severance`, `lumon/02-opinions-equally`, `rose-pine/3-omarchy-plants`, `tokyo-night/6-oma-cityscape`. Everything else is `review`.
- [ ] **Step 5: Diego looks.** Build one contact sheet with two headed parts: the 47 re-encoded pictures beside the versions approved before, then the 20 new ones, each with its path. Send it and **stop for the answer**. Record each verdict in `images.tsv`. No `review` row may remain.
- [ ] **Step 6: Verify** `./dev check && ./dev gates`, and the RPM rebuild in the container. `branding.allow` holds only attribution and identifiers.
- [ ] **Step 7: Commit.**

### Task 7: The screensaver package

**Files:**
- Create: `distro/fedora/specs/omarchy-screensaver.spec`, `distro/fedora/specs/omarchy-screensaver.spec.sources`
- Modify: `distro/fedora/specs/build-order.txt` (before `herdr`), `distro/fedora/specs/README.md`, `tests/test-specs.sh`, `tests/test-copr.sh` (counts become 24), `tests/test-desktop-commands.sh`, `tinkero.spec.in` (Requires)

**Interfaces:**
- Consumes: `desktop/bin/omarchy-launch-screensaver`, which runs `/usr/lib/omarchy-screensaver/omarchy-screensaver`; `branding/logo.txt`.
- Produces: package `omarchy-screensaver` 1.3.1, holding that program and its licences.

Source: `https://github.com/omacom/omarchy-screensaver`, v1.3.1, commit `b3026b63999908bf424eae62194aa95df5e4d24c`, archive SHA-256 `0f54171b922c4e77e4b3de26c4b652bbd39e2c0d4f81ce2d621457219f85be67`. Its effects library `ttfx` comes from git, pinned by `Cargo.lock` to `14ed2742596f0056b13e25d14a83ea851adc2294`, and `cargo vendor` collects it.

- [ ] **Step 1: Write the failing tests.** `test-specs.sh`: 24 packages and 24 spec files, `omarchy-screensaver` among them; the tinkero template requires it. `test-desktop-commands.sh`: the path the launcher runs is the one the spec installs; `omarchy-toggle-screensaver` sets and clears the toggle the program reads, `~/.local/state/omarchy/toggles/screensaver-off`.
- [ ] **Step 2: Run them.** Expected: fail.
- [ ] **Step 3: Write the spec** on the pattern of `hyprland-preview-share-picker.spec`: vendored and offline, dependency licences recorded, `BuildRequires: pkgconfig(xkbcommon)`, `Requires: fontconfig`. `%prep` replaces `assets/screensaver.txt`, the fallback drawing that says "omarchy", with a copy of `branding/logo.txt` kept beside the spec; a test asserts the two are identical. `%check` runs the project's tests offline, and renders 60 frames with `--headless`.
- [ ] **Step 4: Verify.** In a `fedora:45` container the SRPM is made as COPR makes it, then builds without network; `rpmlint` adds no error; installing it puts the program at the launcher's path. `./dev check` passes.
- [ ] **Step 5: Commit.** Not published: `copr-build` runs in stage 3.

### Task 8: Documents, and a check in the VM

**Files:**
- Create: `docs/research/tinkero-45-stage-2-vm-check.md`
- Modify: `CLAUDE.md`, `README.md`, `docs/guides/workflow.md`, `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (the wallpaper rule, the screensaver package and final counts), `docs/research/tinkero-45-stage-0-findings.md` ("nothing published" is out of date), `distro/fedora/specs/build-order.txt` and `tests/test-specs.sh` (their comments: `tinkero` returns in stage 3), this plan's `## Deviations`

- [ ] **Step 1: Rewrite the documents** wherever they describe the pinned tag, patches, drop list, replacements or string tables. `CLAUDE.md` points to the keep-list design as the binding one, and says how to add a feature (design, section 6). The README says that Fedora 45 cannot be installed until stage 3.
- [ ] **Step 2: Install the CI-built RPM** in the Fedora 45 VM: `dnf install` with a locally built `omarchy-screensaver` and the rest from the COPR, then `tinkero-provision` and a login from GDM. Provisioning is reworked in stage 3; if it blocks the session, note it and place the files by hand as stage 0 did.
- [ ] **Step 3: Check, with SELinux enforcing**, and record the result of each line:
  - the session starts, and the shell's log has no error about a missing file, type or command;
  - bar, network, display, audio, Bluetooth, power and agents panels open and close, and the network panel works by keyboard alone;
  - every menu row is opened once; none does nothing, and each failure says why;
  - every key in the keybindings list does what it says;
  - change theme three times, with no warning;
  - take a screenshot and a recording; `omarchy agent look plugin` draws a widget;
  - the lock takes the right password and refuses a wrong one, also after idling and after suspend;
  - the screensaver starts from the menu and after idling, shows Tinkero's logo, ends on a key press, and gives way to the lock; its toggle turns it off;
  - the dictation bubble floats over a window;
  - install one agent through the menu, and once with the network off;
  - a password saved in GNOME reads back in Tinkero, and the other way round;
  - nothing on screen says Omarchy, apart from the attribution;
  - `ausearch -m AVC -ts boot` shows nothing caused by Tinkero.
- [ ] **Step 4: Fix what fails here**, each fix with a test where a test can reach it. Anything that belongs to provisioning or GNOME protection is listed for the stage 3 plan.
- [ ] **Step 5: Commit**, with the Deviations. Stage 2 is done when CI is green on the real tree and this report is merged. Power on a real battery, two graphics chips and external monitors stay for stage 5.

## Deviations

Rulings made while the stage was built, in order.

- **`origin.tsv`:** deleting a file deletes its row; the import list stays as the record.
- **Gate findings** name paths in the installed payload, not under `desktop/`.
- **`gate-branding`** has its final form, `DEST IMAGES ALLOW`, from Task 2 on.
- **Counts:** the tests check properties of the tree, not the number 854.
- **Four commands the list had missed** were imported, because kept keys call them: `omarchy-launch-files`, `-launch-files-cwd`, `-launch-terminal-tmux` and `omarchy-toggle-fullscreen-desktop`.
- **Compose** went back to `compose:caps` as upstream, and was then changed by Diego: Caps Lock stays Caps Lock and compose sits on Right Ctrl. The Korean kr104 layout loses its Hanja key to it.
- **`libatomic`** is required: the Node that mise installs does not start without it.
- **Minimizing** (`Super + M`) is gone, because only the dock brought a window back.
- **`omarchy-setup-keyboard`** stays, with a held copy of the layout table it used to take from elsewhere.
- **Video backgrounds** are cut from the pickers, from setting one and from the background itself. Issue #95 keeps the idea.
- **The menu** went from 492 rows to 187.
- **Required programs:** the spec requires whatever an offered feature needs, where the design had weak dependencies. btop and LocalSend stay optional.
- **Qt programs** use the desktop portal's platform theme and follow Adwaita: upstream's `qtengine` is not in Fedora.
- **Wallpapers:** 74 kept, 20 drawn anew, 7 deleted, none left to review. `anduril-bluechip/1-fury` is one of the deleted; several others were renamed upstream and keep their verdict under the new name. Diego accepted that the archive names no picture sources; confirm once more just before publishing.
- **Screensaver:** `omarchy-screensaver` 1.3.1 is its own package, required by `tinkero`.
- **Idling:** a program that asks the screen to stay on while the lock is already counting down, with no input, does not stop the lock.
- **Publishing** is allowed in stage 3 only, through an issue that says so (Diego, 2026-12-19).
- **Task 8** fixed what the VM showed; `docs/research/tinkero-45-stage-2-vm-check.md` lists it. GTK 3's dark look needed one more required package, `adw-gtk3-theme`.
