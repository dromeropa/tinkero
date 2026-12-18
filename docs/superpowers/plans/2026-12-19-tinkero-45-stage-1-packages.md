# Tinkero 45 stage 1: packages. Implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `distro/fedora/specs/` holds the Fedora 45 package set, the whole set builds and installs on a clean Fedora 45, and publishing it can only reach Fedora 45.

**Architecture:** The specs changed and proven in stage 0 move into the repository, with the packages the new desktop does not use removed. `build/tinkero-copr` names one chroot on every build. Everything is built locally in `fedora:45` containers first; publishing is a separate act that needs Diego.

**Tech stack:** RPM specs, bash, podman, copr-cli (2.9 options checked), libvirt for the clean VM.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md`, section 5 and the stage 1 row of section 8. Facts come from `docs/research/tinkero-45-stage-0-findings.md`.

**Approval:** The scope was described to Diego on 2026-12-18, who said to start it overnight if stage 0 passed, locally only. Diego has not read this plan yet.

## Global constraints

- Nothing is pushed, published or registered. No copr-cli command runs except with `TINKERO_COPR_DRY_RUN=1`.
- No package is installed on the host. Do not run `./dev check` or `tests/run` on the host until #76 is fixed; run them in a container.
- Fedora 44 builds in the COPR stay as they are.
- No em dashes in Tinkero's own prose. bash with `set -euo pipefail`, ShellCheck clean.
- Every remote source has a SHA-256 pin. `Release:` carries `%{?dist}`.

## What changes in the set

| Package | Action |
|---|---|
| nine packages in the findings' version table | the version and build changes listed there |
| hyprland | also drop the bundled Lua 5.5: Fedora 45 ships 5.5.1 |
| quickshell | distributor text names Tinkero's COPR |
| hyprpicker | 0.4.7 to 0.4.8 |
| hyprland-preview-share-picker | 0.2.1 to commit `90ee200`, the one Omarchy v4.6.1 ships, because its config file follows that version |
| omasnap | new, 1.27.0 |
| tensaku, voxtype | removed: replaced by omasnap and by voxtype's own RPM |
| ttfx | removed: v4.6.1 only uses it in `omarchy-provision-owner`, which is cut |
| tinkero | stays out of `build-order.txt` until stage 2. The template still builds the 4.0.4 desktop, and "all" must not publish that for Fedora 45 |
| herdr, mise, gpu-screen-recorder, tinkero-nerd-fonts, uwsm, glaze, hyprsunset and the other Hyprland libraries | unchanged versions, rebuilt |

## Review focus

- A build started by hand without naming a chroot reaches Fedora 44: expected, never.
- Someone with the Fedora 44 set upgrades to 45: the 45 packages must sort higher or equal, so no package keeps an fc44 build forever.
- Fedora's own older Hyprland libraries (hyprutils 0.7.1, hyprcursor, hyprlang, quickshell 0.2.1) are offered next to ours: ours must win, and removing the COPR must be possible.
- A package links against a library version that another package in the set replaced: caught by installing the whole set at once and running each program.
- The set pulls `gnome-keyring` back in: expected, no package in it does.

---

### Task 1: The specs

**Files:**
- Modify: the specs and `.sources` files named above, `distro/fedora/specs/build-order.txt`, `distro/fedora/specs/README.md`, `upstream.lock`, `tests/test-specs.sh`
- Create: `distro/fedora/specs/omasnap.spec`, `omasnap.spec.sources`
- Delete: `tensaku.spec*`, `voxtype.spec*`, `ttfx.spec*`

**Interfaces:**
- Produces: `build-order.txt` with 23 packages, omasnap listed, tinkero not; `upstream.lock` with the Hyprland and Quickshell pins the specs carry.

- [ ] **Step 1: Write the failing tests** in `tests/test-specs.sh`: the order lists 23 packages and there are 23 spec files; omasnap is in; tensaku, voxtype, ttfx and tinkero are out; `hyprland.spec` Version equals the lock's `hyprland` and has no `bundled(lua)`; no spec outside comments and changelogs says `agaspar`; no spec requires `gnome-keyring`.
- [ ] **Step 2: Run** `bash tests/test-specs.sh`. Expected: those assertions fail.
- [ ] **Step 3: Apply the changes** in the table. Lock: `hyprland=0.57.2`, `quickshell=0.3.2^7.git2b4501a`, its commit, `quickshell_release=1`. `fedora=` stays 44: it pairs with `install.sh`, which moves in stage 3.
- [ ] **Step 4: Run it again.** Expected: all pass. Also `rpmspec -P` and `rpmlint` on every spec, in a container.
- [ ] **Step 5: Commit.**

### Task 2: Publishing reaches Fedora 45 only

**Files:**
- Modify: `build/tinkero-copr`, `tests/test-copr.sh`, `.github/workflows/copr-build.yml`, `.github/workflows/ci.yml`, `distro/fedora/specs/README.md`

**Interfaces:**
- Produces: `TINKERO_COPR_CHROOT`, default `fedora-45-x86_64`. `build` runs `copr-cli build-package PROJECT --name PKG --chroot CHROOT`. `register` adds `--chroot-denylist 'fedora-44-*'`.

- [ ] **Step 1: Write the failing tests** in `tests/test-copr.sh`: every `build-package` call carries `--chroot fedora-45-x86_64`; both register calls carry the denylist; a `TINKERO_COPR_CHROOT` that matches the denylist, or is not of the form `fedora-NN-x86_64`, stops with exit 1 and calls nothing; counts are 23; the tinkero path is tested against a fixture root whose order file lists tinkero.
- [ ] **Step 2: Run** `bash tests/test-copr.sh`. Expected: they fail.
- [ ] **Step 3: Implement.** Both workflows use `container: fedora:45`. CI's vendored Rust example becomes `hyprland-preview-share-picker`. The README gives the one command Diego runs first, naming both chroots, because `copr-cli modify --chroot` replaces the list: `copr-cli modify dromero/tinkero --chroot fedora-44-x86_64 --chroot fedora-45-x86_64`.
- [ ] **Step 4: Run it again.** Expected: pass; `shellcheck -x -e SC1090,SC1091 build/tinkero-copr tests/test-copr.sh` is clean.
- [ ] **Step 5: Commit.**

### Task 3: The whole set builds and installs

- [ ] **Step 1: Build every package** in build order in `fedora:45` containers from the committed specs, each seeing the earlier ones as a repository.
- [ ] **Step 2: In a clean VM** (a snapshot of `tinkero-45-clean`): `dnf install --assumeno` of the whole set resolves; then install it, with nothing from Fedora 44 and no `gnome-keyring`. Every installed program starts (`--version` or `--help`), and `rpm -V` is clean.
- [ ] **Step 3: In the stage 0 VM,** move to the final packages and repeat the short check: session starts, shell answers, lock and unlock, screenshot, share picker opens.
- [ ] **Step 4: Run `./dev check`, `./dev gates` and CI's other steps** in a `fedora:45` container. Expected: the same result as on `master` in `fedora:44`, or each difference explained.
- [ ] **Step 5: Add the result** to the findings document and commit.

### Task 4: What waits for Diego

- [ ] Write the pull request text and the list of commands for publishing, in order. Do not run them.

## Deviations

- Task 1: `upstream.lock` keeps `fedora=44`. `install.sh` is its pair and moves in stage 3; `tests/test-install.sh` holds the two together.
- Task 1: dropping the bundled Lua also dropped `readline`, which hyprctl needs. The full build caught it; `hyprland.spec` now requires it.
- Task 2: `tinkero` is out of the build order until stage 2, so its COPR path is tested against a fixture.
- Task 3: the share picker opens from a real request, but following the stream, and screen recording, move to stage 5. The recorder does not support the VM's graphics card.
- Task 3: omasnap starts only inside a graphical session. `rpm -V` reports the capability that gpu-screen-recorder's install script sets. Four Fedora packages that came in as dependencies are still `fc44` builds, Fedora's own.
- Review: publishing runs the COPR workflow twice instead of once, because one run would come close to its six-hour limit.
- Review: the packages no longer in the build order (`tinkero`, `tensaku`, `ttfx`, `voxtype`) get no Fedora 44 denial. The script and the workflow cannot build them; the COPR website could.
