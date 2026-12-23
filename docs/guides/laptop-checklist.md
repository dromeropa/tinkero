# Stage 5: the laptop checklist

What Diego does on the Dell XPS 15, in order, and what he should see. The plan is
`docs/superpowers/plans/2026-12-23-tinkero-45-stage-5-laptop.md`; results go into
`docs/research/tinkero-45-stage-5-laptop.md`.

How we work: an agent session runs beside you in `~/ventures/tinkero`. It runs only the read-only
commands named here, after you say go for that section. Anything that changes the machine it asks
for each time. You run the records; it runs the compares. Only you sign in to anything; it may
check that a sign-in file is there, and never opens one.

## Before you wipe the laptop

Your backup is your own. For this project:

1. Tinkero's work is merged on GitHub: this checklist, the plan, and the plan's Task 1 (the GNOME
   recorder). The agent shows you `git status` clean and nothing unpushed.
2. Tell the agent session "going down". It gives you its session id. Write it down, then end the
   session. Make the backup only after that, or its last messages are not in it. An earlier
   backup is not enough: run it once more then.
3. The backup holds, besides your own things:
   - `~/.claude` and `~/.claude.json`: the session, its notes and Claude Code's own settings;
   - `~/.local/share/claude` and `~/.local/bin/claude`, or install Claude Code again;
   - `~/.gitconfig`: for fixes. GitHub's sign-in for `gh` lives in the keyring, so after the
     install run `gh auth login` again; publishing runs on GitHub and needs nothing local;
   - your zsh files (`~/.zshrc` and the like);
   - `~/scratch/tinkero-final-report`: the report of stages 2 to 4 (6 MB);
   - optional, the test VM: `~/.local/share/libvirt/images` (64 GB), `~/.config/libvirt`,
     `~/scratch/tinkero-stage3` and `~/scratch/tinkero-stage4`. Without them the next check in a VM
     first builds a clean VM again, about an hour.
4. Look in the backup for `~/.claude/projects/-home-dromero-ventures-tinkero/`, a file named after
   the session id, with today's time.

## Install day

The down time ends at step 4. The big restore comes after it.

1. Install Fedora 45 Workstation. Keep the user name `dromero`.
2. `sudo dnf install git gh zsh`.
3. Restore only the small set from step 3 above (about 3 GB; less if you install Claude Code
   again instead of restoring it), and the repo at `~/ventures/tinkero` (or
   `git clone https://github.com/dromeropa/tinkero ~/ventures/tinkero`). Then make zsh your shell
   again: `chsh -s /usr/bin/zsh`, and log out and in.
4. Start the session again:
   ```bash
   cd ~/ventures/tinkero && claude --continue
   ```
   If that is another conversation, `claude --resume` and the id you wrote down. If nothing comes
   back, start `claude` there and say "stage 5, install day, step 5": the plan and this file have
   everything.
5. Restore the rest of your home.
6. `sudo dnf upgrade` and a restart. Then install the NVIDIA driver from RPM Fusion, voxtype's own
   RPM and Blender (`sudo dnf install blender`), your usual way, switch your voxtype unit on again
   if it was, and restart. In GNOME, dictation works.
7. Do not install Tinkero yet. The GNOME baseline comes first.

## The GNOME baseline (15 minutes, together)

Only when the restore is finished and nothing else is being installed. Each time in a new GNOME
terminal, not one that was open before. In `~/ventures/tinkero`:

1. The keyring: `secret-tool store --label=tinkero-check tinkero probe` and type a made-up word.
   `secret-tool lookup tinkero probe` shows it. Your browser is signed in to something.
2. `tests/laptop/gnome-record before-1 --etc` (asks for your password, to read `/etc`)
3. Log out and in. `tests/laptop/gnome-record before-2`
4. Restart. `tests/laptop/gnome-record before-3 --etc`

From here until Tinkero is installed and line 21 is done, install nothing by hand.

The records stay on the laptop, in `~/.local/state/tinkero-check/`, readable only by you. They hold
the settings database as text, with the values of path, folder, password, recent and history keys
replaced by hashes, and of files only names, modes and hashes. A record is never replaced: a name
used once is refused. The compare names only Tinkero's own paths and counts the rest per program folder (`./.config/Code: 1`); your own folders in `~` count only as `./(visible)`. A file
reached through a link (a stow-style `~/.config/nvim -> ~/dotfiles/nvim`) is listed as the link and
not hashed, so a change written through it does not show. They are never pasted into an issue or
committed.

## Install Tinkero

The README's command, word for word. Then log out, choose Tinkero at the login screen, and log in.

Expect: Tinkero's shell setup is a line in `~/.bashrc`; your login shell is zsh, so terminals in
Tinkero start without it. That is a finding, not a Fail.

## The first hour

Each line: do it, and say Pass, or what you saw instead.

**Tiling and monitors**
1. Plug in both external monitors. With the pointer on one, `Super` + `1`; on the other,
   `Super` + `2`: each shows its own workspace.
2. Unplug one and plug it back in. Resolution, scale and position come back as they were.

**Panels, without a terminal**
3. Join a Wi-Fi network from the top bar.
4. Pair a Bluetooth device.
5. Switch the sound output, for example from the speakers to headphones.
6. Change a display setting, such as the scale, in the display panel.

**Two graphics chips, and suspend**
7. With the NVIDIA driver in place, the session and both monitors work.
8. Both monitors plugged in: `Super` + `Escape`, Suspend. Wake it. The lock screen is there, the
   password opens it, and both monitors and the laptop's screen come back as they were.
9. Both monitors plugged in, close the lid: no lock and no suspend, the windows stay on the
   monitors. Open it: the laptop's screen is back.
10. No monitor plugged in, close the lid, wait a minute, open it: locked, and the password opens it.
11. Dictation: `Alt` + `Space`, speak, `Alt` + `Space` again. The bubble floats over the windows
    and the text arrives. While the bubble is up, `nvidia-smi` shows voxtype on the NVIDIA card.
    Your voxtype unit and its settings are as you left them.
12. `switcherooctl launch blender`: `nvidia-smi` shows Blender on the NVIDIA card.

**The laptop's own parts (10 minutes)**
13. The power panel shows the battery; a power profile can be chosen.
14. The brightness keys and the keyboard light keys work.
15. The touchpad: tap, two-finger scroll, three-finger swipe between workspaces.
16. The picture after waking from line 8 is whole, without garbage or a black screen.
17. Fingerprint, if you use it in GNOME: it unlocks the lock screen.
18. The webcam shows a picture in a call or in Snapshot, and sharing a screen in a call works.
19. A screen recording from the capture menu (`Super` + `Ctrl` + `C`) plays back.

**Nothing dead**
20. Open every row of the menu (`Super` + `Space`) once, and try the keys in the key list
    (`Super` + `K`). Each does something. Nothing on screen says Omarchy, apart from the attribution.

**GNOME is left alone**
21. Log out, log in to GNOME, new terminal: `tests/laptop/gnome-record after-0`. Restart, GNOME,
    new terminal: `tests/laptop/gnome-record after-1 --etc`. `secret-tool lookup tinkero probe`
    still shows your word, and the browser is still signed in. The agent compares `after-0` with
    `before-2` and `after-1` with `before-3`: every difference is in the README's "What Tinkero
    shares with GNOME", or is GNOME's own noise from the baseline.

## With your accounts (during the two weeks)

22. Claude is signed in already: the agents panel shows its plan at once. Sign in to Codex and Grok
    in the panel: each opens its own sign-in page, then shows the plan, and the sign-in file is
    where `docs/guides/agents.md` says.
23. On a day when nothing depends on the agent session: copy `~/.claude/.credentials.json` and
    `~/.claude/settings.json` somewhere first. Add a second Claude account, then switch accounts
    in the panel while a Claude session runs in the console: the session goes on, the next message
    uses the other account (the helping session changes too), and one whole sign-in file is left.
    Switch back at the end.
24. `Super` + `` ` `` (the console): the default agent opens, and a harmless command it chooses,
    such as `ls`, runs without asking.
25. Ask it "build me a bar widget that shows the CPU temperature": a widget appears in the bar.
26. Ask it "install the Korean keyboard, fcitx5-hangul": auto mode does not refuse, the dialog says
    "Packages to install: fcitx5-hangul", and your password installs it.
27. Compare the panel's numbers with each provider's own usage page. With Grok, look again at the
    start of a new week: the numbers are not marked old.
28. Sign in to Antigravity and Copilot: Passwords and Keys shows their entries (Antigravity's as
    service `gemini`, user `antigravity`). Forgetting Antigravity in the panel takes only that
    entry out.
29. Sign in a second time to Antigravity, Copilot, Cursor, Muse and opencode, and close the browser
    halfway: the first sign-in still works.
30. Log out of Copilot (`/logout`), Muse, Cursor and opencode: their sign-in is gone, and the panel
    no longer shows them as signed in.
31. `crush run "say hello"`, then `echo $?`: the answer, then 0.

## The two weeks

- Use Tinkero every day. If something blocks you, log in to GNOME and carry on.
- Say what breaks or feels wrong in one sentence. It becomes an issue; you approve it; when a fix
  is published, `tinkero-update` brings it, then a logout and login.
- When an update lists `qt6-qtbase` or `qt6-qtdeclarative`, stop before restarting and say so: a
  Qt update can stop the bar.
- Day 7 and day 14: log in to GNOME, new terminal, `tests/laptop/gnome-record day-7 --etc` (or
  `day-14`). The agent compares its settings with `before-3`. Say which GNOME settings you changed
  yourself in that time.

The stage is done when every line above is Pass, or Fail with its issue.
