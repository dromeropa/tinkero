# Tinkero 45, stage 3: the check in a clean VM

**Date:** 2026-12-20. **Plan:** `docs/superpowers/plans/2026-12-20-tinkero-45-stage-3-session.md`, Task 5.
**Result: it passes in the VM, with the faults below fixed. Five things are left as they are, and some can only be checked on the laptop.**

## What was tested

- A new Fedora 45 Workstation VM that had never seen Tinkero, with all updates: 1280x800, virtio graphics, UEFI, SELinux enforcing, kernel 7.3.9, GNOME Shell 51.2. No battery, no Wi-Fi, no Bluetooth.
- The first user had settings of their own: dark style, orange accent, seconds in the clock, larger text, two keyboard layouts, GNOME Web as the browser, a chosen terminal, a saved password, a `gtk.css`, a `.bashrc` with an alias, and lingering (their services go on after they log out).
- A second user had a file of their own in nearly every place Tinkero writes to, 40 of them where Tinkero has a default.
- `tinkero`, `omarchy-screensaver` and `gpu-screen-recorder` came from a repository inside the VM, built from this branch. Everything else came from the COPR and Fedora, as it will for a stranger.
- `install.sh` was started in GNOME's terminal and its questions were answered with the keyboard, from outside the VM. Login screen, GNOME and Tinkero were all photographed.

**The final packages.** `tinkero-45.0-1.fc45.noarch.rpm`, sha256 `5100ba5c80d9aaef302ffe294387102ae7a984553a457456daf3410217926226`, built from commit `c4dc66f`. After that commit only `docs/` changed. The recorder (sha256 `093a2c01cd51...`) and the screensaver (`b78756a652ca...`) were built earlier on this branch, and their specs have not changed since.

With exactly these packages and a clean VM, these were done again after the last fix: the installation, the comparison after a logout and after a power cut, the lock and dictation rounds, and the removal. The other lines were checked with earlier builds of the same day. What changed after those is a file called `Work`, what `--remove` does and says, one folder in the package and the README; nothing of the session, the shell or the lock. `./dev check` and `./dev gates` pass on that commit.

An earlier build had been meant to be the final one and had passed all of this in the VM. The gates then refused it, because `--remove` printed a folder called `Omarchy`.

## The GNOME comparison

Before Tinkero was installed, GNOME was recorded three times: at first, after logging out and in, and after a restart. That shows what GNOME changes by itself. Recorded were: the settings database; the default browser, mail, editor and terminal; the list of programs; every file in the home folder and in `/etc`; the variables, services and processes of the session; sound and the power profile.

Tinkero was then used with two themes, a larger text size, the glassy look, Firefox, foot and Helix as defaults, the power profile `performance`, and Claude Code installed from the menu (nobody signed in). After each end GNOME was the next login.

| How the Tinkero session ended | GNOME afterwards |
|---|---|
| Installed, Tinkero never started | Pass. New: seven programs in the list (below), the files Tinkero set up, and one line in `.bashrc` |
| Log out, in the menu | Pass. A leftover variable, `_`, was found and fixed |
| `loginctl terminate-session` | Pass with one exception, now in the README: the power profile stays at `performance` |
| Hyprland killed | Pass, the power profile is back too |
| Restart, in the menu | **Failed, fixed, passes.** The glassy look's lines stayed in `gtk.css`, with an empty file beside it |
| Shut down, in the menu | **Failed, fixed, passes.** The same fault |
| Power cut off | Pass with two exceptions, both in the README: the power profile stays, and the line of the glassy look stays in `gtk.css`. It does nothing there, because the file it names exists only in a Tinkero session |

In every case GNOME's settings, default programs, sound, variables, services and processes were as before. What differs in the home folder is on the README's list "What Tinkero shares with GNOME".

- **New in GNOME's list of programs:** Fcitx 5 Configuration, Keyboard layout viewer, Foot, Foot Server, Foot Client, Screenshot (Omasnap), uuctl. They belong to packages Tinkero needs. This was not in the README, and is now.
- **Programs used in both** keep their own files. GNOME Web opened maximized after it had been so in Tinkero, because it remembers its window itself. The README says this now.
- In `/etc` there are, besides Tinkero's own files, four from packages it needs: Fcitx (two), foot and i2c-tools.

## The other lines

| Check | Result |
|---|---|
| The installer, questions by hand | Pass, 107 packages. Two things fixed: its plan was wider than a terminal, and the README did not mention dnf's question about the repository's key |
| The installer without a network | Pass: stops, nothing changed |
| The installer again on a finished machine | Pass: no file has other content, apart from logs |
| The login screen | Pass: GNOME, GNOME Classic (Fedora's own, there before) and Tinkero. No bare Hyprland |
| "No" to the installer's question about the settings, then a Tinkero login | Pass: Tinkero starts complete, `.bashrc` untouched |
| A new user whom nobody set up | Pass: Tinkero starts complete |
| A Tinkero login after `tinkero-provision --remove` | Pass: set up again |
| A user stuck with the file Hyprland generates | Pass: first seen as it was (Hyprland's own welcome window, no bar), then Tinkero at the next login, with a copy of the old file |
| The second user, whose `hyprland.lua` loads Tinkero | Pass: the desktop works. All 40 files kept and reported. Found: a file called `Work` made setting up start over at every login (fixed), and three theme files with Tinkero's own name are replaced (README) |
| The same user with a `hyprland.lua` that does not load Tinkero | As designed: they get Hyprland with their own settings, without Tinkero's bar, menu and lock. `tinkero-provision` says so in a terminal and names the command that changes it, and the journal says it at each login. Nothing on the screen tells them by itself |
| A password saved in one desktop, read in the other | Pass, both ways |
| The lock: wrong and right passwords | Pass: three wrong ones are counted and the right one opens and clears them; after ten the right one is refused, and accepted again after two minutes (tried at 8 and at 147 seconds). Also with `with-faillock` switched on in authselect, where one wrong password counts once. A second user's wrong passwords count after `tinkero-pam-sync --tally` |
| Dictation with voxtype 1.3.2 while the screen locks | Pass: recording, transcribing and typing, each locked by key and as before sleep, and recording while locked by idling. Nothing reached the password field, and the password was accepted at the first try every time. While it types, a few more words can still land in the window that was open, until the lock covers the screen |
| A dictation started just after the lock was asked for | Pass: dropped |
| Suspend from the menu | Locked 0.6 s before sleeping, and the password opened it. The picture stays black in this VM (its graphics driver loses its memory), so that part is for the laptop |
| Recover: the laptop's screen turned off, then no other screen at the next login | Pass, with a made-up laptop screen: the choice is taken back and the picture is there |
| Hyprland crashes | Pass: it starts once in its safe mode, as the README says, and `Super` + `M` leaves it |
| Update 45.0-1 to 45.0-2 with `tinkero-update`, logged in | Pass: lock and unlock before logging out; the next login sets up 45.0-2. A default the user had not touched was updated, one they had changed was kept and reported |
| Keys, menu and panels: terminal, menu, programs, browser, editor, files, themes, system, About, network, display, sound, clipboard, screenshot | Pass |
| The README's commands that turn the agents panel off | Pass |
| Removal | Pass, by the README's steps: both users ran `--remove`, then dnf took away 107 packages. GNOME is as before the installation, the login screen offers GNOME and GNOME Classic, `/etc` holds nothing of Tinkero and its repository. What stays in the home folder is what the command and the README say, and empty folders |
| SELinux: `ausearch -m AVC -ts boot` | Nothing, in every boot it was asked in |

## What was found and fixed

| What a person would have seen | Fix |
|---|---|
| After Restart or Shut down, lines of Tinkero in `~/.config/gtk-4.0/gtk.css` and an empty file beside it | The service that holds a shutdown back for the power profile now takes those lines out as well |
| The variable `_` in GNOME's session | Not passed on any more |
| The installer's plan broke in the middle of its lines | Written for 80 columns |
| A file called `Work` in the home folder: setting up never finished | It is left alone, and setting up goes on |
| Removal did not say that Omasnap keeps copies of the last screenshots | It does, and the README says where |
| `--remove` printed a folder called `Omarchy`, the name upstream's program gives it | It names the screenshots and points to the README |
| Removal left a link of btop's and an empty folder `/usr/share/licenses/tinkero` | Both go |

The findings of the final review were fixed before this: a first login without setting up got bare Hyprland, gpu-screen-recorder brought a kernel option for NVIDIA cards, and some smaller ones. The plan's "Deviations" names them.

## Left as it is

- The power profile after a power cut or `loginctl terminate-session`: only a session that is still active may change it, and Tinkero adds no rule for that.
- The line of the glassy look in `gtk.css` after a power cut. It does nothing in GNOME.
- Somebody whose own `hyprland.lua` does not load Tinkero is told in a terminal, in the journal and in the README, not on the screen.
- A reminder that comes due after a change to GNOME shows there.
- `tinkero-provision --remove` leaves empty folders, and files that Fcitx, Hyprland and mise wrote for themselves.

## For the laptop

- The picture after waking up, and the lid.
- Battery, the power panel, the keys for brightness and keyboard light, touchpad and touchscreen.
- The laptop's own screen turned off and recovered, with a real second screen.
- Real Wi-Fi and Bluetooth.
- The NVIDIA card: suspend and waking without the recorder's kernel option, and screen recording.
- Fingerprint, webcam, screen sharing, LocalSend.
- Dictation with a real microphone and the larger speech model.
- How smooth animations and transparency are.
