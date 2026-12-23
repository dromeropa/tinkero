# Stage 5: the laptop checklist

What Diego does on the Dell XPS 15, in order, and what he should see. The plan is
`docs/superpowers/plans/2026-12-23-tinkero-45-stage-5-laptop.md`; results go into
`docs/research/tinkero-45-stage-5-laptop.md`.

How we work: an agent session runs beside you in `~/ventures/tinkero`. It runs only the read-only
commands named here, after you say go for that section. Anything that changes the machine it asks
for each time. Only you sign in to anything, and it never reads your sign-in files.

## Before you wipe the laptop

Your backup is your own. For this project, make sure it holds:

- `~/.claude`: the agent session and its notes. With it, the same conversation comes back.
- `~/scratch/tinkero-final-report`: the report of stages 2 to 4 (6 MB).
- Optional, the test VM: `~/.local/share/libvirt/images` (64 GB) and `~/scratch/tinkero-stage3/t5/ckpt` (7 GB). Without them the next check in a VM first builds a clean VM again, about an hour.

Everything else of Tinkero is on GitHub. Wait until the plan's Task 1 (the GNOME recorder) is merged.

## Install day

The down time ends at step 3.

1. Install Fedora 45 Workstation. Keep the user name `dromero`.
2. Restore your home your own way. Put the repo back at `~/ventures/tinkero`, or clone it there: `git clone https://github.com/dromeropa/tinkero ~/ventures/tinkero`.
3. Get Claude Code back the way you installed it before, sign in, then:
   ```bash
   cd ~/ventures/tinkero && claude --continue
   ```
   This conversation is back. If it is not, start `claude` there and say "stage 5, install day, step 4": the plan and this file have everything.
4. Install the NVIDIA driver from RPM Fusion and voxtype's own RPM, your usual way. Restart. In GNOME, dictation works.
5. Do not install Tinkero yet. The GNOME baseline comes first (below).

## The GNOME baseline (10 minutes, together)

Run in GNOME, in a terminal in `~/ventures/tinkero`:

1. `tests/laptop/gnome-record before-1 --etc` (asks for your password, to read `/etc`)
2. Log out and in again. `tests/laptop/gnome-record before-2 --etc`
3. Restart. `tests/laptop/gnome-record before-3 --etc`

The records stay on the laptop, in `~/.local/state/tinkero-check/`. They hold names, sizes and hashes, no contents.

## Install Tinkero

The README's command, word for word. Then log out, choose Tinkero at the login screen, and log in.

## The first hour

Each line: do it, and say Pass, or what you saw instead.

**Tiling and monitors**
1. Plug in both external monitors. Each shows its own workspaces: `Super` + `1` on one and `Super` + `2` on the other show different windows.
2. Unplug one and plug it back in. Resolution, scale and position come back as they were.

**Panels, without a terminal**
3. Join a Wi-Fi network from the top bar.
4. Pair a Bluetooth device.
5. Switch the sound output, for example from the speakers to headphones.
6. Change a display setting, such as the scale, in the display panel.

**Two graphics chips**
7. With the NVIDIA driver in place, the session and both monitors work.
8. Close the lid with both monitors plugged in, wait a minute, open it. The lock screen is there, the password opens it, and both monitors come back.
9. Dictation: press `Alt` + `Space`, speak, press it again. The bubble floats over the windows and the text arrives. `nvidia-smi` shows voxtype on the NVIDIA card.
10. `switcherooctl launch blender` (if Blender is installed): `nvidia-smi` shows Blender on the NVIDIA card.

**Nothing dead**
11. Open every row of the menu (`Super` + `Space`) once, and try the keys in the key list (`Super` + `K`). Each does something. Nothing on screen says Omarchy, apart from the attribution.

**GNOME is left alone**
12. Log out, log in to GNOME, run `tests/laptop/gnome-record after-1 --etc`. The agent runs `tests/laptop/gnome-compare before-3 after-1`. Every difference is in the README's "What Tinkero shares with GNOME", or is GNOME's own noise from the baseline.

## With your accounts (during the two weeks)

13. Sign in to Claude, Codex and Grok in the agents panel: each opens its own sign-in page and then shows the plan.
14. Add a second Claude account, then switch accounts in the panel while a Claude session runs in the console: the session goes on, the next one uses the other account.
15. `Super` + `` ` `` (the console): the default agent opens, and a harmless command it chooses, such as `ls`, runs without asking.
16. Ask it "build me a bar widget that shows the CPU temperature": a widget appears in the bar.
17. Ask it "install the Korean keyboard, fcitx5-hangul": the dialog says "Packages to install: fcitx5-hangul", and your password installs it.
18. Compare the panel's numbers with each provider's own usage page. With Grok, look again at the start of a new week: the numbers are not marked old.
19. Sign in to Antigravity and Copilot: Passwords and Keys shows their entries (Antigravity's as service `gemini`, user `antigravity`). Forgetting Antigravity in the panel takes only that entry out.
20. Sign in a second time to Antigravity, Copilot, Cursor, Muse and opencode, and close the browser halfway: the first sign-in still works.
21. Log out of Copilot (`/logout`), Muse, Cursor and opencode: the panel no longer shows them as signed in.
22. `crush run "say hello"`, then `echo $?`: the answer, then 0.

## The two weeks

- Use Tinkero every day. If something blocks you, log in to GNOME and carry on.
- Say what breaks or feels wrong in one sentence. It becomes an issue; you approve it; the fix comes as 45.2 through `sudo dnf upgrade`.
- When `sudo dnf upgrade` lists `qt6-qtbase` or `qt6-qtdeclarative`, stop before restarting and say so: a Qt update can stop the bar.
- Day 7 and day 14: log in to GNOME, `tests/laptop/gnome-record day-7 --etc` (or `day-14`), and the agent compares it with `before-3`.

The stage is done when every line above is Pass, or Fail with its issue.
