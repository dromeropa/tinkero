# Tinkero 45 stage 5: the laptop

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tinkero runs as Diego's daily desktop on the Dell XPS 15 9520 for two weeks, with GNOME still there to fall back to, and the laptop's acceptance in the design passes; what goes wrong is fixed or filed.

**Architecture:** One small piece of code comes first: a GNOME recorder for a real home, in `tests/laptop/`, built from the one stages 3 and 4 used in the VM, so that the comparison can be made on the real machine. Everything else is a checklist that Diego works through on the laptop with an agent session beside him (`docs/guides/laptop-checklist.md`), a results document, and the usual issue loop for each fault.

**Tech Stack:** bash, GNOME's own tools (dconf, gsettings, gio, xdg-mime, secret-tool), Fedora 45, the published Tinkero from the COPR.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (3.4 "The target laptop", section 8: stage 5 and "Acceptance, on the laptop") and `docs/superpowers/specs/2026-09-17-tinkero-design.md` (section 5; section 8, "GNOME invariant").

## Choices made here

1. **Down time is the install and a small restore, nothing else.** Install day restores only what the agent session needs (about 3 GB) and the repo, starts the session, and restores the rest of the home after that (Task 2).
2. **The laptop is Diego's.** An agent session on it runs only the read-only commands the checklist names, after Diego says go for that section. Anything that changes the machine (a package, a setting, a file outside the repo) is asked for each time. Diego runs the records; the agent runs the compares. Sign-ins are Diego's alone; their files may be looked for, never opened.
3. **The baseline is taken on a settled machine:** after the whole restore, `sudo dnf upgrade` and a restart, the NVIDIA driver, voxtype and Blender; before Tinkero. Nothing is installed by hand between `before-1` and `after-1`, apart from Tinkero.
4. **No new desktop code is planned.** Faults found become issues; fixes go through the same loop as stage 4, and a new version is published only when an issue says so. The laptop takes the version the README's command names on install day.
5. **Qt is watched by hand** (design, section 8): when an update lists `qt6-qtbase` or `qt6-qtdeclarative`, Diego stops before the restart and says so.
6. **The records stay on the laptop.** They are mode 0700, never committed, and no compare output is pasted into the results document or an issue. The results name the kind of difference (a dconf key of Tinkero's, a default program, a unit) and Tinkero's own paths only.
7. **The master spec's GNOME comparison, divided:** the session ended three ways (menu, `loginctl terminate-session`, a killed compositor) and Tinkero's removal were checked in stage 3's VM check and are not repeated on the daily laptop. The laptop checks the menu logout and a restart, the default keyring with a real browser signed in, and `xdg-user-dir`.
8. **Diego's list, line 11** (a 45.0 home with opencode updated to 45.1) cannot happen on a laptop that starts with 45.1; it was checked in the VM after stage 4's final review and is not on the laptop's list.

## Global Constraints

- Backing up, reinstalling and migrating the laptop are Diego's own work and not part of this project. The checklist only says what this project needs kept, and in which order to install.
- Tinkero itself is installed only with the README's command, from the published COPR: the laptop gets what a stranger gets.
- The recorder (`tests/laptop/gnome-record`, `tests/laptop/gnome-compare`) writes nothing outside its own output folder, sends nothing anywhere, and never enters the skipped folders. Of files it keeps names, modes and hashes, never contents. The settings database is recorded as text (`dconf`, `gsettings`), with the values of path, folder, password, recent and history keys hashed; environment values only for a fixed list of names; processes by program name only.
- Tests never touch the network or run a real package manager. The recorder's test runs with stubs and a fake home.
- Tinkero's own bash uses `set -euo pipefail` and is ShellCheck clean; Python standard library only; no em dashes in prose; at most 292 commands in `desktop/bin` (the recorder lives in `tests/`, not there).
- One issue per task, each a squash PR with `Closes #N` and green CI. `copr-build` runs only when an issue says so.

## Review Focus

1. A migrated home of hundreds of gigabytes with names that hold spaces or newlines, unreadable files and dangling links: the recorder finishes in minutes, records every name once, never enters a skipped folder, and does not stop at an unreadable file (Task 1).
2. Two records of an untouched GNOME differ only by the noise list: the compare shows nothing for them, and a changed dconf key or default program is shown (Task 1).
3. Secrets: no record holds a file's content, a value of an environment variable outside the list, a process's arguments, or anything from a skipped folder (Task 1).
4. A record made from a program that survived a Tinkero session (a tmux or herdr server with `DCONF_PROFILE=tinkero`) would compare Tinkero with Tinkero: the recorder refuses outside a fresh GNOME session (Task 1).
5. Suspend with both external monitors, the NVIDIA driver present: from the menu it suspends and comes back locked with every screen; a docked lid close neither suspends nor locks, by design; an undocked one does both (Task 3, checklist).

## File structure

| Path | Holds |
|---|---|
| `tests/laptop/gnome-record` | `gnome-record NAME [--etc]`: what GNOME looks like to this user, into `~/.local/state/tinkero-check/NAME/` |
| `tests/laptop/gnome-compare` | `gnome-compare [--settings] A B`: the differences between two records, noise left out |
| `tests/laptop/noise` | the noise list `gnome-compare` leaves out, one extended regular expression per line |
| `tests/test-laptop-record.sh` | the tools against stubs and a fake home |
| `docs/guides/laptop-checklist.md` | what Diego does, in order, and what he should see |
| `docs/research/tinkero-45-stage-5-laptop.md` | the results, written as the stage goes |

---

### Task 1: The GNOME recorder, in the repo

Merged before the laptop is wiped: on install day it only needs the repo.

**Files:** Create `tests/laptop/gnome-record`, `tests/laptop/gnome-compare`, `tests/laptop/noise`, `tests/test-laptop-record.sh`. Starting point: the VM's `snap` and `cmp` of stage 3 (`~/scratch/tinkero-stage3/t5/in/`); what differs is below.

**Interfaces:**
- Produces: `gnome-record NAME [--etc]`. It exits 2 with one line unless `XDG_CURRENT_DESKTOP` contains `GNOME`, `DCONF_PROFILE` is unset, and no `Hyprland` runs for this user, and when a record `NAME` exists already (a record is never replaced). It writes `~/.local/state/tinkero-check/NAME/` (mode 0700), built as `.NAME.part` and renamed when whole; a run that fails keeps nothing and says so in one line. It holds:
  - `files`: one `find -xdev -printf` listing. Hidden entries of `~` in full; visible top-level entries by name only (depth 1). Never entered: `.cache .ssh .gnupg .pki .secrets .cert .mozilla .thunderbird .var .docker .npm .nvm .bun .ollama .local/share/keyrings .local/share/containers .local/share/libvirt .local/share/Trash .local/share/flatpak .local/state/tinkero-check .config/google-chrome .config/chromium .config/BraveSoftware .config/microsoft-edge .password-store .kube .aws .azure .config/gcloud .m2 .local/share/remmina`, any `node_modules` or `.git`, and in `.claude .codex .agents .hermes .pi .qwen .grok .copilot .gemini .cursor .minimax .omp .kimi-code` (and their `agent/` and `config/`) everything but `settings*.json`, `config.toml`, `AGENTS.md`, `CLAUDE.md`, `copilot-instructions.md` and the names under `skills/ themes/ hooks/` (and, in `.cursor/extensions`, only `extensions.json` and Tinkero's `omarchy-theme`); this rule comes before the unreadable mark, so no other name in them is listed. Unreadable entries are marked; the run goes on.
  - `config`: sha256 of the files under `.config`, `.local/share/applications`, top-level dotfiles and the agents' settings files above, hashed in one `xargs -0 sha256sum`, Electron's caches (`Cache`, `Code Cache`, `GPUCache`, `CachedData`, `Service Worker`, `blob_storage`, `logs`) left out; a file reached through a link is not hashed; history files (`.bash_history* .zsh_history .python_history .claude.json* .wget-hsts .zcompdump*`) by name only.
  - `dconf`, `gsettings` (as the VM's, with the value of every key matching `password|-uri|director|folder|recent|history` replaced by its sha256); `defaults` (the VM's mime list, browser and terminal, and `xdg-user-dir` for DESKTOP, DOWNLOAD, DOCUMENTS); `apps` (the `.desktop` files of `XDG_DATA_DIRS` read in bash: `Name`, `NoDisplay`, `Hidden`, `OnlyShowIn`, `NotShowIn`); `units`; `sys-enabled` (`systemctl list-unit-files --state=enabled`); `manager` (values for `XDG_* DCONF_PROFILE PATH GTK_* QT_* XCURSOR_* GDK_* XMODIFIERS *_IM_MODULE XCOMPOSEFILE MOZ_* ELECTRON_*`, names only for the rest); `env-names`; `procs` (program name and count); `traces` (program name and variable name, never a value, of each process of the user whose environment names tinkero, omarchy, hypr or uwsm); `audio` (pactl and wpctl only); `keyring` (names, sizes and times of the keyring files); `machine`; `sessions`.
  - With `--etc` (asks for sudo first, before anything is written, and reads `/etc` before the home): `etc`, hashed except `/etc/shadow* /etc/gshadow* /etc/ssh/*key* /etc/NetworkManager/system-connections/*` (names only), and `sys-units`. A failure there fails the run.
- Produces: `gnome-compare [--settings] A B` prints one block per differing record, at most five names per folder (each with all its lines) and then a count, and leaves out the lines `tests/laptop/noise` matches. In `files`, `config` and `etc` it names only Tinkero's own paths (its names, what it seeds into `~/.config`, what its commands write elsewhere: the VS Code, VSCodium and Cursor settings, the agents' folders and instructions, `~/.local/share/icons`; the shell files it adds a line to, the places of `/etc` a package touches) and counts the other changed names per program folder (`./.config/Code: 1`), never by a deeper name; a visible entry of `~` counts as `./(visible)`. `--settings` compares only `dconf gsettings defaults apps units sys-enabled manager traces sessions`. Exit 0 with no difference, 1 with one, 2 on a missing or unreadable record.

- [ ] **Step 1: Write the failing test** `tests/test-laptop-record.sh`, with a fake `HOME` and stubs on `PATH` for `dconf gsettings gio xdg-mime xdg-settings xdg-user-dir systemctl ps pgrep pactl wpctl busctl nmcli loginctl getenforce`. Assert:
  - outside GNOME (`XDG_CURRENT_DESKTOP=Hyprland`), with `DCONF_PROFILE=tinkero`, and with a `pgrep` stub that finds Hyprland: exit 2, nothing written;
  - `gnome-record a` creates the folder, mode 0700, and writes nothing else under `$HOME`;
  - `files` lists a name with a space and one with a newline, each once, a dangling link, and an unreadable file marked so; the run ends with status 0;
  - a file in each skipped folder (and in `proj/node_modules`, `.claude/projects`) is not listed; a visible `Work/inner/file` lists `Work` only;
  - a file holding `SECRET-CANARY-1`, an environment variable `API_KEY=SECRET-CANARY-2` in the `systemctl show-environment` stub, and a `ps` stub whose arguments hold `SECRET-CANARY-3`: `grep -r SECRET-CANARY` on the record folder finds nothing;
  - 20 000 files in the fake home are recorded in under 60 seconds in the container;
  - two records with nothing changed: `gnome-compare a b` prints nothing and exits 0;
  - a changed dconf answer and a new file in `.config`: `gnome-compare a c` names both and exits 1; `--settings` names only the dconf one;
  - `gnome-compare a missing` exits 2.
- [ ] **Step 2: Run it, see it fail** in the `localhost/tinkero-ci` container. Expected: the tools do not exist.
- [ ] **Step 3: Write the three files**, bash with `set -euo pipefail`, `LC_ALL=C` sorting; the noise list starts from the VM's `cmp` and `norm`.
- [ ] **Step 4: Run it, see it pass**, then every step of `ci.yml` in the container.
- [ ] **Step 5: Commit**, `(#N)` in the subject.

### Task 2: Install day (Diego)

The checklist's "Before you wipe" and "Install day", in that order. Done when Diego is in GNOME on Fedora 45 and an agent session is open in `~/ventures/tinkero`.

### Task 3: The first hour (together)

- [ ] **Step 1:** The machine settles: the rest of the home restored, `sudo dnf upgrade`, a restart, the NVIDIA driver and voxtype working in GNOME. The image `localhost/tinkero-ci` is built again for the fixes to come: `fedora:45` with the packages of the Tools step in `.github/workflows/ci.yml`.
- [ ] **Step 2:** The baseline, recorded by Diego in a new GNOME terminal: the keyring probe of the checklist first, then `before-1 --etc`, a logout and login, `before-2`, a restart, `before-3 --etc`. The agent runs `gnome-compare before-1 before-2` and `before-2 before-3`; what is GNOME's own noise on this laptop goes into `tests/laptop/noise` through a PR, as patterns of GNOME's and Fedora's own paths and keys only, since the file is public.
- [ ] **Step 3:** Tinkero is installed with the README's command, word for word.
- [ ] **Step 4:** The checklist's "First hour" lines, each Pass or Fail with what was seen, into the results document.
- [ ] **Step 5:** A logout to GNOME, `after-0`; a restart, `after-1 --etc`. The agent runs `gnome-compare before-2 after-0` and `before-3 after-1`. Every difference is in the README's "What Tinkero shares with GNOME" or in the noise list; anything else is a Fail. In `keyring`, a new, missing or renamed file is a Fail; a changed size or time is not.
- [ ] **Step 6:** Each Fail becomes an issue, with what was seen and no record's names. The results document lands through a PR.

### Task 4: Two weeks (Diego, with fixes as they come)

- [ ] Daily use. What breaks or feels wrong is said in one sentence; it becomes an issue, Diego approves it, and it is fixed through the stage 4 loop (test first, review, green CI). A fix is published only when an issue says so, and reaches the laptop with `tinkero-update`.
- [ ] Day 7 and day 14: a GNOME login, `gnome-record day-N --etc`, and `gnome-compare --settings before-3 day-N`. Diego says which GNOME settings he changed himself; `files`, `config` and `etc` are looked at for Tinkero's own paths only.
- [ ] The checklist's "With your accounts", each line Pass or Fail in the results.
- [ ] Qt updates: see Choice 5.

### Task 5: Close the stage

- [ ] Every line of the design's "Acceptance, on the laptop" has a Pass, or a Fail with its issue; Choice 7 says which parts of the GNOME comparison stage 3 passed.
- [ ] Results document, `docs/guides/workflow.md` (stage 5 done) and the design's Status line, through a PR with `Closes #N`.

## Deviations
- Task 1: `files` keeps type, mode and name, no size: what a file holds shows in `config`, and sizes of state files would only add noise.
- Task 1: `ci.yml` ShellChecks `tests/laptop/gnome-record` and `gnome-compare`, which its globs did not reach.
- Task 1, fix round 1: the unreadable-file checks now run as uid 65534 when the test is root (through python3, since fedora:45 has neither setpriv nor runuser), so CI runs them.
