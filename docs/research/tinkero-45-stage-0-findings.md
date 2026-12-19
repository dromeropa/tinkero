# Tinkero 45, stage 0: findings

**Date:** 2026-12-19. **Plan:** `docs/superpowers/plans/2026-12-18-tinkero-45-stage-0-spike.md`.
**Result: go.** None of the stop conditions was met. One check missed its limit (the shell's recovery time), one panel could not be tested in a VM (power), and the command count is close to its limit (292 of 300). An independent review on the same day corrected this document.

Everything here was measured in one Fedora 45 Workstation VM (4 virtual CPUs, 8 GB, virtio graphics, SELinux enforcing, Secure Boot on) with RPMs built locally in `fedora:45` containers. Nothing was published during this stage. A VM says nothing about the NVIDIA card, real monitors, Wi-Fi, Bluetooth or suspend; those wait for stage 5.

## Questions

| | Question | Result | Evidence |
|---|---|---|---|
| Q1 | Does the session start from GDM? | **Pass.** First attempt; `hyprctl configerrors` is empty | `q1-desktop.png`, `q1.txt` |
| Q2 | Does the shell load on an unpatched Quickshell? | **Pass.** It warns about the unknown `OmarchyLoadPatch` pragma and loads. The agents panel failed at first because it borrowed files from the Tailscale panel, and loads since that was cut. The remaining warnings are cosmetic or about missing hardware. 233 key bindings | `q2.txt` (first run), `q2-final.txt` |
| Q3 | Do the panels open? | **Pass** for network, Bluetooth (empty: no adapter), audio, displays, agents and clock. **Not answered** for power, which hides without a battery | `q3-all.png`, `q3.txt` |
| Q4 | Several monitors? | **Pass**, with a virtual second output. Each monitor has its own ten workspaces. A scale of 1.25 was saved, the output removed and added again: scale, position, workspace and the window on it all came back | `q4.txt` |
| Q5 | Does the lock take a password under SELinux enforcing? | **Pass.** Fresh boot: wrong password refused and counted, right one accepted, count cleared, no SELinux denials | `q5-all.png`, `q5.txt` |
| Q6 | Does the dictation bubble float? | **Pass.** It is an overlay layer named `voxtype-osd`; no window moved or changed size. Synthetic speech was typed into the focused terminal | `q6/mid.png`, `q6-frames.png`, `q6.txt` |
| Q7 | Does the console drop down on `Super + ~`? | **Pass.** It drops over the current workspace and goes away again. On first use, with no default agent set, it offers the agent picker; a window moved into it sits in the centred panel. Not tested with a real agent: none was installed | `q7.png`, `q7-window.png`, `q7.txt` |
| Q8 | What does it call that we do not hold? | **292 commands, against a limit of 300.** See "The count" | `q8.txt`, `needed.txt`, `excluded.txt` |

Evidence files are in `~/scratch/tinkero-stage0/evidence/` on the machine that ran the spike. They are not in the repository.

**On the bubble being smooth** (Diego left this call to the spike): yes. In 51 frames it appears, follows the speech and turns into a spinner without a jump, a flash or a resize. This was judged from stills at roughly 8 frames a second in a VM without a real graphics card, so it shows that the behaviour is right and not how it feels. Diego looks at it again in stage 5.

## The five extra checks

| Check | Result |
|---|---|
| Lock after being left idle | **Pass.** Locked by itself at 300 s, the configured value, with the display off; the password opened it |
| GNOME login after a Tinkero session | **Pass.** No `omarchy`, `quickshell`, `hypr` or `voxtype` process, no environment variable left behind, GNOME's theme and fonts unchanged. One exception, and it is ours: Tinkero's `uwsm` package enabled `fumon.service`, a unit failure monitor, in GNOME too. Stage 1 builds uwsm without it |
| Shell crashes, bar back within 10 s | **Missed:** 14.8 s and 11.8 s. It does come back by itself every time. In the timed run 7.2 s went to Fedora writing the crash report, during which the old process still exists, and 4.6 s to the shell starting |
| Login with no network | **Pass.** Bar up as usual, network panel opens and shows the state |
| Dictation bubble over a full-screen window | **Pass** |

Speech dictated while the screen is locked is typed into the password field, as dots, with no bubble to be seen. The dictation keys do not work on the lock screen, so this only happens when the screen locks in the middle of a dictation. Nothing is revealed or submitted. Stage 3 stops a running dictation when the screen locks.

## Patches from upstream

**None was needed for anything tried here**, on Hyprland or Quickshell. The design noted that `Bar.qml` expects one of the Hyprland patches; the bar works without it. Tinkero's own PAM patch on Quickshell stays. The pragma line can be deleted from `shell.qml` in stage 2, which removes the warning.

## Found along the way

1. **Fedora 45 has a new keyring, and Tinkero's package breaks it.** Fedora replaced `gnome-keyring` with `oo7`. `tinkero.spec.in` still requires `gnome-keyring`; installing it takes over the secrets service on the bus, and Fedora's `oo7-daemon` then fails in GNOME as well. This breaks the rule that GNOME must not change. Two changes fix it, and both were tested: drop the requirement, and have our session start `oo7-daemon.service`, which GNOME does through its own target. With both, a password saved in GNOME reads back in Tinkero and the other way round.
2. **Screenshots moved to a new tool.** v4.6.1 calls `omasnap` (MIT, C++ and Qt 6) and never calls `tensaku`. A package was written for it and works. It replaces `tensaku`.
3. **Text search undercounts commands.** The design's estimate of 223 is too low. Names built at run time do not show up: 23 `omarchy-agent-usage-*`, the plugin commands, the dictation ones. See "The count".
4. **Replacing files under a running session reloads Hyprland at once**, and a half-replaced tree shows Hyprland's emergency banner. RPM replaces files one by one, so an upgrade while logged in can show it briefly. Stage 3 needs to look at this.
5. **Installing an agent from the panel fails**, as expected: it uses pacman packages. The design already replaces it with mise.

6. **A theme switch takes 8.5 s** in the VM, and two agents icons (`more-providers.svg`, `more-subscriptions.svg`) are missing upstream as well.

## The count

The spike ran with 280 of upstream's commands held, but that list was made without following the menu's actions. Counted again with the menu:

| | Commands |
|---|---|
| Held in the spike, less those the cut points remove | 272 |
| With everything the 191 menu rows left after the design's exclusions call | 318 |
| Less 26 that belong to something the design leaves out: dock, icon sets, games, web apps, OpenClaw, Apple and ARM hardware, local models, language packs, weather, the Omarchy manual and Discord, theme intros, update channels | **292** |

So the shell does not need far more of Omarchy than the design expects, but the margin is 8. The 292 still include rows Diego never asked for (git setup, host name, crash capture, QR capture) and 21 usage readers for agent providers. Stage 2 trims from there; it should not grow.

## Cut points

Calls that reached a stand-in, and what becomes of them. The exception is `omarchy-toggle-idle`, behind the menu's Stay Awake row, which is imported.

| Called by | Command | Becomes |
|---|---|---|
| Menu row conditions | `omarchy-region*`, `-hw-x86`, `-hw-dell-xps-haptic-touchpad`, `-hw-touch*`, `-hw-hybrid-gpu`, `-hw-webcam`, `-hw-fingerprint`, `-kernel`, `-boot-backend`, `-sudo-*`, `-setup-security-passwordless-login`, `-theme-extras`, `-icons-extras`, `-sleep-disabled` | goes with the rows when the menu is trimmed. `-hw-touchpad`, `-hw-touchscreen` and `-hw-fingerprint` are held if their rows stay |
| Network panel | `omarchy-region`, `omarchy-network-speedtest` | removed |
| Network panel | `omarchy-dns`, held for the spike | removed. It is threaded through about 25 places, keyboard movement included, so this is the largest single edit |
| Agents panel | a Tailscale icon, and list reordering helpers from Elsewhen | icon removed; the helpers copied into the agents plugin |
| `env.d` | `omarchy-hibernation-encrypted`, `omarchy-hw-amd-gfx6-8` | removed |
| Autostart | `omarchy-drive-automount`, `omarchy-provision-next-boot` | removed |
| `omarchy-theme-set` | `omarchy-theme-set-splash` (stand-in), `omarchy-theme-set-browser` (held, and fails) | removed; today a theme change shows "Theme not applied everywhere" because of them |
| `omarchy-install-ai-cli` | `omarchy-pkg-add-curated` | Tinkero's version through mise |

## Package changes for stage 1

The changes were made in a scratch copy of `distro/fedora/specs/`, and the fifteen packages the session needs were built from it. hyprpicker, hyprsunset, herdr, gpu-screen-recorder and hyprland-preview-share-picker were not built on Fedora 45 in the spike; mise and the Nerd Font came from the Fedora 44 COPR. Stage 1 builds all of them.

| Package | From | To | Other changes |
|---|---|---|---|
| hyprland-protocols | 0.7.0 | 0.8.0 | builds with cmake, not meson |
| hyprutils | 0.14.0 | 0.14.5 | |
| hyprgraphics | 0.5.1 | 0.8.0 | needs `giflib-devel` |
| hyprcursor | 0.1.13 | 0.1.14 | |
| aquamarine | 0.14.0 | 0.16.0 | |
| hyprtoolkit | 0.5.4 | 0.8.0 | needs `pkgconfig(absl_flat_hash_map)` |
| hyprland | 0.56.2 | 0.57.2 | needs `pkgconfig(libcanberra)` and `pkgconfig(hyprland-protocols) >= 0.8.0`; `hyprland-session.target` moves to the user unit directory and belongs to the no-session package |
| xdg-desktop-portal-hyprland | 1.4.1 | 1.5.0 | share picker uses hyprtoolkit: drop `Qt6Widgets` and the `qt6-qtwayland` requirement |
| quickshell | `28771c7` | `2b4501a` | its distributor text still names Omedora's COPR |
| omasnap | none | 1.27.0 | new |
| tensaku, voxtype | | | dropped |

glaze, hyprwayland-scanner, hyprlang, hyprwire, hyprland-guiutils and uwsm built unchanged; uwsm then lost fumon. Every other Fedora package `tinkero.spec.in` requires exists in Fedora 45.

## Stage 1: the packages, built and installed

Added 2026-12-19, after the set above was committed to `distro/fedora/specs/`. Local builds then; the set has since been published in the COPR `dromero/tinkero`.

- All 23 packages build on Fedora 45 from the committed specs, by an ordinary user and without network, as COPR does. omasnap's own test suite passes during its build.
- On a clean Fedora 45 Workstation they install together: 40 packages added, none removed, `gnome-keyring` not pulled in, no missing library, no user unit enabled. Four of the 40 are `fc44` builds, all Fedora's own packages that Fedora has not rebuilt. Our versions win over Fedora's older ones without any repository priority.
- `hyprwayland-scanner` and `glaze` produce only `-devel` packages.
- The stage 0 desktop was moved to these builds and logged in after a reboot: shell, panels, lock with a wrong and a right password, screenshot, and a password saved in GNOME all work, with no SELinux denial. Hyprland runs on Fedora's Lua. A real screen-share request opens the share picker with its preview; the stream itself was not followed to the end.
- Every program starts, omasnap only inside a graphical session: over SSH it aborts for want of a display, as Qt programs do. `rpm -V` reports one difference, the capability gpu-screen-recorder's install script gives `gsr-kms-server`. The spec has always worked that way.
- gpu-screen-recorder starts but refuses the VM's graphics card, so recording is untested.
- Fedora 45's `rpm` refuses unsigned packages, so a local build installs through `dnf`, not `rpm -U`. COPR signs its packages.
- The earlier spike VM kept a dangling `graphical-session.target.wants/fumon.service` link after moving to the new uwsm. It does nothing, and a clean install never has it.

## For stage 5 to test on the laptop
- Screen recording, and sharing a screen in a real call.

- The power panel, with a real battery. The VM could not load a fake one.
- Wi-Fi, Bluetooth, two real monitors through a dock, suspend and resume, and the NVIDIA card.
- How smooth the bubble feels, with the laptop's own voxtype on the NVIDIA card.
- The shell's recovery time. If it is still above 10 s, stop writing crash reports for the shell.
- The keyring with a browser signed in under both sessions.

## Recommendation

Go on to stage 1. The riskiest assumption, that a trimmed Omarchy shell runs on Fedora 45 with stock Hyprland and Quickshell, holds. The keyring fix is the one thing that must not be forgotten.
