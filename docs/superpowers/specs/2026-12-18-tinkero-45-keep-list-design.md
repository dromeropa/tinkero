# Tinkero 45: a desktop made of what we choose

**Status:** approved by Diego, 2026-12-18, after an independent review (section 12). Corrected on 2026-12-19 where stage 0 proved it wrong; each change points to `docs/research/tinkero-45-stage-0-findings.md` ("findings"). Brought up to date on 2026-12-20 with what stage 2 decided and found; its plan's Deviations have the reasons. Stages 0 to 3 are done: 45.0 was published on 2026-12-20 (`docs/research/tinkero-45-stage-3-vm-check.md`). Stage 4 is done: 45.1 was published on 2026-12-21 (`docs/research/tinkero-45-stage-4-vm-check.md`).
**Replaces:** in `2026-09-17-tinkero-design.md`, the parts that make Tinkero a patched copy of a pinned Omarchy tag (4.2 to 4.5, 4.12, 4.13's build-time machinery), the Fedora 44 target, and the package names in its 4.1 and 6 where section 5 here differs. Everything that document says about the host (4.6 to 4.9, section 5) stays binding unless this one says otherwise.
**How to read it:** "Decided" means Diego said so in the 2026-12-18 discussion. "Call" means the writer filled it in and gives the reason; correct any of them.

## 1. Intent

Diego runs Fedora and wants to keep it. Tinkero adds the three things Omarchy does well: tiling with its keybindings and workflow, a shell whose widgets and panels Diego can build, and an agent built into the desktop. The hard limit is low maintenance.

Until now Tinkero took a whole Omarchy release and removed the Arch parts. A trial against v4.6.1 on 2026-12-18 showed what that costs: 2 of 14 patches applied, 5 of 7 gates failed, and upstream had grown from 444 to 689 commands in three months. Most of that growth is in areas Tinkero excludes.

So the direction turns around. Tinkero holds the parts Diego chose, owns them, and grows one feature at a time. Diego uses Omarchy on a work laptop and will spot features there.

### Goals

1. A daily-usable desktop on Fedora 45 with the feature set in section 3.
2. A new Omarchy release creates no work unless Diego wants something from it.
3. Adding one Omarchy feature later is a small, repeatable job.
4. Per machine, upkeep is `dnf upgrade` and `mise up`.

### Non-goals

- Following Omarchy releases, or matching the work laptop.
- Fedora 44, or an upgrade path from Tinkero 4.0.4. It has only run in test VMs (call: no migration code is written).
- Everything in the master spec's section 3: no ISO, no boot or login changes, no app catalogue, x86_64 only, NVIDIA documented and not supported.

### It has failed if

- it needs attention every time Omarchy releases;
- GNOME on the same machine behaves differently because Tinkero is installed;
- adding a feature means importing half of Omarchy.

## 2. Approaches

| | Approach | Trade-off |
|---|---|---|
| **A, picked** | **Keep only what is chosen.** Start from v4.6.1, import a chosen set, leave the rest | Upstream releases stop creating work. Upstream fixes stop arriving by themselves, and copying gets harder as the two drift apart |
| B | Take every release and remove what does not fit (today's method) | Closest to Omarchy, gets every fix, but each release repeats the cleanup the trial measured |
| C | Write a new shell and borrow single panels | Smallest result, by far the most work, and it loses the plugin system |

Decided: A, starting from v4.6.1, on Fedora 45, abandoning the 4.0 base.

## 3. What is in the first version

### 3.1 Features

**Tiling**
- Hyprland with Omarchy's tiling keybindings, window rules, scratchpad, and the tiling and scrolling layouts.
- Separate workspaces per monitor (decided: Diego uses several).
- Call: floating is left out of the `Super + L` cycle, because without titlebars or a dock it is a half feature. Floating one window still works.

**Bar and panels** (decided: Diego singled out the richer panels on the right)
- Left: menu, workspaces. Centre: indicators, clock. Right: tray, keyboard layout, agents, Bluetooth, audio, network, displays, power.
- Network panel, with the sign-in button for hotel and airport Wi-Fi. Sign-in opens in the default browser; upstream's floating window needs a Chromium browser. Its DNS switcher is left out, because it changes the host's network for GNOME too.
- Display panel, with the monitor map and settings remembered per physical monitor.
- Power panel, with battery history. The charge limit goes through UPower and needs no new privilege.

**Agent**
- Default agent on a key, and the drop-down console on `Super + ~`.
- Agents panel: usage for the supported providers, and several logins per agent (call: kept, because the panel is built around accounts).
- Local models: **not in the first version** (section 3.4). The panel's local-model entries are hidden.
- Skills: `omarchy`, `omarchy-diagnose-crash`, `omarchy-make-plugin`, `omarchy-make-theme`, plus Tinkero's `host.md`. Decided: `omarchy-make-app` waits. It teaches building Qt apps as Arch packages; a Fedora version comes later.
- herdr and tmux, as today.
- Dictation through voxtype, with its recording bubble floating over the windows, smooth, as on Omarchy (decided). On GNOME today it lands as a small tile: GNOME does not offer the overlay layer the bubble is made for, so it becomes an ordinary window and Pop Shell tiles it. Hyprland has that layer, and voxtype picks its Quickshell bubble by itself when `qs` is installed.
- Call: voxtype comes from its own project's RPM (1.3.2 is on the laptop), which has the NVIDIA builds. Tinkero's older fork (1.0.1) is dropped, so it can never replace it.

**Rest of the shell**
- The screensaver (Diego, 2026-12-19): upstream's separate program `omarchy-screensaver`, drawing Tinkero's logo, from the menu and after idling.
- `Caps Lock` locks capitals, and compose sits on `Right Ctrl` (Diego, 2026-12-19). `Right Ctrl` no longer works as Ctrl.
- The rebuilt notifications, launcher and menu, clipboard, emoji picker, on-screen display, lock, idle, polkit dialog, wallpaper, theme switching, screenshots (with `omasnap`, which replaced `tensaku` in v4.6.1; findings, item 2) and recording, and the plugin system with `omarchy plugin add`, `clone` and `validate`.

### 3.2 Left out

Dock (and with it minimizing), titlebars, icon sets, video backgrounds (issue #95 asks for them as a later feature) and theme intros; language packs other than English; Elsewhen, weather, Tailscale, Dropbox, camera, Shure and speed-test panels; sharing models between machines; the DNS switcher; theme colours pushed into Chromium browsers; gaming, web apps, Omarchy's own apps, Secure Boot, boot splash, regions, kernels, snapshots, migrations and Omarchy's updater. Each can come back through section 6.

### 3.3 Default apps

Decided: Fedora's apps stay. Tinkero changes no default browser, mail app or file association. File manager is GNOME Files; browser and editor keys open the user's defaults. The master spec's `Recommends` on `imv` and `mpv` was never implemented in the spec file; its table row goes, with the `imv` icon and launcher.

### 3.4 The target laptop, and why local models wait

Target: Diego's Dell XPS 15 9520. i9-12900HK, 32 GB of RAM, Intel Iris Xe graphics on the `i915` driver, and an NVIDIA RTX 3050 Ti with 4 GB. It runs Fedora 43 today and is the daily machine. Diego reinstalls it with Fedora 45 before stage 5, outside this project.

Omarchy's model engine will not offer this laptop a text model:

- it skips every Intel GPU on the `i915` driver, as "too slow for the models to be worth it" (`agent_local.py`, `intel_gpus`);
- its smallest text model needs 15 GB of graphics memory on a separate card, and the NVIDIA card has 4.

So `omarchy-local-ai` is not packaged now. It comes back through section 6 when there is a machine that can run it. Two findings to keep for then: its model mounts need an SELinux relabel option, and it opens models only through the `pi` agent.

**Two graphics chips.** The desktop runs on the Intel one, as GNOME does on this laptop today: the built-in screen and every external port are wired to it. The NVIDIA card stays free for single programs; voxtype already uses it for dictation (about 2 GB), and that must keep working. Tinkero does not install or configure the NVIDIA driver (the host's RPM Fusion one stays), and its presence must not break the session or the external monitors. Stage 5 tests that on the laptop, because a VM cannot.

## 4. How the source is held

This is the main change, and a call.

**The chosen files live in this repository, under `desktop/`, and are edited directly.** The master spec said the upstream tree is never copied in. That rule served regular tag bumps, which no longer happen. With the files here, a change is a normal commit, and there are no patches to rebase, drop list, replacement scripts or string-substitution tables.

Rejected: keeping a download plus a keep list and patches. Every local change would still be a patch against a tree we no longer follow.

- **Import, then trim.** The first commit under `desktop/` holds the chosen files byte for byte from v4.6.1 (`9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c`). Fedora and branding changes follow as separate commits, so the difference from upstream stays readable.
- **`desktop/origin.tsv`** has one row per imported file: path here, upstream path, upstream tag, SHA-256 at import. Files Tinkero wrote have no row.
- **Names stay.** Commands keep `omarchy-*`, the tree installs to `/usr/share/omarchy`, and plugin ids are unchanged. Plugins, skills and later imports depend on them.
- **Branding** stays as decided: nothing on screen says Omarchy. The edits are made once, in the files.
- **Licence.** Omarchy is MIT; its licence text and attribution ship as today.

**Size.** 286 commands after stage 2, under a ceiling of 292 (findings, "The count"; the first estimate here was 223, from a text search that missed the menu and names built at run time).

**Cut points.** Some kept files call things we exclude. Each call is removed or replaced in the kept file, never satisfied by importing more. The known ones:

| Kept code calls | Becomes |
|---|---|
| `omarchy-provision-first-run`, `-next-boot`, `-owner` | `tinkero-provision --session` for the first; the others removed |
| `omarchy-pkg-*` | Tinkero's dnf and Flatpak versions with the name map, cut down to names still used |
| `omarchy-install-ai-cli` (pacman packages) | Tinkero's version through mise, as at 4.0.4. An agent mise cannot install is not offered |
| `omarchy-update`, `-update-available` | `tinkero-update`; no update indicator |
| `omarchy-theme-set-splash`, `omarchy-drive-automount`, region, Docker, passwordless sudo and login, browser prewarm | removed |
| `omarchy-setup-security-fingerprint*` | Tinkero's authselect version, in a terminal. The new full-screen panel is not imported |
| `omarchy-models` from the agents panel | not held; the panel's local-model entries are removed |
| `omarchy-launch-webapp` from the Wi-Fi sign-in | the default browser |
| `omarchy-dns` from the network panel | removed. About 25 places in the panel, keyboard movement included |
| `omarchy-network-speedtest` and `omarchy-region` from the network panel | removed |
| `omarchy-hibernation-encrypted`, `omarchy-hw-amd-gfx6-8` from `env.d` | removed |
| the Tailscale icon and Elsewhen's reordering helpers in the agents panel | icon removed, helpers copied into the plugin |
| `omarchy-theme-set-browser` from theme switching | removed; it writes a system-wide browser policy as root, which GNOME would see |
| `omarchy-launch-versions` from the app library | removed |
| `/etc/pam.d` writes in `omarchy-apply-lock` | Tinkero's `tinkero-pam-sync`, as today |

**Menu.** The menu file is trimmed by hand to rows that work, from 492 rows to 187, and edited like any other file. A row for a program or a device the machine lacks is hidden.

**Themes.** The bundled colour themes are kept. Wallpapers come from upstream's separate `omarchy-themes-backgrounds`, one commit pinned by checksum and fetched when the source package is built. Only pictures with a person's verdict in `branding/images.tsv` ship. Of its 101 pictures, 74 are kept, 20 flat wordmarks are drawn anew from Tinkero's, and 7 are deleted. The build refuses a picture nobody has looked at. A theme left with none gets a generated Tinkero wordmark.

## 5. Fedora 45 packages

Fedora 45 has Qt 6.12.1. Its Quickshell is too old, and it has no Hyprland, so Tinkero's COPR provides both.

| Package | Target | Note |
|---|---|---|
| Hyprland | 0.57.2 | upstream's current version, with the libraries it needs |
| Quickshell | commit `2b4501a282689792b62e94f3fb30d8f512324fe6` | Tinkero's PAM patch applies to it unchanged |
| omarchy-screensaver | 1.3.1 | new: the screensaver (Rust, MIT), built with Tinkero's logo |
| omasnap | 1.27.0 | new: what v4.6.1 takes screenshots with. `tensaku` is dropped |
| Others in `distro/fedora/specs/` | rebuilt for 45 | drop any the new set does not need, or that Fedora 45 now ships |

- **Upstream's extra patches.** Omarchy carries nine patches on Hyprland and three on Quickshell. None is carried: stage 0 ran the shell without any. One is added only when a chosen feature fails without it, with the reason in the spec file.
- **The load pragma.** `shell/shell.qml` starts with `//@ pragma OmarchyLoadPatch`, meant for upstream's patched Quickshell. Stock Quickshell warns and loads everything (findings, Q2). Stage 2 deletes the line.
- **Keyring.** Fedora 45 moved from `gnome-keyring` to `oo7`. Tinkero stops requiring `gnome-keyring`, which breaks `oo7` in GNOME too, and its session starts `oo7-daemon.service` (findings, item 1).
- **Licences.** `omarchy-themes-backgrounds` is MIT, but it does not say where its pictures come from, and four of the kept ones carry other artists' signatures. Diego accepted that risk on 2026-12-19, to be confirmed once more just before publishing.
- **What the package requires.** Every program that an offered feature needs is required, not recommended: the screen recorder, text recognition with its English data, ffmpeg, ImageMagick, the webcam tools, Perl's JSON module for the clipboard history, and `adw-gtk3-theme`, without which GTK 3 programs stay light in dark themes. Only `ddcutil` is recommended. This replaces the weak dependencies of the master spec's section 6. Optional apps (btop, LocalSend) stay guarded rows.
- **Version.** Call: Tinkero gets its own version, `45.0`, then `45.1` and so on: the Fedora release it targets, then a counter. It sorts above 4.0.4.
- **Pins.** As now, the RPM requires the exact Quickshell build and the matching Hyprland minor version. `upstream.lock` becomes `versions.lock`, with no Omarchy tag in it.
- **COPR.** Same project, new `fedora-45-x86_64` chroot. The build script and workflow select no chroot today, so adding one would send every build to both. Builds therefore name `fedora-45-x86_64` explicitly, and the packages are limited to it. The existing Fedora 44 builds are left alone and not rebuilt. Publishing still needs an approved issue.

**The cost that remains.** Quickshell uses private Qt interfaces, so a Qt minor update in Fedora can require a rebuild. That and Hyprland security fixes are the real upkeep.

## 6. Adding a feature later

1. Diego names the feature. It gets an issue saying what it is for.
2. `build/feature-scope <upstream-ref> <path>...` prints which files the feature needs that we lack, which of our files it would change, and which commands it calls that we excluded. It changes nothing. It is not written yet: until the first feature needs it, this step is done by hand.
3. The issue says what to import and where to cut. If that is far larger than the feature, the answer may be to write our own plugin.
4. Files are imported byte for byte in one commit, with their `origin.tsv` rows (`build/import-desktop`). Fedora changes follow.

**Fixes.** Nothing arrives by itself. `build/origin-diff <upstream-ref>` lists held files that changed upstream since import. It is run by hand, with one exception: a monthly CI job runs it for a short list of security-sensitive files (lock, polkit dialog, agent accounts, anything run through `pkexec`) and opens or updates one issue when they change. The job reports file names and commit links only; no fetched text reaches an agent (master spec, section 5).

## 7. What carries over

| Piece | Change |
|---|---|
| COPR scripts and workflow | explicit Fedora 45 chroot; the workflow's `fedora:44` container moves to 45 |
| `tinkero-provision` and hash-tracked seeding | new file list; the agent steps no longer call the removed `install/user/mise.sh` |
| GNOME protection (separate dconf database, units without `[Install]`) | applied to the new units |
| Lock PAM files, `tinkero-pam-sync`, fingerprint commands | retested against the new lock plugin; the PAM service names are unchanged |
| `host.md`, branding mark, icon font | kept |
| `gnome-keyring` requirement | dropped; a session unit wants `oo7-daemon.service`, and the GNOME comparison checks that a saved password reads back in both sessions |
| Behaviour of patches 0001 to 0014 | remade as direct edits. The stage 2 plan lists all fourteen by name, each carried or dropped with a reason |
| `CLAUDE.md`, `docs/guides/workflow.md` | rewritten where they describe the removed machinery |
| `install.sh` | pins Fedora 45 |
| `build/assemble` | becomes a plain install step |
| `patches/`, `build/drop.list`, `distro/fedora/replacements*`, `menu/overrides.jsonc`, `branding/strings.tsv` and their tools | removed once `desktop/` replaces them |

**Security rules are unchanged:** no SELinux policy, no sudoers, polkit or setuid additions, no fetched text to an agent. Omarchy's passwordless "curated" installs are therefore not used.

**Checks:**
- *No Arch tools*, *name map*, *single copy*, *session units* and *branding* stay, pointed at `desktop/`. The Arch allowlist starts again from the new set and then only shrinks.
- *Dropped references* becomes *missing references*: a held file may not call a command that exists at v4.6.1 and is not held. A checked-in list of v4.6.1's command names makes this precise.
- *Branding* also covers the English text files in `default/i18n/en`, where upstream now keeps most on-screen strings. The other languages are not imported.
- New: every `origin.tsv` row names an existing file.

## 8. Stages

Each stage gets its own plan, written when the one before it is done.

| Stage | Delivers | Done when |
|---|---|---|
| **0. Spike** | Throwaway, in a Fedora 45 VM with local builds: Hyprland 0.57.2, Quickshell, and a roughly trimmed shell | The session starts from GDM; bar, network and display panels work; the lock takes a password under SELinux enforcing; and the shell's need for upstream's Quickshell and Hyprland patches is known. Findings are written down. If the shell needs far more of Omarchy than section 4 expects, stop and come back to this design |
| **1. Packages** | The set builds for Fedora 45 in COPR | `dnf install --assumeno` resolves on a clean Fedora 45 |
| **2. Desktop** | `desktop/`, trimmed and branded, with the checks | Checks pass on the real tree; the RPM builds in CI |
| **3. Session** | Provisioning, GNOME protection, lock, `install.sh` | The VM check passes, GNOME comparison included |
| **4. Agent** | Agents, accounts, console | Agent acceptance below passes |
| **5. Laptop** | Tinkero is installed on the XPS once Diego has put a clean Fedora 45 Workstation on it, and used for two weeks with GNOME still there to fall back to. Backing up, reinstalling and migrating the laptop are Diego's own work and not part of this project; the NVIDIA driver and voxtype are expected to be there already | Desktop acceptance below passes; the problems found are fixed or filed |
| **6. Upkeep** | Qt and Fedora watch, the monthly fix report, the release archive for rollback, a small `tinkero-status` | A Qt change is reported before a user meets it |

Stage 0 is first because it tests the riskiest assumption cheaply. Stage 6 is last because upkeep tools are worth building only for something in daily use. During stage 5 Qt updates are watched by hand.

### Acceptance, on the laptop

- **Tiling:** two external monitors, each with its own workspaces; unplug and replug restores resolution, scale and position.
- **Panels:** join Wi-Fi, pair a Bluetooth device, switch audio output and change a display setting, all without a terminal.
- **Agent:** the console opens the default agent; asked in plain words, the agent builds a bar widget that appears; a package install it requests goes through the polkit dialog and dnf.
- **Two graphics chips:** the session and both external monitors work with the NVIDIA driver installed, and after suspend and resume; dictation still runs on the NVIDIA card; `switcherooctl launch blender` runs Blender on it.
- **GNOME:** the master spec's GNOME comparison passes.
- **Nothing dead:** every menu row and keybinding does something, and nothing on screen says Omarchy.

## 9. Existing issues

Once this is approved, and only with Diego's go-ahead:

| Issue | Outcome |
|---|---|
| #76 flatpak test bug | Fix first. The tests run on a machine where it installs Signal |
| #69 Fedora 45 | Closed, replaced by stage 1 |
| #67 bump, #68 weekly workflow, #63 bump procedure | Closed; section 6 replaces them |
| #60, #61 `tinkero-status` | Closed; a smaller version returns in stage 6 |
| #62, #66 release archive | Closed; rewritten for stage 6 |
| #64, #65 VM smoke test | Kept, retargeted to Fedora 45 after stage 3 |
| #59 laptop check | Becomes stage 5, on the XPS instead of a spare laptop |
| #53 first-login prompt | Rechecked in stage 3 |

## 10. Risks

| Risk | Response |
|---|---|
| The shell is more tangled than a text search shows | Stage 0 runs it before anything is committed |
| A security fix upstream goes unnoticed | The monthly report in section 6 |
| Drift makes later imports hard | Expected; step 3 of section 6 allows "write our own" |
| Fedora moves Qt and the shell stops | Exact RPM pins hold the update back; stage 6 adds the watch |
| The laptop is the daily machine | Everything before stage 5 happens in a VM. Stage 5 starts only after the GNOME comparison passes |
| The NVIDIA chip upsets Hyprland | First tested in stage 5; the host guide documents the workaround, or the session is pinned to the Intel chip |

The master spec's budget (four hours a month for the packager) and its exit rule still apply. They were a proposal; approving this design confirms them.

## 11. Left to the builder

The exact file list and how menu rows are grouped; the form of the trimmed CI; how the stage 0 VM is built; which mise sources serve which agents; and the replacement tests for the removed machinery.

## 12. Review

Reviewed on 2026-12-18 by an independent agent against the repository and the v4.6.1 tree. It raised ten problems and six questions. All ten problems are addressed above, after checking its suspicions at the source: the pragma is a warning on stock Quickshell and not a refusal to start, and the extra projects are MIT. Its two open questions were then settled with Diego: the laptop is the XPS 15 9520, which moved local models out of the first version, and the make-an-app skill waits.
