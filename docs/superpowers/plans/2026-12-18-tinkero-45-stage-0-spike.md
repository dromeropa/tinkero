# Tinkero 45, Stage 0: Spike Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (recommended here) or superpowers:subagent-driven-development to carry out this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** find out, in a throwaway Fedora 45 VM, whether the chosen parts of Omarchy 4.6.1 run on Fedora 45, before anything permanent is built.

**Architecture:** build the needed RPMs in a `fedora:45` Podman container on the host, install them in a new VM, lay a roughly trimmed 4.6.1 tree on top, and answer eight questions. Only a findings document reaches the repository.

**Tech Stack:** Podman, rpmbuild, libvirt (`qemu:///session`), kickstart, bash, Hyprland 0.57.2, Quickshell.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md`

## Global Constraints

- Throwaway. Everything except the findings lives in `~/scratch/tinkero-stage0/`. Nothing is published: no COPR, no push, no release.
- The host gets no package, no `sudo`, and no change to GNOME. The VMs `tinkero-2f`, `tinkero-spike` and `tinkero-spike-clean-f44` are not touched.
- Never run `./dev check` or `tests/run` on this host until #76 is fixed: they install a real application.
- Upstream base: v4.6.1, commit `9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c`, tarball SHA-256 `cc9150d902ff763d5b6fd2a6ce145732867087fc4eed35a7fdcacf41cc6da370`.
- Hyprland `0.57.2`; Quickshell commit `2b4501a282689792b62e94f3fb30d8f512324fe6` with Tinkero's PAM patch. Start with none of Omarchy's own patches.
- SELinux stays enforcing in the VM. No boolean, policy or permissive change to make a test pass.
- Findings name what was run and what it printed. A question not answered is written down as not answered.

## The questions

| # | Question | Pass |
|---|---|---|
| Q1 | Does the session start from GDM? | Desktop appears; `hyprctl configerrors` is empty |
| Q2 | Does the shell load on unpatched Quickshell? | `omarchy-shell shell ping` answers; no QML load error in the journal. If it fails: passes with `load_qtquick_611.patch` |
| Q3 | Do the bar and right-hand panels work? | Network, Bluetooth, audio, displays, power and agents each open with no QML error |
| Q4 | Do two monitors have their own workspaces? | A second output gets its own set; its settings survive being removed and added |
| Q5 | Does the lock take a password under SELinux enforcing? | Wrong one refused, right one accepted, the failure tally cleared, no denial |
| Q6 | Does the dictation bubble float? | Listed by `hyprctl layers` as `voxtype-osd` on the overlay level, absent from `hyprctl clients`; no window moves when it appears |
| Q7 | Does the drop-down console open? | `Super + ~` shows it, and again hides it |
| Q8 | How much of Omarchy is really needed? | The list of commands called but not shipped, each marked cut or keep |

**Stop and return to the design if** Q1, Q2 or Q5 fails with no fix that respects the constraints, or Q8 shows the chosen features need more than 300 commands.

## Review Focus

Conditions the questions do not cover that are most likely to bite later. Each has a check in Task 4.

1. Screen unlocked after ten minutes idle, not only by hand: the lock appears and unlocks.
2. Login to GNOME after a Tinkero session: no `omarchy-*` process is left running.
3. The shell is killed: the bar comes back within ten seconds.
4. No network at login: the session starts and the network panel still opens.
5. A dictation started while a window is full screen: the bubble is still visible.

---

### Task 1: Build the packages

**Files:**
- Create: `~/scratch/tinkero-stage0/specs/` (copies of `distro/fedora/specs/`), `~/scratch/tinkero-stage0/build-set.sh`
- Nothing in the repository changes.

**Interfaces:**
- Produces: `~/scratch/tinkero-stage0/repo/`, a dnf repository of unsigned F45 RPMs; `~/scratch/tinkero-stage0/build-notes.md`, one line per spec change.

- [ ] **Step 1: Copy the specs and set versions.** Build set, in this order:

| Package | Version | | Package | Version |
|---|---|---|---|---|
| glaze | as now | | hyprcursor | 0.1.14 |
| hyprland-protocols | 0.8.0 | | aquamarine | 0.16.0 |
| hyprutils | 0.14.5 | | hyprtoolkit | 0.8.0 |
| hyprwayland-scanner | 0.4.6 | | hyprland | 0.57.2 |
| hyprlang | 0.6.8 | | hyprland-guiutils | 0.2.2 |
| hyprgraphics | 0.8.0 | | xdg-desktop-portal-hyprland | 1.5.0 |
| hyprwire | 0.3.1 | | uwsm | as now |
| | | | quickshell | `0.3.2^7.git2b4501a` |

  `tinkero-nerd-fonts` and `mise` are taken from the existing Fedora 44 COPR build. `herdr`, `hyprpicker`, `hyprsunset`, `tensaku`, `ttfx`, `gpu-screen-recorder` and `hyprland-preview-share-picker` are left for stage 1.

- [ ] **Step 2: Write `build-set.sh`.** For each package, inside `registry.fedoraproject.org/fedora:45`: fetch sources with `spectool -g`, check each against its `.sources` line, `dnf builddep`, `rpmbuild -bb`, copy the RPMs to `repo/`, run `createrepo_c`, and make that repository available to the next package. It stops at the first failure. For a changed version, write the new SHA-256 into the copied `.sources`; for Hyprland it must equal `34dbec0738ab88c8228caf89385662688ab1601ea58fbe5c60a6b6ab383db46d`.

- [ ] **Step 3: Run it.**
  Run: `~/scratch/tinkero-stage0/build-set.sh 2>&1 | tee ~/scratch/tinkero-stage0/build.log`
  Expected: it ends with exit 0 and `repo/` holds an RPM for all 15 packages. Record every spec change in `build-notes.md`; stage 1 starts from it.

- [ ] **Step 4: Check that the set installs.**
  Run, in a fresh `fedora:45` container with `repo/` mounted: `dnf install --assumeno hyprland quickshell uwsm xdg-desktop-portal-hyprland hyprland-guiutils`
  Expected: it resolves, with `quickshell` from our repository and not Fedora's 0.2.1.

### Task 2: Make the Fedora 45 VM

**Files:**
- Create: `~/scratch/tinkero-stage0/ks.cfg`, `~/scratch/tinkero-stage0/vm.env` (mode 600: VM name, address, throwaway password, key path)

**Interfaces:**
- Consumes: `repo/` from Task 1.
- Produces: VM `tinkero-45`, its clean copy `tinkero-45-clean`, and SSH access as user `tink`.

- [ ] **Step 1: Check room.** The host has 32 GB and `tinkero-2f` uses 8. Ask Diego before shutting that VM down; otherwise give the new one 6 GB.

- [ ] **Step 2: Install unattended.** Kickstart: the Workstation environment, GDM, btrfs, SELinux enforcing, user `tink` in `wheel`, SSH with a key made for this VM. Use `virt-install --location https://download.fedoraproject.org/pub/fedora/linux/releases/45/Everything/x86_64/os/`, UEFI, 40 GB disk, 4 CPUs, and graphics pinned to the Intel chip as in `docs/guides/phase-0-spike.md` section 2. Forward an SSH port to the guest, because `qemu:///session` networking is not reachable from the host.
  Expected: `ssh tink@...` works and `getenforce` prints `Enforcing`.

- [ ] **Step 3: Update, then clone.** `sudo dnf upgrade -y`, shut down, `virt-clone --original tinkero-45 --name tinkero-45-clean --auto-clone`.

- [ ] **Step 4: Install the packages.** Copy `repo/` in, add it with a higher priority than Fedora's, and install the Task 1 set plus the `Requires` of `tinkero.spec.in` that exist on Fedora 45.
  Expected: `rpm -q hyprland` prints `0.57.2`. Any name that does not resolve goes into the findings.

### Task 3: Lay down the trimmed desktop

**Files:**
- Create: `~/scratch/tinkero-stage0/lay-tree.sh` (runs in the VM), `~/scratch/tinkero-stage0/keep-commands.txt`

**Interfaces:**
- Consumes: the v4.6.1 tarball, checked against the SHA-256 above.
- Produces: `/usr/share/omarchy`, the kept commands in `/usr/bin`, and a "Tinkero spike" entry at GDM.

- [ ] **Step 1: Write the keep list.** Start from the references reachable from `shell/`, `default/hypr/` and `config/hypr/`, leaving out spec section 3.2 and stopping at the cut points in section 4. The trial counted 223.

- [ ] **Step 2: Write `lay-tree.sh`.** It must:
  - install `shell/`, `default/`, `config/` and `themes/`, without the plugin directories `dock`, `dev-gallery`, `local-models` and `panels/{elsewhen,weather,tailscale,dropbox,camera,mv7plus,fingerprint,speedtest,disk-speedtest,wifiqr}`, and with only `en` under `default/i18n`;
  - install only the commands in `keep-commands.txt`;
  - put a stand-in at every other v4.6.1 command name that logs `NOT-SHIPPED <name> <caller>` to the journal and exits 1. This is how Q8 is measured;
  - replace the cut points: package checks use `rpm -q`, `omarchy-provision-first-run` does nothing, the update check exits 1;
  - set the bar layout from spec section 3.1;
  - install Tinkero's `tinkero-pam-sync` and PAM files from the repository and run it;
  - copy user config into `~/.config` for `tink`, and set one theme;
  - add the GDM entry with `Exec=uwsm start -g -1 -e -D Hyprland hyprland.desktop`;
  - enable no user unit, and run `restorecon` on everything it installed.

- [ ] **Step 3: Run it and check the files.**
  Expected: `sudo restorecon -nRv /usr/share/omarchy /usr/bin` prints nothing; `bash -n` passes on every kept shell command; no kept command names `pacman` outside a comment, except those listed in the findings as needing an edit.

### Task 4: Answer the questions

**Files:**
- Create: `~/scratch/tinkero-stage0/evidence/` (screenshots from `grim`, command output)

**Interfaces:**
- Consumes: the VM from Task 3.
- Produces: one evidence file per question, `q1.txt` to `q8.txt`.

- [ ] **Step 1: Q1 and Q2.** Log in at GDM. Run `hyprctl configerrors`, `omarchy-shell shell ping`, and `journalctl -b -t omarchy-shell`. If the shell does not load, rebuild Quickshell with upstream's `load_qtquick_611.patch`, note its checksum, and repeat. Record both results.

- [ ] **Step 2: Q3.** Open each panel, take a screenshot, and check the journal after each one. A VM has no Bluetooth, battery or Wi-Fi: "opens and says so" passes here, and the rest is marked for stage 5.

- [ ] **Step 3: Q4.** `hyprctl output create headless`, then check workspaces on both outputs, set a scale, remove the output, add it again.

- [ ] **Step 4: Q5.** On a fresh boot, with no `faillock` command run first: lock, one wrong password, one right. Then `faillock --user tink` shows no failures, and `sudo ausearch -m AVC -ts boot` shows nothing from the desktop.

- [ ] **Step 5: Q6.** Install `voxtype-1.3.2-1.x86_64.rpm` from its GitHub release (SHA-256 `05f5c0969f42864bcaacc0fb56293ce2ec61b113be10fe98fa1bccf8753e2c08`) with the `tiny.en` model on the CPU. With two windows tiled, save `hyprctl clients -j`, start recording, then save `hyprctl layers -j`, `hyprctl clients -j` and a screenshot.
  Expected: a `voxtype-osd` layer, and identical window positions before and after.
  **Diego looks at this one** in the VM window, because "nice and smooth" is a judgement only Diego can make. NVIDIA is stage 5.

- [ ] **Step 6: Q7.** Open and close the console. With no agent installed, the agent picker is the expected content.

- [ ] **Step 7: The five Review Focus checks**, in the order listed, each recorded in `evidence/focus.txt`.

- [ ] **Step 8: Q8.** `journalctl -b | grep NOT-SHIPPED | sort | uniq -c`. Mark each name "cut the call" or "ship it", and give the final command count.

### Task 5: Write it down

**Files:**
- Create: `docs/research/tinkero-45-stage-0-findings.md`
- Modify: `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (only where a finding contradicts it)

- [ ] **Step 1: Write the findings:** a table of Q1 to Q8 with pass, fail or not answered and the evidence; which upstream patches are needed; the spec changes from `build-notes.md`; the corrected keep list and cut points; anything stage 5 must test; and a recommendation to go on or stop.

- [ ] **Step 2: Correct the design** where it was wrong, each change citing its finding.

- [ ] **Step 3: Commit on the task branch.**

```bash
git add docs/research/tinkero-45-stage-0-findings.md docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md
git commit -m "docs: Tinkero 45 stage 0 findings"
```

- [ ] **Step 4: Give Diego the result and the recommendation.** Keep the VMs until Diego decides. The stage 1 plan is written only after a go.
