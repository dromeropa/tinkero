# Tinkero 45, stage 3: the check in a clean VM

**Date:** 2026-12-20. **Plan:** `docs/superpowers/plans/2026-12-20-tinkero-45-stage-3-session.md`, Task 5.
**Result: it passes in the VM, with the faults below fixed. Five things are left as they are, and some can only be checked on the laptop.**

## What was tested

- A new Fedora 45 Workstation VM that had never seen Tinkero, with all updates: 1280x800, virtio graphics, UEFI, SELinux enforcing, kernel 7.3.9, GNOME Shell 51.2. No battery, no Wi-Fi, no Bluetooth.
- The first user had settings of their own: dark style, orange accent, seconds in the clock, larger text, two keyboard layouts, GNOME Web as the browser, a chosen terminal, a saved password, a `gtk.css`, a `.bashrc` with an alias, and lingering (their services go on after they log out).
- A second user had a file of their own in nearly every place Tinkero writes to, 40 of them where Tinkero has a default.
- `tinkero`, `omarchy-screensaver` and `gpu-screen-recorder` came from a repository inside the VM, built from this branch. Everything else came from the COPR and Fedora, as it will for a stranger.
- `install.sh` was started in GNOME's terminal and its questions were answered with the keyboard, from outside the VM. Login screen, GNOME and Tinkero were all photographed.

**The final packages.** `tinkero-45.0-1.fc45.noarch.rpm`, sha256 `fd5c2c3fcc5bf67d5f2f423fbc994418d9fe5ed7050a067b94ac620e2d7a521c`, built from commit `6b3e379`. After that commit only `docs/` changed. The recorder (sha256 `093a2c01cd51...`) and the screensaver (`b78756a652ca...`) were built earlier on this branch, and their specs have not changed since. CI's own steps, run in a Fedora 45 container as the workflow has them, pass on that commit, `./dev check` and `./dev gates` among them.

**Which build each line ran on.** The check found faults and so did the reviews, so there were several builds. The column "Build" names the last one a line ran on:

| Build | Commit | What changed for a user until the final build |
|---|---|---|
| **F** | `6b3e379` | This is the final build |
| **E** | `05e3f82` | `tinkero-provision`: what it knows after several runs in a row were killed. Nothing else |
| **D** | `c4dc66f` | That, and: when `tinkero-provision` replaces Hyprland's own file, what it knows after one killed run, its help; the sweep at the end of a session; the order of two steps at a shutdown; the README |
| **C** | `3dd1688` | All that, and one line that `--remove` prints |
| **B** | `b0b406c` | All that, a file called `Work`, and what `--remove` does and says |
| **A** | `f92fceb` | All that, what the session gives to the user's services at its start (`_`), the service for the power profile and `gtk.css`, and the layout of the installer's plan |

The lines marked E ran in one round, from a clean VM. Between E and F only `tinkero-provision` changed, so a short round with F, again from a clean VM, repeated the installation, the first login, logging out with the GNOME comparison, one lock and the removal, and added a login that is killed. The other lines keep the build they name.

## The GNOME comparison

Before Tinkero was installed, GNOME was recorded three times: at first, after logging out and in, and after a restart. That shows what GNOME changes by itself. Recorded were: the settings database; the default browser, mail, editor and terminal; the list of programs; every file in the home folder and in `/etc`; the variables, services and processes of the session; sound and the power profile.

Tinkero was then used with two themes, a larger text size, the glassy look, Firefox, foot and Helix as defaults, the power profile `performance`, and Claude Code installed from the menu (nobody signed in). After each end GNOME was the next login.

| How the Tinkero session ended | Build | GNOME afterwards |
|---|---|---|
| Installed, Tinkero never started | A | Pass. New: seven programs in the list (below), the files Tinkero set up, and one line in `.bashrc` |
| Log out, in the menu | F | Pass. A leftover variable, `_`, was found and fixed |
| `loginctl terminate-session` | E | Pass with one exception, in the README: the power profile stays at `performance` |
| Hyprland killed | E | Pass, the power profile is back too |
| Restart, in the menu | E | **Failed, fixed, passes.** The glassy look's lines stayed in `gtk.css`, with an empty file beside it |
| Shut down, in the menu | B | **Failed, fixed, passes.** The same fault, and the same code as Restart |
| Power cut off | E | Pass with two exceptions, both in the README: the power profile stays, and the lines of the glassy look stay in `gtk.css`. They do nothing there, because the file they name exists only in a Tinkero session |

Apart from those exceptions, GNOME's settings, default programs, sound, variables, services and processes were as before, with two more differences:

- Where the power profile stays, GNOME's own note of it (`last-selected-power-profile`) says `performance` as well.
- After Hyprland was killed, GNOME's X display was `:1` instead of `:0`, most likely because the killed session left its lock file in `/tmp`. It was `:0` again after the restart.

GNOME Software's times of its last look for updates and the sound server's list of volumes also moved on; both programs write those themselves. After the power cut the profile had been set a few seconds before. In an earlier round the power went at once, nothing had reached the disk, and the old profile was back.

What differs in the home folder is on the README's list "What Tinkero shares with GNOME". Claude Code was installed in the rounds with A and in the one with C that ended with Restart, not in those with E and F.

- **New in GNOME's list of programs:** Fcitx 5 Configuration, Keyboard layout viewer, Foot, Foot Server, Foot Client, Screenshot (Omasnap), uuctl. They belong to packages Tinkero needs. This was not in the README, and is now.
- **Programs used in both** keep their own files. GNOME Web opened maximized after it had been so in Tinkero, because it remembers its window itself. The README says this now.
- In `/etc` there are, besides Tinkero's own files, four from packages it needs: Fcitx (two), foot and i2c-tools.

## The other lines

| Check | Build | Result |
|---|---|---|
| The installer, questions by hand | F | Pass, 107 packages. Two things fixed: its plan was wider than a terminal, and the README did not mention dnf's question about the repository's key |
| The installer without a network | A | Pass: stops, nothing changed |
| The installer again on a finished machine | A | Pass: no file has other content, apart from logs |
| The login screen | A, removal F | Pass: GNOME, GNOME Classic (Fedora's own, there before) and Tinkero. No bare Hyprland |
| "No" to the installer's question about the settings, then a Tinkero login | F | Pass: Tinkero starts complete, `.bashrc` untouched |
| Setting up killed twice in a row (`kill -9`, in the middle of writing), then a normal login | F | Pass: the first login was killed after 5 of 40 files, the next one after 1 more. The third set up the rest and Tinkero started complete: no conflicts, all 40 files recorded, and `--remove` took them all away. After the two killed logins Hyprland ran without Tinkero, so a copy of the file it generated stays |
| A new user whom nobody set up | B | Pass: Tinkero starts complete |
| A Tinkero login after `tinkero-provision --remove` | B | Pass: set up again |
| A user stuck with the file Hyprland generates | E | Pass: Tinkero's file takes its place and Tinkero starts complete. The generated file stays beside it as a copy, byte for byte. (Hyprland itself wrote the file for this test.) |
| A user with such a file and one line taken out of it | E | As designed: the file stays as it is, byte for byte, and they get Hyprland with their own settings. `tinkero-provision` says in the journal why, and how to get Tinkero's file |
| The second user, whose `hyprland.lua` loads Tinkero | B | Pass: the desktop works. All 40 files kept and reported. Found: a file called `Work` made setting up start over at every login (fixed), and three theme files with Tinkero's own name are replaced (README) |
| The same user with a `hyprland.lua` that does not load Tinkero | B | As designed: they get Hyprland with their own settings, without Tinkero's bar, menu and lock. `tinkero-provision` says so in a terminal and names the command that changes it, and the journal says it at each login. Nothing on the screen tells them by itself |
| A password saved in one desktop, read in the other | B | Pass, both ways |
| The lock: a wrong password is counted, the right one opens and clears it | E | Pass. With F: locked and opened once |
| The lock, more | D | Pass: three wrong ones are counted; after ten the right one is refused, and accepted again after two minutes (tried at 8 and at 147 seconds). Also with `with-faillock` switched on in authselect, where one wrong password counts once. A second user's wrong passwords count after `tinkero-pam-sync --tally` |
| Dictation with voxtype 1.3.2, recording, the screen locked by key | E | Pass: it ends, nothing reached the password field, and the password was accepted at the first try |
| Dictation, more | B, C, D | Pass, the same: typing and transcribing, locked by key, and recording before sleep (D); transcribing before sleep (C); typing before sleep, and recording while locked by idling (B). While it types, a few more words can still land in the window that was open, until the lock covers the screen |
| A dictation started just after the lock was asked for | B | Pass: dropped |
| Suspend from the menu | B | Locked 0.6 s before sleeping, and the password opened it. The picture stays black in this VM (its graphics driver loses its memory), so that part is for the laptop |
| Recover: the laptop's screen turned off, then no other screen at the next login | B | Pass, with a made-up laptop screen: the choice is taken back and the picture is there |
| Hyprland crashes | B | Pass: it starts once in its safe mode, as the README says, and `Super` + `M` leaves it |
| Update 45.0-1 to 45.0-2 with `tinkero-update`, logged in | B | Pass, with a 45.0-2 made for this test from commit `2986411`: lock and unlock before logging out; the next login sets up 45.0-2. A default the user had not touched was updated, one they had changed was kept and reported |
| Keys, menu and panels: list of keys, menu, programs, themes, system, sound, display, network, agents, clipboard, Bluetooth (says there is no adapter), terminal, files, editor, browser | E | Pass |
| About, taking a screenshot | B | Pass |
| The README's commands that turn the agents panel off | A | Pass |
| Removal | F | Pass, by the README's steps: every user ran `--remove`, then dnf took away 107 packages. GNOME is as before the installation, the login screen offers GNOME and GNOME Classic, `/etc` holds nothing of Tinkero and its repository. What stays in the home folder is what the command and the README say, and empty folders |
| SELinux: `ausearch -m AVC -ts boot` | all | Nothing, in every boot it was asked in |

## The published packages

On 2026-12-20 the packages were built in the COPR `dromero/tinkero`, for `fedora-45-x86_64` only, from commit `1024e7b`, which is tagged `v45.0`. Apart from `docs/` that commit is the same source as build F.

| Package | Build |
|---|---|
| `gpu-screen-recorder` 5.14.1-2 | 11565677 |
| `omarchy-screensaver` 1.3.1-1 | 11565680 |
| `tinkero` 45.0-1 | 11565686 |

Then Tinkero was installed once more as a stranger would, in the same VM from its clean state, with no repository of our own in it and `TINKERO_REPO_URL` not set. This was a short round; the tables above were not repeated.

| Check | Result |
|---|---|
| The README's install command, word for word, typed in GNOME's terminal, every question answered by hand, with yes | Pass, 107 packages. dnf names the COPR as the source of `tinkero` and 21 others, and rpm shows the signature of the COPR's key (`61882ff71c79e3bd`) on the three packages above |
| First login, Tinkero chosen with the gear | Pass: complete, 40 files set up, no configuration error, no failed unit |
| The lock | Pass: a wrong password is refused and counted, the right one opens and clears the count |
| Change the theme with `Super` + `Ctrl` + `T` | Pass |
| Claude Code from Install > AI > CLI | Pass: 2.1.353 installed and starts (`--version`). Nobody signed in |
| Log out in the menu, then GNOME, compared with the record from before the installation | Pass: only what the README names, and what GNOME and dnf write themselves |
| Removal by the README's steps | GNOME and the login screen are as before, and 107 packages are gone. One file that stays is not named, see below |
| `ausearch -m AVC -ts boot`, before the removal, after it and after a restart | Nothing |

**Not in the README or in what `--remove` prints:** after an agent was installed, `~/.config/mise/config.toml` stays too. It is mise's own list of what it installed (here `claude = "latest"`) and does nothing without mise. The README also says that the commands of agents are in `~/.local/bin`; Claude Code's was in `~/.local/share/mise/shims` and `~/.local/state/omarchy/agent-accounts/bin`, and there was no `~/.local/bin`. The earlier rounds with Claude Code left the same file, and this document did not say so.

## What was found and fixed

| What a person would have seen | Fix |
|---|---|
| After Restart or Shut down, lines of Tinkero in `~/.config/gtk-4.0/gtk.css` and an empty file beside it | The service that holds a shutdown back for the power profile now takes those lines out as well |
| The variable `_` in GNOME's session | Not passed on any more |
| The installer's plan broke in the middle of its lines | Written for 80 columns |
| A file called `Work` in the home folder: setting up never finished | It is left alone, and setting up goes on |
| Removal did not say that Omasnap keeps copies of the last screenshots | It does, and the README says where |
| With a file that Hyprland generated and the user then changed a little at the top, Tinkero replaced it (a copy stayed) | Only the file exactly as generated is replaced |
| Setting up was cut short, as by a power cut: Tinkero's own files counted as the user's from then on | What is about to be written is noted first, and the notes stay until a run has got to its end, also after several cuts in a row |
| Somebody who logged in again at once could lose the link to the session's files | The end of a session also sees one that is only starting |
| `tinkero-provision --help` did not show `--remove` | It does |
| `--remove` printed a folder called `Omarchy`, the name upstream's program gives it | It names the screenshots and points to the README |
| Removal left a link of btop's and an empty folder `/usr/share/licenses/tinkero` | Both go |

Four of these came from reviews, not from the check: the file that Hyprland generated, the setting up that was cut short, the login right after a session, and the help. Fixing the first went wrong once: the text of Hyprland's heading had a typing mistake, and the test had the same one. A login with a file that Hyprland had really written showed it, and the test now compares with a checksum taken from Hyprland's own program.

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
