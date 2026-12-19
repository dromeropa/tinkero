# Tinkero 45, stage 2: the check in a VM

**Date:** 2026-12-19 and 20. **Plan:** `docs/superpowers/plans/2026-12-19-tinkero-45-stage-2-desktop.md`, Task 8.
**Result: the desktop works from its package.** Nine faults were found. All are fixed and were checked again in the VM. What belongs to stage 3 and to the laptop is listed at the end.

## What was tested

- A Fedora 45 Workstation VM: 4 virtual CPUs, 8 GB, virtio graphics, 1280x800, UEFI, SELinux enforcing, kernel 7.3.9. No battery, no Wi-Fi, no Bluetooth, no video encoder.
- `tinkero-45.0-1` built in a `fedora:45` container from the branch `task/45-vm-check`, and rebuilt and reinstalled after the fixes, the last time at `6f03d56`. `omarchy-screensaver-1.3.1-1` was a local build too.
- From the COPR `dromero/tinkero`: hyprland 0.57.2-1, quickshell 0.3.2^7.git2b4501a-1, xdg-desktop-portal-hyprland 1.5.0-1, omasnap 1.27.0-1, uwsm 0.26.5-2, herdr 0.8.0^13.git0766aa5-1, mise 2026.9.5-1.
- The VM is a clone of an earlier checkpoint, which held the stage 1 packages from the COPR. Those two transactions were undone with `dnf history undo`, and the files they had left in the home were removed, before GNOME's settings were recorded and Tinkero was installed.
- Installed with one `dnf install` of the two local files, then `tinkero-provision --yes`, then a login through GDM. No file was placed by hand.
- Keys were pressed as a keyboard would (from outside the VM) and rows were opened through the menu. Pictures were taken inside the session and looked at. GDM and GNOME cannot be photographed in this VM, so those were checked by their processes and settings.
- For the panels, the pickers, the look of a theme, the dictation bubble and most menu rows and keys, the only evidence is such a picture or what was seen to happen: no test repeats them.

## Results

| Check | Result |
|---|---|
| Install, `tinkero-provision --yes` | Pass: exit 0, nothing in the way |
| Session starts from GDM, `hyprctl configerrors` | Pass, empty, no failed unit |
| Shell log: missing file, type or command | Pass: no type, command or file is missing, apart from four agent icons. All that remains is under "The shell's log" |
| Panels: network, display, audio, Bluetooth, agents, calendar | Pass: open by key, close with `Esc`. Bluetooth says there is no adapter |
| Power panel | Not shown without a battery: laptop |
| Network panel by keyboard alone | Pass, on a simulated Wi-Fi network: choose, connect, disconnect, Wi-Fi off |
| Menu rows | See below |
| Keys | See below |
| Theme changed (six themes) | Pass; GTK 3, GTK 4, the bar and the wallpaper follow |
| Theme, wallpaper, font and keyboard layout pickers | Pass. A second layout types, switches with `Super + I` and goes away again |
| Screenshot, text from the screen, colour picker | Pass: saved, copied, in the clipboard history |
| Screen recording | The VM has no usable graphics driver for it. It fails with a notice, as it should: laptop |
| `omarchy agent look plugin` | Pass: draws the clock widget |
| Lock: wrong, then right password | Pass; the wrong one is counted and the count cleared |
| Lock after idling, password typed without touching the mouse | Pass |
| Lock after suspend | Locked on waking, and the password opens it. The picture stays black, because the VM's graphics driver loses its memory (`virtio_gpu` errors): look at it on the laptop |
| Screensaver from the menu and after idling | Pass: animates Tinkero's logo, ends on a key, gives way to the lock; its toggle turns it off |
| Screensaver killed while it shows, window open | Failed, fixed: the lock now comes on time |
| Two windows opened 0.7 s apart with nobody there, after the screensaver was killed | Pass: both took the keyboard, and the lock came at 60 s |
| Password prompt (polkit): right, wrong, cancelled | Pass: runs, says "Wrong" and asks again, "Request dismissed" |
| Dictation bubble | Pass, with voxtype 1.3.2: floats over tiled and full-screen windows, no window moves |
| Agent install, network off | Pass: the terminal says what failed and why |
| Agent install, network on | Pass: Claude Code, starts in a terminal. Nobody was signed in. A second install says it is there already |
| Caps Lock, Right Ctrl | Pass: capitals, and Right Ctrl, `'`, `e` gives `é` |
| Two screens (the second one virtual) | Pass: bar and wallpaper on both, windows and workspaces move in all directions, the lock covers both |
| Password saved in GNOME read in Tinkero, and the other way round | Pass |
| "Omarchy" on screen | Only in the About screen's "built on Omarchy" |
| `ausearch -m AVC -ts boot` | Nothing, in every boot |
| Log out | Pass: no process and no variable left behind |
| GNOME afterwards | Its settings are as before, apart from GNOME Software's own. Files in the shared home differ: stage 3 list |
| Suspend, restart, firmware setup, shut down | Work. Leaving took a minute, fixed |

The idle timers were shortened to 20 and 60 seconds for these checks with `idle` in `~/.config/omarchy/shell.json`, which is a supported setting, and put back.

### The shell's log

None of these lines had an effect that could be seen. None is a one-line fix in our files, so they stay.

| Line | From |
|---|---|
| Four missing agent icons (amp, crush, omp, pi) | Those agents show a glyph instead |
| "Cannot open" the old wallpaper | Asked for once more while the theme changes |
| Two binding loops, `placements` and `layout` | `plugins/notifications/Service.qml`, while notifications are laid out |
| 20 times "depends on non-bindable properties: `WlSessionLockSurface::contentItem`" | `plugins/lock/Service.qml`, a property of Quickshell's that does not tell of changes |
| `Qt.atob(string)` is deprecated | `shell.qml` and `Commons/Util.qml`, for theme colours. The replacement takes and gives arrays, so each call needs a conversion both ways |
| BlueZ, the portal's "Could not register app ID", closed sockets | No Bluetooth in the VM, and services that start or stop beside the shell |

### Menu rows

187 rows: 136 are shown in this VM and 51 are hidden because the program or device is missing.

| Rows | Result |
|---|---|
| Appearance, all | Pass; the choice made is the one ticked |
| Trigger > Capture, Reminder, Toggle, Emoji, Clipboard, Transcode | Pass, Transcode after a fix |
| Trigger > Hardware and Share, Setup > Security, Remove > Security, Setup > Default > Editor | Say "Nothing here yet": no such device, no LocalSend, no editor from the list |
| Setup: default browser and terminal, plugins, configuration files, keyboard, input | Pass |
| Install > AI | Claude Code installed. The other twelve were installed for real in a container in Task 3 |
| Update > Packages | Pass: Fedora's own update, which asks first; answered no |
| Update > Config, Process, Hardware | Pass |
| Learn, About, Apps | Pass |
| System, all | Pass. "Reboot to BIOS" is the alternative of Reboot and reaches the firmware's menu |

### Keys

All 217 bindings of the keybindings list were gone through.

| Keys | Result |
|---|---|
| Windows, focus, groups, workspaces 1 to 10, scratchpad, layouts, gaps, zoom, scaling | Pass |
| Mouse: move, resize, scroll through workspaces and groups | Pass |
| Moving windows and workspaces between screens | Pass |
| Terminal, browser, private window, Files, editor, tmux, herdr, console, agent | Pass. The editor is `vi` until one is chosen |
| Menus, notifications, reminders, time, universal copy and paste | Pass |
| Volume, mute, microphone, output, play | Pass |
| Transparency, clipboard history, battery, transcode | Pass after fixes |
| Brightness, keyboard light, touchpad, laptop screen, eject | No such hardware. The laptop screen keys say so, the others stay silent: laptop |
| Webcam overlay size | No webcam: laptop |
| Dictation, Share | Bound only when voxtype or LocalSend is installed. Dictation passes, Share was not tried |

## What failed, and its fix

| Found | Cause | Fix |
|---|---|---|
| Clipboard history always empty | Fedora packs Perl's JSON module on its own and nothing required it | `Requires: perl(JSON::PP)` |
| Transcode does nothing without pictures or videos | It ended without a word | It says so |
| The battery key shows an empty notice without a battery | No check | "No battery found" |
| `Super + Backspace` does nothing while windows are opaque | The opaque rule also held the windows made transparent by that key | One more rule |
| GTK 3 programs stay light in dark themes | Fedora 45 has no `Adwaita-dark` | `adw-gtk3-theme` is required, and its name set in the session's own settings |
| A crashed screensaver puts the lock off, for ever if it keeps crashing. So did any window opening while nobody was there | When a window gets the keyboard, fcitx5's virtual keyboard sends it the modifiers, and Hyprland counts those as input | The idle service judges what follows a change of focus only once it has settled, 1.5 s after the last one and at most 6.5 s after the first. Accepted limit: one key or click that moves the focus, with nothing after it, does not count as coming back |
| Restarting or shutting down from Tinkero waits a minute | uwsm starts our clean-up unit, `tinkero-session-end`, as a job that cannot be cancelled. A shutdown would have had to cancel it, so the user manager refused to exit and was killed | The unit has no default dependencies and sits in the root slice, as GNOME's unit for the same purpose |
| An error in the shell's log when it closes with the agent setup open | The field outlived its panel | A check |
| A theme colour with a slash broke the drawn wallpaper, and four texts were wrong | Left over from Task 6 | Fixed |

Each has a test, apart from the closing error.

## For stage 3

1. **Files GNOME sees too**, in the shared home. Provisioning and the menu write them:
   - `~/.local/share/applications`: Terminal, Browser, Agent, Herdr, Activity Monitor and each installed agent show up in GNOME's app list;
   - `~/.config/xdg-terminals.list` makes foot the terminal, in GNOME as well;
   - choosing a default browser or editor writes `~/.config/mimeapps.list`;
   - `~/.config/gtk-4.0/gtk.css`: the glassy look would reach GNOME's programs (empty otherwise);
   - settings of git, starship, btop, alacritty, kitty and others, `~/.XCompose` and `~/Work`.
2. GDM offers Hyprland's own bare session beside Tinkero (`hyprland.desktop`).
3. The installer still accepts only Fedora 44, and `tinkero` is not in `build-order.txt`.
4. A dictation that runs when the screen locks types into the password field (stage 0). Stop it on lock.
5. The first login after an install, issue #53. It did not show here.
6. The editor key opens `vi` although the design says the user's default editor.
7. Updating the package while logged in works for the same version. An update to a newer one was not tried.

## For the laptop

Power panel and battery keys, brightness and keyboard light, touchpad and touchscreen, the lid, real Wi-Fi and Bluetooth, two real screens, the picture after suspend, the NVIDIA card, fingerprint, webcam, screen recording and sharing, sending files with LocalSend, how smooth the animations and the transparency are.
