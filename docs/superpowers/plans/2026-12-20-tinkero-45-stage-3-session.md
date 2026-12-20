# Tinkero 45 stage 3: the session

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Anyone with Fedora 45 Workstation can run one script, choose Tinkero at the login screen, and find GNOME exactly as it was; Tinkero 45.0 is published.

**Reviewed** on 2026-12-20 by an independent agent (Fable) against the repository and in Fedora 45 containers. It found one blocker, six important gaps and six minor ones; all are worked in. Its test scripts are not kept.

**Architecture:** What Tinkero needs in its own session moves out of places GNOME also reads: launchers into a data folder only the session sees, default apps into the files that the XDG standards reserve for one desktop, and shared configuration is either dropped or cleaned up when the session ends. Then the installer moves to Fedora 45, everything is checked in a VM that never saw Tinkero, and the packages are published.

**Tech Stack:** bash, systemd user units, uwsm, PAM, dconf, RPM, COPR, libvirt/QEMU.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (sections 3.3, 5, 7 and 8) and `docs/superpowers/specs/2026-09-17-tinkero-design.md` (4.6, 4.8, 4.9, 4.11, 5). What was found: `docs/research/tinkero-45-stage-2-vm-check.md`, "For stage 3".

## Choices made here

1. **What may be shared with GNOME.** The rule is the master spec's: GNOME stays as it was. Applied to the shared home folder:

   | Today | Becomes |
   |---|---|
   | Tinkero's launchers in `~/.local/share/applications`, seen in GNOME's app list | a folder that only the session's `XDG_DATA_DIRS` names; nothing is written to the home folder |
   | A launcher for each installed agent | stays in the home folder, with `OnlyShowIn=Hyprland;` |
   | `~/.config/xdg-terminals.list` | not seeded. The session's data folder names foot as its terminal; a choice made in the menu goes to `~/.config/hyprland-xdg-terminals.list`, which only Hyprland reads |
   | Installing `foot` and `xdg-terminal-exec` makes foot GNOME's terminal, with no setting changed at all | the package ships `/usr/share/xdg-terminal-exec/gnome-xdg-terminals.list`, which takes foot out of GNOME's choice and puts Ptyxis first, so GNOME keeps the terminal it had. A user's own list still wins |
   | Default browser and editor in `~/.config/mimeapps.list` | `~/.config/hyprland-mimeapps.list`, the same way |
   | The glassy look in `~/.config/gtk-4.0/gtk.css` | the block is there only while a Tinkero session runs, and it imports a file in `$XDG_RUNTIME_DIR` that exists only then, so a power cut leaves no look behind |
   | `~/.config/git/config` (aliases, rebase on pull) | not shipped |
   | Two WirePlumber files (Bluetooth profiles, one speaker model) | not shipped: GNOME's sound uses them too |
   | `~/.XCompose` | named by `XCOMPOSEFILE` in the session, if that works everywhere; otherwise it stays and is documented |

   **Stays shared, and the README says so:** settings of terminal programs (btop, tmux, starship, alacritty, kitty, ghostty, lazygit, herdr, foot, opencode) and of fcitx5, only where the user has none (master spec 4.6); the agents' skill links and the mise commands in `~/.local/bin`; `~/Work`; the programs' own theme files; the guarded line in `~/.bashrc`. The README says in plain words that tmux, for one, then behaves this way in a GNOME terminal too. `--remove` takes back what was not changed. **The list is fixed when Task 2 lands.** A leak found later is a fault to mend, never a new line in the list.
2. **Only one new entry at the login screen.** The package requires `hyprland-no-session`, which our COPR already has, so Hyprland's bare session no longer shows beside Tinkero. No package needs a rebuild for it.
3. **The editor key** opens the editor chosen in Tinkero, then Neovim when installed, then the program GNOME would open a text file with (GNOME Text Editor on a stock system). `vi` stays for terminals.
4. **`install.sh` is fetched from the tag `v45.0`**, as the master spec asks (4.6, 5.2). Task 6 sets the tag on the commit it published. Release pages with archives stay in stage 6.
5. **The automated VM smoke test (#64, #65) waits.** It was written for Fedora 44 and its plan needs a rewrite; stage 6 is its place.
6. **Publishing** is Task 6, after the VM check of Task 5 has passed on the same source. Diego allowed it on 2026-12-19, the current wallpapers included.

## Global Constraints

- Installing, using and removing Tinkero leaves the user's GNOME session unchanged (master spec 4.9). Nothing outside the Tinkero session changes GNOME.
- Provisioning never overwrites a file it did not write; a user's change is kept and reported (master spec 4.6).
- No SELinux policy, sudoers, polkit or setuid additions, no system services. No unit has an `[Install]` section. SELinux stays enforcing in the VM.
- Names stay: commands `omarchy-*`, tree `/usr/share/omarchy`, plugin ids. Nothing on screen says Omarchy, apart from the attribution. At most 292 commands in `desktop/bin`.
- Allowlists only shrink. If an imported file is deleted, its `origin.tsv` row goes with it.
- Every program an offered feature needs is in the spec's `Requires`.
- Tinkero's own bash uses `set -euo pipefail` and is ShellCheck clean; imported scripts keep upstream's style. Python standard library only. No em dashes in Tinkero's prose.
- Tests never touch the network or run a real package manager. The desktop's commands and shell never run on the host: tests with stubs, containers or the VM only.
- One issue per task, landed in order, each a squash PR with `Closes #N` and green CI. Only Task 6 triggers `copr-build`, and only for `gpu-screen-recorder`, `omarchy-screensaver` and `tinkero` on `fedora-45-x86_64`. The Fedora 44 builds are left alone.
- Nothing touches Diego's laptop.

## Review Focus

1. A home folder that already has its own `~/.config/hyprland-mimeapps.list`, terminal list, `gtk.css` or dotfiles: every line that was there survives provisioning, use and removal (Tasks 1 and 2, second user in Task 5).
2. A session that ends badly (Hyprland killed, power cut) with the glassy look on: the next GNOME login looks as it always did, in both cases (Tasks 2 and 5).
3. An install that stops halfway, for example without network after the repository was enabled: it says what failed, and a second run finishes it (Task 4).
4. An update to a newer Tinkero while logged in: the running session can still lock and unlock, and the next login provisions the new version (Task 5).
5. A dictation running when the screen locks by idling, by key or before sleep: it stops in all three cases, and the lock never waits for it (Task 3).

## File structure

| Path | Holds |
|---|---|
| `/usr/share/tinkero/session/applications` (in the package) | a real folder with copies of the desktop's launchers and its own `mimeinfo.cache`, found through the session's `XDG_DATA_DIRS`. A link will not do: `desktop-entries.sh` scans with `find -type f` |
| `/usr/share/tinkero/session/xdg-terminal-exec/hyprland-xdg-terminals.list` | the session's terminal, foot |
| `/usr/share/xdg-terminal-exec/gnome-xdg-terminals.list` | `-foot.desktop`, `-footclient.desktop`, `-foot-server.desktop`, then `org.gnome.Ptyxis.desktop` |
| `session/uwsm-env.d/20-tinkero` | the session's own variables: `DCONF_PROFILE`, `XDG_DATA_DIRS`, perhaps `XCOMPOSEFILE` |
| `desktop/bin/omarchy-cmd-set-default-app` | new, Tinkero's own: writes one default into `hyprland-mimeapps.list` |
| `bin/tinkero-session-end` | also takes the glassy look out of `gtk.css` |
| `docs/research/tinkero-45-stage-3-vm-check.md` | the results |

---

### Task 0: What the final review of stage 2 found

Added on 2026-12-20, after the plan's own review. It comes first, because two of the findings must not be published.

**Files:**
- Modify: `desktop/bin/omarchy-remove-launcher-entry`, `distro/fedora/specs/gpu-screen-recorder.spec`, `tinkero.spec.in`, `desktop/default/agents/skills/omarchy-make-theme/SKILL.md`, `bin/tinkero-update` (a comment), `desktop/bin/omarchy-system`, the brightness command, `README.md`
- Test: `tests/test-desktop-commands.sh`, `tests/test-specs.sh`, `tests/test-render-spec.sh`, `tests/test-shell-cuts.sh`

**Interfaces:**
- Produces: `Requires: gpu-screen-recorder >= <version>-<the release without the capability>`; Task 6 publishes that build.

- [ ] **Step 1: Uninstall in the launcher cannot take the desktop away.** For a program that belongs to a package it runs `pkexec dnf remove -y` today, and `dnf remove gnome-control-center` plans 136 removals, `gdm` and `gnome-shell` among them; removing Files removes Tinkero. Test first, with a stub dnf: the plan of the removal is worked out before anything runs (`dnf remove --assumeno`, no root); if it holds `tinkero`, `hyprland-no-session`, `quickshell`, `gdm`, `gnome-shell`, `gnome-session` or any package dnf protects, the terminal says which, and nothing is removed; if the plan cannot be read, the same; otherwise dnf runs without `-y`, shows its list and asks.
- [ ] **Step 2: The screen recorder without its capability.** The spec's `%post` gives `/usr/bin/gsr-kms-server` `cap_sys_admin`, for any user of the machine. The rule against setuid additions means this too. Drop it, raise the package's release, and make `tinkero` require that release. Test first: no spec in `distro/fedora/specs` or `tinkero.spec.in` names `setcap`, `%caps` or a setuid mode. Find out how recording then works (through the portal, or with a password prompt by polkit), choose the way that asks least without new privilege, and say it in the Deviations.
- [ ] **Step 3: Leftovers.** `pamixer`, `udiskie`, `yaru-icon-theme` and `fontawesome-fonts-all` leave the `Requires` if nothing uses them (icons and fonts are named in QML, CSS and themes too: look there). The theme skill no longer promises keyboard colours. The comment in `tinkero-update` and the stop of `omarchy-browser-prewarm.service` go. Changing the brightness of an external monitor without `ddcutil` says so, once. The README says that the agent Pi sends web searches to Exa.
- [ ] **Step 4: A test that states an accepted limit** of the idle service: windows switched by key two or three times, less than 1.5 seconds apart, and then nothing, do not count as coming back.
- [ ] **Step 5: Run** `./dev check` and `./dev gates`, and build both packages in a `fedora:45` container; `getcap -r /usr` after installing them shows nothing of ours. **Commit.**

### Task 1: Launchers and default apps belong to the session

**Files:**
- Modify: `build/install-desktop`, `tinkero.spec.in` (`BuildRequires: desktop-file-utils`, `%files`), `.github/workflows/ci.yml` and `dev` (the same tool), `session/uwsm-env.d/20-tinkero`, `bin/tinkero-provision` (`collect_sources`), `config/` (the terminal list goes), `desktop/applications/`, `desktop/default/applications/*.desktop`
- Modify: `desktop/bin/omarchy-{default-browser,default-editor,default-terminal,launch-editor,launch-terminal,cmd-editor-mimetypes,cmd-default-browser,remove-launcher-entry}`
- Create: `desktop/bin/omarchy-cmd-set-default-app`
- Modify: `desktop/default/agents/skills/omarchy/{SKILL.md,apps.md}` where they name the old files
- Test: `tests/test-desktop-commands.sh`, `tests/test-install-desktop.sh`, `tests/test-provision.sh`

**Interfaces:**
- Produces: the session sees `XDG_DATA_DIRS=/usr/share/tinkero/session:<what it was, or /usr/local/share:/usr/share>`.
- Produces: `omarchy-cmd-set-default-app DESKTOP_ID TYPE...` sets each type under `[Default Applications]` in `${XDG_CONFIG_HOME:-~/.config}/hyprland-mimeapps.list`, keeps every other line and a symlinked file, and exits non-zero without a change when the file cannot be written.

- [ ] **Step 1: Write the failing tests**
  - `test-install-desktop.sh`: `find usr/share/tinkero/session/applications -type f -name '*.desktop'` in the payload lists every launcher, beside a `mimeinfo.cache`; both terminal lists are there with the content named above; every `default/applications/omarchy-agent-*.desktop` has `OnlyShowIn=Hyprland;`.
  - the environment file, sourced with `XDG_DATA_DIRS` unset and with `/a:/b`, gives `/usr/share/tinkero/session:/usr/local/share:/usr/share` and `/usr/share/tinkero/session:/a:/b`; sourced twice, the folder is there once.
  - `test-provision.sh`: the plan names no path under `.local/share/applications`, and no terminal list.
  - `test-desktop-commands.sh`: `omarchy-default-browser firefox` writes `x-scheme-handler/http`, `x-scheme-handler/https` and `text/html` to `hyprland-mimeapps.list`, leaves a present `mimeapps.list` byte for byte, and `omarchy-default-browser` then prints `firefox`; the same for `omarchy-default-editor helix` with its text types; an unrelated line and a symlink survive.
  - `omarchy-default-terminal kitty` writes `hyprland-xdg-terminals.list` only; with a user's `xdg-terminals.list` and no Hyprland one, the user's choice is what Tinkero opens.
  - `omarchy-launch-editor FILE` with no editor chosen and no Neovim starts what `text/plain` resolves to with `XDG_CURRENT_DESKTOP=GNOME` and without the session folder in `XDG_DATA_DIRS`. If that is `omarchy-launch-editor.desktop` itself, or nothing, it is `vi` in a terminal: a stub that answers with the handler itself must not start it again. The same after a chosen editor was uninstalled. With `--terminal`, or without `WAYLAND_DISPLAY`, it is `vi`.
  - `omarchy-remove-launcher-entry` on one of Tinkero's own launchers refuses, says that it belongs to the desktop, writes nothing and never calls dnf.
- [ ] **Step 2: Run them, see them fail:** `bash tests/test-desktop-commands.sh` and the other two. Expected: the new lines are `not ok`.
- [ ] **Step 3: Implement.** Only `applications/` and `xdg-terminal-exec/` are in the session folder, so nothing else of the tree joins `XDG_DATA_DIRS`. Our own `foot.desktop` ships, because Fedora's has no `X-TerminalArg*` keys; it shadows Fedora's only inside the session. `omarchy-agent-launcher` no longer writes a `mimeinfo.cache` into the home folder if there was none. Flatpak's folders must still be in the session's `XDG_DATA_DIRS`.
- [ ] **Step 4: Run** the three tests, `./dev check` and `./dev gates`. Expected: exit 0.
- [ ] **Step 5: In the stage 2 VM**, with this branch's RPM: the shell's launcher lists Tinkero's launchers and a Flatpak program, hidden ones stay hidden, and `xdg-open` opens a text file and a link in the programs chosen in the menu.
- [ ] **Step 6: Commit.**

### Task 2: Nothing else leaks into GNOME

**Files:**
- Delete: `desktop/config/git/config`, `desktop/config/wireplumber/` (both files), with their `origin.tsv` rows
- Modify: `bin/tinkero-provision`, `bin/tinkero-session-end`, `desktop/bin/omarchy-theme-set-glass`, `desktop/install/user/xcompose.sh`, `desktop/default/hypr/envs.lua` (line 27 sets `XCOMPOSEFILE` already), `desktop/default/omarchy/omarchy-menu.jsonc` (line 185), `desktop/bin/omarchy-restart-xcompose`, `README.md`
- Test: `tests/test-provision.sh`, `tests/test-session-end.sh`, `tests/test-desktop-commands.sh`

**Interfaces:**
- Consumes: the environment file of Task 1.
- Produces: `omarchy-theme-set-glass --clear-gtk` removes Tinkero's block from `gtk.css`, and the file too if nothing else is in it. `tinkero-session-end` and `tinkero-provision --remove` call it; `tinkero-provision --session` puts the block back when the glassy look is on. The block imports `$XDG_RUNTIME_DIR/tinkero/glass.css`, written at session start and deleted at its end. First check in a container or the VM that a GTK 4 program starts normally when an imported file is missing; if it does not, report it before going on.

- [ ] **Step 1: Look for leaks.** List everything the session, provisioning and the menu change outside `~/.config/{hypr,omarchy,hyprland*}`, `~/.local/state/{omarchy,tinkero}` and `~/.cache`: `install/user/**` (the hardware steps and the speaker tuning included), `autostart.lua` (`omarchy-powerprofiles-init` sets a system-wide profile), the units, and every `omarchy-theme-set-*`. Each finding gets one of three answers, written in the plan's Deviations: moved into the session, undone at its end, or shared on purpose and named in the README. A finding that changes how GNOME looks, sounds or behaves may not get the third answer.
- [ ] **Step 2: Write the failing tests**
  - the plan offers no `.config/git/config` and no `.config/wireplumber/` path.
  - glassy on, then `--clear-gtk`: a `gtk.css` with the user's own lines keeps exactly those; one that held only our block is gone; a symlink stays a symlink.
  - `tinkero-session-end` calls `--clear-gtk` when no session is active and does not when one is.
  - `--session` with the glassy look on puts the block back once, also on a second run.
  - `--remove` on a home with glassy on, a chosen browser and terminal, an installed agent's launcher: the block, our lines and our unchanged files are gone, the user's lines stay. A `~` seeded and removed at once is byte for byte as before, empty folders aside.
- [ ] **Step 3: Run, see them fail. Implement.**
- [ ] **Step 4: Compose.** In the VM, point `XCOMPOSEFILE` in `envs.lua` at a file under `~/.config/omarchy/`, and type `é` and one emoji sequence in foot, a GTK 4 program and a Qt program. If all three work, `~/.XCompose` is no longer written. If one fails, it stays, only where the user has none, and the README names it.
- [ ] **Step 5: README.** A section "What Tinkero shares with GNOME" with the list from "Choices made here", as Step 1 corrected it. It is final with this task.
- [ ] **Step 6: Run** `./dev check` and `./dev gates`. Expected: exit 0. **Commit.**

### Task 3: Login, lock and dictation

**Files:**
- Modify: `tinkero.spec.in`, `session/tinkero.desktop`, `install.sh` (its list of packages from elsewhere), `desktop/shell/plugins/lock/Service.qml` (`beginLock`, the one place all three ways of locking pass), `desktop/bin/omarchy-dictation-voxtype`, `distro/fedora/bin/tinkero-pam-sync` if the retest says so
- Test: `tests/test-render-spec.sh`, `tests/test-lock.sh`, `tests/test-pam-sync.sh`, `tests/test_pam_real.py`, `tests/test-install.sh`

**Interfaces:**
- Produces: `Requires: (hyprland-no-session >= 0.57.2 with hyprland-no-session < 0.58)` rendered from `versions.lock`; the session starts Hyprland through `/usr/bin/start-hyprland` without `hyprland.desktop`.
- Produces: after `dnf remove tinkero`, no `/etc/tmpfiles.d/tinkero-lockout-*.conf` is left.

- [ ] **Step 1: One entry at the login screen.** Test first: the rendered spec requires `hyprland-no-session` and not `hyprland`; `tinkero.desktop` names no `hyprland.desktop`. uwsm then starts a command, not an entry (`uwsm start -g -1 -e -D Hyprland -N Tinkero -- /usr/bin/start-hyprland`), which changes its unit's name: find every place that names `wayland-wm@` and correct it. `install.sh`'s preflight also looks at `hyprland-no-session`.
- [ ] **Step 2: Dictation stops when the screen locks.** `voxtype record stop` will not do: it writes out and types what was said. Find in voxtype 1.3.2 what drops a recording (`voxtype record cancel`, or failing that ending its service) and add it as `omarchy-dictation cancel`. `beginLock` starts it detached, with a time limit. Test first, in `tests/test-shell-cuts.sh` beside the idle fixture: each lock cancels once, and a missing, failing or hanging `voxtype` neither delays nor prevents the lock. The end of a transcription already under way counts too: nothing is typed after the lock.
- [ ] **Step 3: The lockout file goes with the package.** Test first: `%postun` on the last removal deletes `/etc/tmpfiles.d/tinkero-lockout-*.conf`, and not on an update.
- [ ] **Step 4: The lock's PAM files against the new lock.** `tests/test_pam_real.py` passes in a `fedora:45` container for both variants. In the VM, with the RPM of this branch:
  - `wrapped` (stock Fedora): ten wrong passwords refuse the right one for two minutes, and a right one before that clears the count;
  - `plain` (after `authselect enable-feature with-faillock` and `tinkero-pam-sync`): clear the count first; one wrong password counts once. Then the feature is taken off and `tinkero-pam-sync` run again, and `--check` says `wrapped`;
  - a second user gets the lockout after `sudo tinkero-pam-sync --tally USER`, which the README names for every further user;
  - `ausearch -m AVC -ts boot` shows nothing.
- [ ] **Step 5: Issue #53.** Read everything that runs on a first session (`provision/`, `autostart.lua`, the idle service's start, the recover and sleep-lock units) for a path that can lock the screen before the user did anything, and log in for the first time five times in the VM with a fresh user each time. A cause found is fixed with a test. If none is found and no login locks, write that on the issue and close it.
- [ ] **Step 6: Run** `./dev check` and `./dev gates`. Expected: exit 0. **Commit.**

### Task 4: The installer for Fedora 45

**Files:**
- Modify: `install.sh`, `versions.lock` (`fedora=45` and its comment), `distro/fedora/specs/build-order.txt` (`tinkero` at the end), `README.md`, `distro/fedora/skills/host.md`
- Test: `tests/test-install.sh`, `tests/test-specs.sh`, `tests/test-copr.sh`

**Interfaces:**
- Consumes: the package list of Task 3.
- Produces: `bash install.sh [--yes]` for Fedora 45; `build/tinkero-copr order` ends with `omarchy-screensaver` somewhere before `tinkero`, which is last.

- [ ] **Step 1: Write the failing tests**
  - Fedora 45 passes the preflight; 44 and 46 stop with "for Fedora 45" and change nothing.
  - the COPR has no packages for this Fedora, or there is no network: the script stops in the preflight, before anything is changed, and says which of the two it was.
  - `dnf install` fails after the repository was enabled: the message says that the repository is enabled, that running the script again continues, and how to undo it (`sudo dnf copr remove dromero/tinkero`); a second run goes through.
  - a machine where the package is installed but provisioning stopped: a second run finishes it.
  - the plan's text names the repository, the package, the two `tinkero-pam-sync` runs and the provisioning, and links to the README's list of what is shared with GNOME.
  - `TINKERO_REF` is `v45.0`, and a test compares it with `version` in `versions.lock`.
- [ ] **Step 2: Run, see them fail. Implement.**
- [ ] **Step 3: README.** Install, first steps, update and remove, for a person who has not seen Tinkero. The status says that the package is not published until Task 6 changes it. `host.md` names the session's own default-app files.
- [ ] **Step 4: Run** `./dev check` and `./dev gates`. Expected: exit 0. **Commit.**

### Task 5: The check in a clean VM

**Files:**
- Create: `docs/research/tinkero-45-stage-3-vm-check.md`
- Modify: whatever fails, with a test

- [ ] **Step 1: A VM that never saw Tinkero.** A new Fedora 45 Workstation from the stage 0 kickstart, `tinkero-45-fresh`, updated, with a checkpoint kept shut off. Its user has settings of their own: dark style, seconds in the clock, a saved password, a chosen default browser and terminal. A second user, `tink2`, has dotfiles of their own in every place Tinkero writes to.
- [ ] **Step 2: A local copy of the repository to come.** The branch's RPMs (`tinkero` and `omarchy-screensaver`) in a dnf repository inside the VM, the rest from the COPR; `install.sh` run as a user would, its questions answered by hand.
- [ ] **Step 3: The GNOME comparison.** Baseline in GNOME, a control run (GNOME, log out, GNOME, the same few programs opened) to learn what GNOME changes by itself, and one GNOME login with the package installed and Tinkero never started. Then Tinkero sessions with two themes, a text size, the glassy look, a default browser, editor and terminal, and one installed agent, ended in six ways: log out in the menu, `loginctl terminate-session`, killing Hyprland, Restart and Shut down in the menu, and the VM's power cut off. After each, GNOME is the first login, with the comparison. With lingering on for the first user. Compared: the user's dconf database; default browser, mail, text editor and terminal as GNOME resolves them (`gio mime`, `xdg-terminal-exec --print-id`, with GNOME's environment); GNOME's app list; every file in the home folder that is new or changed; the user manager's environment; running units and processes; the WirePlumber profile and power profile. **Pass:** the only differences are those of the control run and those on the README's list as Task 2 fixed it.
- [ ] **Step 4: The rest**, with the result of each line:
  - the login screen offers GNOME and Tinkero only, and Tinkero starts;
  - the lock rounds of Task 3 once more, with the final package;
  - a password saved in either session reads back in the other;
  - dictation with the real voxtype, running while the screen locks by key, by idling and before sleep: it ends and nothing reaches the password field;
  - the second user: nothing of theirs is changed, conflicts are reported, the desktop works;
  - an update from 45.0-1 to a local 45.0-2 while logged in: lock and unlock before logging out; after the next login the new release is provisioned and a changed default is reported, not overwritten;
  - `install.sh` again on a finished machine changes nothing; without network it stops as Task 4 says;
  - the main keys, panels and menu of stage 2, sampled: terminal, menu, browser, editor, theme, network and display panels, screenshot;
  - removal: `tinkero-provision --remove`, `dnf remove tinkero`, `dnf copr remove`. GNOME compares clean, `/etc` has nothing of ours, the login screen offers GNOME only;
  - `ausearch -m AVC -ts boot` shows nothing in any boot.
- [ ] **Step 5: Fix what fails**, with a test where a test can reach it, and check it again in the VM.
- [ ] **Step 6: Write the results, commit.** Done when every line passes or is on the laptop's list.

### Task 6: Publish

This task triggers `copr-build` for `gpu-screen-recorder` (without its capability, Task 0), `omarchy-screensaver` and `tinkero`, Fedora 45 only. It starts only when Task 5 is merged and passed.

**Files:**
- Modify: `docs/guides/workflow.md` (stage 3 done), the design's status line, the results document

- [ ] **Step 1: Before.** `master` is the source Task 5 passed on, `git diff --quiet <tested commit> master -- . ':!docs'` says so, CI is green, the COPR's package list is written down.
- [ ] **Step 2: Publish.** `gh workflow run copr-build --ref master -f packages="gpu-screen-recorder omarchy-screensaver tinkero" -f command=all`. Expected: all three builds succeed for `fedora-45-x86_64`; the Fedora 44 packages are what they were. The last two are not in the Fedora 45 repository yet, so a failed build publishes nothing of them. Then tag the built commit: `git tag v45.0 <commit>` and push that tag at once. The README needs no change: its status is worded to be true before, at the tag and after, and its command shows that `tinkero` is there.
- [ ] **Step 3: Install as a stranger would.** From the clean checkpoint: the README's command, word for word, then a login, the lock, a theme, one agent installed, a GNOME login with the comparison, and removal. If it fails, fix it through the same loop, raise `release` in `versions.lock` and publish again. The tag moves only if nobody but this check has used it; otherwise the fix is 45.1.
- [ ] **Step 4: Documents**, through a PR with `Closes #N`, with the build numbers and the results.

## Deviations

Task 0:

- Recording goes through the desktop portal. Without the capability the recorder's other way asks for an administrator's password each time; the portal asks only what to record. That way stays for who sets `OMARCHY_SCREENRECORD_USE_PORTAL=false`. The recorder's authors report that portal capture fails on AMD under Hyprland. There is no such machine here, so it is documented and not tested: when the portal fails, the notification offers the direct way, and the password prompt does not count as time to start in. `--fullscreen` has no effect with the portal, and the webcam sits in the corner of the screen, not of a region.
- Closing the portal's picker says nothing, as closing the region picker did: the recorder's exit status 60 is read for it.
- The check of an uninstall is the same command with `--package`, run in the terminal, so `desktop/bin` gains no file. dnf refuses for the packages it protects before it prints a plan, so there the terminal shows dnf's own words.
- A plan whose rows do not add up to dnf's total, or do not hold the program itself, counts as one that cannot be read.
- `tinkero-update` keeps a comment: only the claim that the menu installs Flatpaks is gone, for it installs none.
- A region or window that leaves the webcam out is said in a notification before the picker opens, not in the menu row: the menu never shows the description of such a row.
- dnf speaks English in the uninstall terminal, because its answer to no is told from a failure by its words.

Task 1:

- The list that keeps foot out of GNOME's choice is in `distro/fedora/xdg-terminal-exec/`; the session's own is the one upstream already had in `desktop/default/xdg-terminal-exec/`. `config/` holds nothing now, so `build/install-desktop` does without it.
- GNOME's list also names Ptyxis. Without it, kitty installed for Tinkero became GNOME's terminal; where Ptyxis is not installed, another one is still found.
- `xdg-mime`, `xdg-settings` and `xdg-open` do read `hyprland-mimeapps.list`. The review's check had test launchers with `Exec=true`, a shell builtin, which `xdg-mime` takes for a program that is not installed. They write to GNOME's `mimeapps.list`, though, so no command of ours sets anything with them, and the skill names `omarchy cmd set default app` instead.
- Tinkero's commands read the Hyprland lists by name, not through `XDG_CURRENT_DESKTOP`, so they answer the same over SSH.
- `omarchy-default-terminal` puts the choice first in `hyprland-xdg-terminals.list` and keeps the other lines, for a user who had such a list.
- GNOME's program is used as the fallback only for a window. `omarchy-launch-editor --inline` (`$EDITOR`) goes on to `vi`: GNOME Text Editor answers at once when it is open already, and `git commit` would see an empty message.
- The refusal to uninstall one of Tinkero's launchers is a notification too, because the launcher shows nothing of what the command prints.
- `omarchy-cmd-editor-mimetypes` lost `--unless-chosen`, which only an upstream migration used.

Task 2, what the search found, each with its answer:

- Moved into the session: the glassy block (imports a file of the runtime directory, and is taken out at the end), the font chosen in the menu and the fonts of an input method (they were written to `~/.config/fontconfig`; now in `~/.config/omarchy/fontconfig`, reached through the runtime directory), the compose sequences, and mise's two settings (a file in `/etc` changed mise for the whole computer; now two variables).
- Not shipped any more: git's settings, the two WirePlumber files, and four hardware steps. Three of those set a sound card or a WirePlumber rule, which GNOME's sound follows; the fourth, for one Dell, edited the user's own terminal settings.
- Undone at the end: the power profile. Tinkero set `performance` on mains power at every login, and GNOME kept it. Now only a choice made in Tinkero is applied.
- Left alone where the user has their own: the theme of Pi, Fcitx and btop, and a skill of the user's with the name of one of ours.
- Shared on purpose: what the README lists.

Task 2, other choices:

- `$XDG_RUNTIME_DIR/tinkero` is a link to `/usr/share/tinkero/session`, made by the session's environment file, so nothing is copied and it is there before the shell starts. `tinkero-session-end` takes the link away, lingering or not.
- `~/.config/fontconfig/conf.d/60-tinkero.conf` is one more file in the home folder, because fontconfig cannot look at a variable. It includes a file that exists only during a session.
- The power profile goes back by a unit of the session, `tinkero-power-profile.service`, not by `tinkero-session-end`: polkit lets only the active session set it. The unit also delays a shutdown for it, because a restart stopped the profile service first. After a power cut the profile stays until the next Tinkero session ends or somebody sets another.
- Compose: `é` and an emoji came out right in foot, a GTK 4 and a Qt program, so `~/.XCompose` is not written. A user's own one is still used.
- `omarchy-cmd-own-list` is new: it remembers the two Hyprland lists as they were before Tinkero's choices. `--remove` looks at each entry: one that is still Tinkero's becomes the earlier one or goes, and what the user changed or added stays.
- `--remove` also deletes the theme Tinkero rendered, which it used to name as kept, unless a kept settings file includes it.
- The glassy block leaves `gtk.css` in one move. A restart in the VM cut the old two-step edit short and left a line end too many in the user's file.
- herdr's hooks, which installing an agent writes into that agent's own settings, stay shared: the README names them. Each one put in is noted, unless it was there before, and `--remove` takes those out with `herdr integration uninstall`. What that leaves (empty settings files it made, and Codex's switch for hooks) is in the README. Qwen Code is no longer asked for: herdr has no integration for it.
- The power profile commands and the rows they give the menu ask the service over D-Bus. Stock Fedora's `tuned-ppd` has no `powerprofilesctl`, so they did nothing there. When no service answers, the menu, the power panel and the commands say so.
- Of `gtk.css` only Tinkero's own marker and import lines go, wherever they stand, never a range of lines. An empty file of the user's stays.
- A reminder still shows after a logout, in GNOME: stopping the timers would lose it without a word. Its title is looked up when it is set, because GNOME's side cannot. As before, a restart loses reminders, and so does a logout with no login soon after it, when the user's services end.
- The D-Bus file for Fcitx, which a hand-run `omarchy-input-method configure` put into the home folder, is cut.
- A `fonts.conf` with exactly the text of an older build's font menu moves to Tinkero's folder.
- The first login after an update from a build with `~/.XCompose` is left without compose sequences until the next one: no 45 build has been published, so nobody has such a home.
- A `--remove` that could not finish keeps its notes, says so and can be run again.

Task 3:

- An update does not take the bare Hyprland entry away. dnf keeps the package `hyprland` as one nothing needs any more, until `sudo dnf autoremove` or `sudo dnf remove hyprland`. A new install never gets it. No 45 build has been published, so nothing in the package forces it out.
- `voxtype record cancel` drops a recording and a transcription, but voxtype does not listen while it types, or while a command of the user's cleans the text up. When it has not answered after 0.3 s, `omarchy-dictation cancel` kills it and the program it types with; its service starts it again after a few seconds. One started by hand stays off.
- Each lock cancels twice, not once: when it is asked for, and again when it covers the screen at least half a second later. A dictation started in between is later than the first cancel, and voxtype keeps it.
- `cancel` tells voxtype also when no backend was chosen, for somebody who starts it with a key of their own.
- The second user's `tinkero-pam-sync --tally` was not in the README yet, so it is now.
- `tinkero-pam-sync` and its PAM files are unchanged: every check of them passed.

Task 4:

- The preflight tells four things apart, not two: no packages for this Fedora, packages but no `tinkero` (the COPR today), an error of the COPR's server, and no network. curl asks first, because dnf takes a repository that does not answer for an empty one.
- `TINKERO_REPO_URL` names another place for that question. Task 5 needs it: its `tinkero` is in a repository inside the VM, and the COPR has none yet. What is enabled and installed from does not change with it.
- `TINKERO_REF` is no longer read from the environment: it is the tag the script was fetched from, as `TINKERO_FEDORA` is the release.
- A failed `tinkero-pam-sync` or `tinkero-provision` also says that the package is installed and that a second run continues.
- The README asks for `tinkero-provision --remove` from GNOME, because the next Tinkero login would set everything up again. (That was not so until Task 5: such a login got Hyprland's stock settings, and nothing of Tinkero.)
- The README's status does not say "published" or "not published": the tagged commit is older than any change Task 6 could make, so it says how to see it, and Task 6 no longer edits the README.
- dnf counts a no to its own question about the repository as a success, so the script looks whether the repository is enabled afterwards.
- `tinkero-provision --remove` says what the two folders it leaves hold, and names the backups that a reset made. It no longer names `~/.config/omarchy/themes` by itself.
- The README has what master spec section 5 asks about the agents panel and voxtype, which no task had.
- The README keeps a line for 4.0.4 on Fedora 44: its package does not delete the lockout file.

Task 5, with the findings of the final review:

- A user who was never set up is set up before the compositor starts, by `tinkero-provision --login` from the session's environment file, for at most 60 seconds. Until now a login without provisioning got bare Hyprland: it wrote a stock `hyprland.lua`, which Tinkero then took for the user's own. An update still waits for the session, as before.
- A `hyprland.lua` that is exactly what Hyprland generates is replaced, and a copy is kept. "Exactly" is byte for byte: the fixed heading in Hyprland's source, then the example file of the installed Hyprland; one that an older Hyprland wrote, or that was edited, stays a conflict. The report says what a file that does not load Tinkero means for the session.
- gpu-screen-recorder is built without its NVIDIA kernel option. The release stays 2, because release 2 was never published.
- The installer's plan is written for 80 columns: in GNOME's terminal its lines broke in the middle of words.
- The variable `_` no longer goes into the user manager at the start of the session: it was the one variable that GNOME still had after a logout.
- The unit that puts the power profile back also takes the glassy look out of `gtk.css` at a restart or shutdown, and waits for that also where there are no power profiles. `tinkero-session-end` was stopped half way there.
- After `loginctl terminate-session` the power profile stays, because polkit answers only an active session. The README says so; a rule of our own is not allowed.
- A file called `Work` in the home folder is left alone. It made provisioning fail, so every login started it again.
- The theme files called `omarchy` (Claude Code, Fcitx) and `omarchy-system` (Pi) are Tinkero's, so one the user had under that name is replaced. The README says so; a copy would come back with every change of theme.
- `--remove` takes btop's link out also when a kept settings file names the theme, and the folder of the licences belongs to the package, so it goes with it.
- `--remove` points to the README for the screenshots Omasnap keeps, and does not print their folder: its name is upstream's, and the gate for what a person reads refuses it.
- The final package was built, the gate above failed on it, and all that the plan asks of the final package was then done again with the next one.
- What a run of `tinkero-provision` is about to write is in a note of its own, `pending.*.tsv`, before the first file is, and a later run knows those files by their hash. Notes stay until a run has saved its record, so several kills in a row lose nothing. That is one small file more than a record saved with each file, but a kill between the file and its record leaves nothing unknown either way round.
- `tinkero-session-end` also leaves when a `wayland-wm-env@` unit of uwsm is activating or active. The one of the session that ended cannot count: uwsm's shutdown target conflicts with it and waits for it, and the sweep comes after that target.
- At a restart the glassy look leaves `gtk.css` before the power profile is asked for, because logind waits five seconds at most.
