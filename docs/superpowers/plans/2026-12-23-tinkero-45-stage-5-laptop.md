# Tinkero 45 stage 5: the laptop

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tinkero 45.1 runs as Diego's daily desktop on the Dell XPS 15 9520 for two weeks, with GNOME still there to fall back to, and the laptop's acceptance in the design passes; what goes wrong is fixed or filed.

**Architecture:** One small piece of code comes first: the GNOME recorder that stages 3 and 4 used in the VM moves from scratch into `tests/laptop/`, so that the comparison can be made on the real machine. Everything else is a checklist that Diego works through on the laptop with an agent session beside him (`docs/guides/laptop-checklist.md`), a results document, and the usual issue loop for each fault.

**Tech Stack:** bash, GNOME's own tools (dconf, gsettings, gio), Fedora 45, the published Tinkero 45.1 from the COPR.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (3.4 "The target laptop", section 8: stage 5 and "Acceptance, on the laptop") and `docs/superpowers/specs/2026-09-17-tinkero-design.md` (section 5, the GNOME comparison).

## Choices made here

1. **Down time is the install, nothing else.** The order of the install day puts the agent session back within minutes of the restored home (Task 2). Everything after that is done together.
2. **The laptop is Diego's.** An agent session on it runs only the read-only commands the checklist names, after Diego says go for that section. Anything that changes the machine (a package, a setting, a file outside the repo) is asked for each time. Sign-ins are Diego's alone; their files are never read.
3. **The GNOME baseline is recorded before Tinkero is installed**, after the NVIDIA driver and voxtype, so that the comparison measures Tinkero alone.
4. **No new desktop code is planned.** Faults found become issues; fixes go through the same loop as stage 4, and a 45.2 is published only when an issue says so.
5. **Qt is watched by hand** (design, section 8): when `dnf upgrade` lists a `qt6-qtbase` or `qt6-qtdeclarative` update, Diego stops before the restart and says so.

## Global Constraints

- Backing up, reinstalling and migrating the laptop are Diego's own work and not part of this project. The checklist only says what this project needs kept, and in which order to install.
- Tinkero itself is installed only with the README's command, from the published COPR: the laptop gets what a stranger gets.
- The recorder (`tests/laptop/gnome-record`, `tests/laptop/gnome-compare`) reads and writes nothing outside its own output folder, sends nothing anywhere, stores names, sizes, modes and hashes but no file contents, and skips `~/.ssh`, `~/.gnupg`, `~/.local/share/keyrings`, `~/.claude` and the browsers' profiles.
- Tests never touch the network or run a real package manager. The recorder's test runs with stubs and a fake home.
- Tinkero's own bash uses `set -euo pipefail` and is ShellCheck clean; no em dashes in prose; at most 292 commands in `desktop/bin` (the recorder lives in `tests/`, not there).
- One issue per task, each a squash PR with `Closes #N` and green CI. `copr-build` runs only when an issue says so.

## Review Focus

1. A migrated home with hundreds of thousands of files, names with spaces or newlines, unreadable files and dangling links: the recorder finishes in minutes, records every name once, and does not stop at the first unreadable file (Task 1).
2. Two records of an untouched GNOME differ only by noise (caches, times, process ids): the compare shows no difference for them, and a changed dconf key or default program is shown (Task 1).
3. Secrets: no record holds the content of a file, a token from the environment, or anything from the excluded folders (Task 1).
4. The NVIDIA driver present, both external monitors on the Intel ports, a suspend with the lid closed: the session and the monitors come back (Task 3, checklist).
5. The agent session is lost on install day (wrong user name, repo in another folder): the checklist still gets it back, from GitHub and the plan (Task 2).

## File structure

| Path | Holds |
|---|---|
| `tests/laptop/gnome-record` | `gnome-record NAME`: what GNOME looks like to this user, into `~/.local/state/tinkero-check/NAME/` |
| `tests/laptop/gnome-compare` | `gnome-compare A B`: the differences between two records, noise left out; status 0 when none |
| `tests/test-laptop-record.sh` | the two tools against stubs and a fake home |
| `docs/guides/laptop-checklist.md` | what Diego does, in order, and what he should see |
| `docs/research/tinkero-45-stage-5-laptop.md` | the results, written as the stage goes |

---

### Task 1: The GNOME recorder, in the repo

Before the laptop is wiped: once it is merged, the install day only needs a `git clone`.

**Files:** Create `tests/laptop/gnome-record`, `tests/laptop/gnome-compare`, `tests/test-laptop-record.sh`. Source to port: the VM's `snap` and `cmp` of stage 3 (`~/scratch/tinkero-stage3/t5/in/`), minus what only a VM needs (`genv`, the probe of the keyring).

**Interfaces:**
- Produces: `gnome-record NAME [--etc]` writes `~/.local/state/tinkero-check/NAME/{files,config,dconf,defaults,apps,gsettings,units,manager,env-names,procs,audio,machine,sessions}` and, with `--etc` (asks for sudo itself), `etc` and `sys-units`. `gnome-compare A B` prints one block per differing record and exits 0 when there is none, 1 when there is, 2 on a missing record.

- [ ] **Step 1: Write the failing test** `tests/test-laptop-record.sh`. With a fake `HOME` and stubs on `PATH` for `dconf gsettings gio xdg-mime xdg-settings systemctl ps pactl wpctl busctl nmcli loginctl getenforce`, assert:
  - `gnome-record a` creates `$HOME/.local/state/tinkero-check/a/` and writes nothing else under `$HOME` (a listing of the fake home before and after differs only there);
  - `files` lists a name with a space and a name with a newline, each once, and a dangling link;
  - an unreadable file is listed, marked unreadable, and the run ends with status 0;
  - nothing under `.ssh`, `.gnupg`, `.local/share/keyrings`, `.claude`, `.mozilla` is listed, and no file content appears in any record (a file holding `SECRET-CANARY` is recorded, then `grep -r SECRET-CANARY` on the record folder finds nothing);
  - `config` holds a hash for files under `.config`, top-level dotfiles and `.local/share/applications`; elsewhere only size and mode;
  - two records with nothing changed: `gnome-compare a b` prints nothing and exits 0;
  - a changed dconf stub answer and a new file in `.config`: `gnome-compare a c` names both and exits 1;
  - `gnome-compare a missing` exits 2.
- [ ] **Step 2: Run it, see it fail** in the `localhost/tinkero-ci` container: `tests/test-laptop-record.sh`. Expected: fails, the tools do not exist.
- [ ] **Step 3: Write `gnome-record` and `gnome-compare`**, bash with `set -euo pipefail`, `LC_ALL=C` sorting, and the noise filter of stage 3's `snap` (`norm`).
- [ ] **Step 4: Run it, see it pass**, then every step of `ci.yml` in the container.
- [ ] **Step 5: Commit**, `(#N)` in the subject.

### Task 2: Install day (Diego)

The order in `docs/guides/laptop-checklist.md`, "Install day". Done when Diego is in GNOME on Fedora 45, the NVIDIA driver and voxtype work there, and an agent session is open in `~/ventures/tinkero`.

### Task 3: The first hour (together)

- [ ] **Step 1:** The GNOME baseline: `gnome-record before-1 --etc`, a logout and login, `before-2`, a restart, `before-3`. `gnome-compare before-1 before-2` and `before-2 before-3` show GNOME's own noise; it is written down.
- [ ] **Step 2:** Tinkero is installed with the README's command, word for word.
- [ ] **Step 3:** The checklist's "First hour" lines, each Pass or Fail with what was seen, into `docs/research/tinkero-45-stage-5-laptop.md`.
- [ ] **Step 4:** A logout to GNOME, `gnome-record after-1 --etc`, `gnome-compare before-3 after-1`. Every difference is in the README's "What Tinkero shares with GNOME" or GNOME's own noise of Step 1; anything else is a Fail.
- [ ] **Step 5:** Each Fail becomes an issue, with what was seen. Commit the results document through a PR.

### Task 4: Two weeks (Diego, with fixes as they come)

- [ ] Daily use. What breaks or feels wrong is said in one sentence; it becomes an issue, Diego approves it, and it is fixed through the stage 4 loop (test first, review, green CI). A fix is published as 45.2 only when an issue says so.
- [ ] Day 7 and day 14: a GNOME login, `gnome-record day-N --etc` and `gnome-compare before-3 day-N`.
- [ ] Diego's list (the checklist's "With your accounts") is done in these two weeks; each line Pass or Fail in the results.
- [ ] Qt updates: see Choice 5.

### Task 5: Close the stage

- [ ] Every line of the design's "Acceptance, on the laptop" has a Pass, or a Fail with its issue.
- [ ] Results document, `docs/guides/workflow.md` (stage 5 done) and the design's Status line, through a PR with `Closes #N`.

## Deviations
