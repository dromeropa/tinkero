# Tinkero 45, stage 4: the check in a clean VM

**Date:** 2026-12-21. **Plan:** `docs/superpowers/plans/2026-12-20-tinkero-45-stage-4-agent.md`, Task 6.
**Result: every line passes. opencode showed "1 plugin failed" at every start, because herdr's plugin for it no longer loads in opencode 2.6; by a ruling after the check Tinkero no longer installs it and takes out the one 45.0 put in, which the fix wave checked in the VM (below). What needs a real account is Diego's list at the end.**

## What was tested

- The VM of stage 3, `tinkero-45-fresh`, from its clean checkpoint each time (Fedora 45 Workstation, no Tinkero, 1280x800, SELinux enforcing). Two rounds, one VM at a time, shut down after each. The checkpoint was not changed.
- **Round 1, steps 1 to 3 and `mise up`:** `tinkero-45.0-1.fc45.noarch.rpm`, sha256 `bac1d9dab64c9fd9...`, built from `5db61aa`. That commit differs from `8ff5cbb` (master, Tasks 1 to 5) only in `tests/vm/fake-provider`. It came from a repository inside the VM, through `install.sh --yes` of the branch; everything else came from the COPR and Fedora. CI's own steps pass on it in a Fedora 45 container, `./dev check` and `./dev gates` among them.
- **Round 2, the update:** the published 45.0 from the COPR (signed with its key `61882ff71c79e3bd`), installed with the README's command, then a 45.1 built from `ff95058` with `version=45.1` in `versions.lock` (a commit in a scratch copy only), sha256 `2d535dd52743b8d1...`, installed from a folder in the VM. Nothing was published.
- Pictures are in `~/scratch/tinkero-stage4/t6/`; every one named here was looked at.

### Nothing left the VM for an agent

Before any agent was installed, the VM's firewall dropped every packet going out, but loopback and the answers of its SSH server. It was opened only while something was installed: for dnf, root's HTTP and HTTPS and the DNS of `systemd-resolved`; for mise, also the addresses of GitHub, npm, nodejs.org, mise's servers and the storage Claude Code is downloaded from. It was closed again as soon as the installation ended. The rule, with its counters after step 1:

```
chain out {
    type filter hook output priority filter - 10; policy accept;
    oif "lo" counter packets 1639 bytes 6124239 accept comment "loopback"
    tcp sport 22 counter packets 1086 bytes 282162 accept comment "the answers of sshd"
    jump window
    counter packets 698 bytes 46939 log prefix "t6-drop " flags skuid drop comment "everything else"
}
chain window { }
```

Every drop is logged with the user that sent it. From Claude Code's start to the end of step 1 the user `tink` sent two packets out: the bar's connectivity pings to the gateway and to 1.1.1.1 (seen in stage 4 Task 3 too). The rest were the DNS server of the system (533 queries, unanswered), NTP and DHCPv6. In the boot with the resumed session the user's drops were the same two pings and GNOME's WS-Discovery while Files was open.

Claude Code talked only to `tests/vm/fake-provider` on `127.0.0.1:8790`, with an invented key in `~/.claude/settings.json`. Nobody signed in anywhere. The other agents were started without a prompt. opencode's own free models were switched off (`disabled_providers`) and `opencode models` listed nothing twice in a row before it was started.

## Step 1: asked in plain words, with the pretend provider

Claude Code 2.1.353, installed from the menu (Install > AI > CLI > Claude Code). Its home had `hasCompletedOnboarding` and the invented key's last 20 characters in `~/.claude.json`. It was started by hand in `~/Work` with `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 claude --permission-mode bypassPermissions`; "Yes, I trust this folder" and "Yes, I accept" (bypass mode) were chosen with the keyboard. It was then asked: "Build me a bar widget that counts clicks, then install the Korean keyboard, fcitx5-hangul." The provider's replies, chosen by the number of tool results, asked for the `omarchy` skill by name, then `host.md` in the folder Claude Code named for that skill, the `omarchy-make-plugin` skill, the plugin's files, `omarchy plugin validate`, `omarchy agent look plugin` and `omarchy bar put`, then `omarchy pkg add fcitx5-hangul` twice.

| Check | Result |
|---|---|
| The skill is found and read without anyone naming its path | Pass. Every request listed `omarchy`, `omarchy-diagnose-crash`, `omarchy-make-plugin` and `omarchy-make-theme` among the skills. Asked by name, Claude Code answered with "Base directory for this skill: /home/tink/.claude/skills/omarchy" and the skill's text; `host.md` was then read from that folder ("# Host guide: this desktop runs on Fedora") |
| The widget appears | Pass. Validate, look (53x26 at 2x) and "tink.counter is on the bar"; `C1234` is in the bar (`step1-before.png` without it, `step1-dialog-1.png`, `step1-bar-crop.png`) |
| The password dialog names the program and why | Pass. "Packages to install: fcitx5-hangul" above `/usr/bin/dnf install -y fcitx5-hangul` (`step1-dialog-1.png`) |
| "Cancel" reaches the agent as a refusal | Pass. Esc in the dialog; the tool result Claude Code sent on was "Exit code 1, Error executing command as another user: Request dismissed, Error: Package 'fcitx5-hangul' did not install". Its next step said "The install was refused" and asked again (`step1-dialog-2.png`) |
| The right password installs through dnf | Pass. `fcitx5-hangul-5.1.11-1.fc45` installed, dnf's history shows `/usr/bin/dnf install -y fcitx5-hangul`; Claude Code ends with "The counter is on the bar and fcitx5-hangul is installed." (`step1-done.png`) |

The first try looped: the pretend provider gave two tool calls the same id, and Claude Code drops a call whose id it has seen (`first-try-loop.png`). The provider now numbers them; the run above was a new conversation (`/clear`) after that fix. The provider stays at 99 lines, outside CI.

## Step 2: milestones A and C

| Check | Result |
|---|---|
| Install from the menu | Pass: Claude Code 2.1.353 and opencode 2.6.5 (`menu-ai-cli.png`, `install-claude.png`). An installed agent is greyed with a tick in the menu (`menu-opencode.png`). The window stays, "Done! Press any key to close", and with GNOME Console as the terminal "Read Only" after that (known since Task 5) |
| `Super` + `Shift` + `Ctrl` + `A` with no default agent | Pass: the agents panel, "Set up your agent", 13 agents (`picker.png`) |
| Choosing an agent there installs it with mise and starts it | Pass: Pi 1.10.0 installed in a window of its own (`picker-pi.png`), then opened in `~/Work` and became the default agent (`picker-pi-started.png`) |
| Skills found by each installed agent | Pass. Claude Code: the requests above. Pi: its start lists the four skills under `~/.pi/agent/skills` (`pi-skills.png`). opencode: `/skills` lists the four next to its own (`opencode-skills.png`) |
| Asked to install a package, the agent uses `omarchy pkg add` and dnf installs it | Pass, step 1 |
| `omarchy plugin clone omarchy.clock`, an edit, and it is on | Pass: "K Monday 04:21" after `omarchy restart shell` (`bar-clone-add.png`) |
| A third-party plugin with `omarchy plugin add` | Pass: from a git repository in the VM, `--enable --yes`, then `omarchy bar put`: `H0` in the bar (`bar-clone-add.png`) |
| A widget built by the agent, asked in plain words | Pass with the pretend provider (step 1). Claude Code was started by hand, as the brief has it, not as the default agent; with a real model this is on Diego's list |
| SELinux | Enforcing in every boot; `ausearch -m AVC,USER_AVC,SELINUX_ERR` found nothing, also in round 2 |

**Fail: opencode says "1 plugin failed" at every start** (`opencode-skills.png` before it, `old-agents-running.png`, where opencode 2.6.4 shows it in red: "Plugin failed: /home/tink/.config/opencode/plugins/herdr-agent-state.js"). Its log: "Plugin must export a default definition with an id and an effect or setup function". That file is herdr's own (`herdr integration install opencode`, integration version 10, herdr `0.8.0^13.git0766aa5`), which Tinkero runs when opencode is installed. opencode 2.6 wants another shape of plugin. opencode itself works; herdr cannot show its state. Not fixed here: the fix is a herdr whose opencode plugin has the new shape, which is a change to the herdr package and its COPR build, not to Tinkero's code. Leaving opencode out of `omarchy-agent-integrate-herdr` would hide the message but is a choice of feature, not a small fix.

**Ruling, after this check:** Tinkero no longer installs herdr's opencode integration (`omarchy-agent-integrate-herdr`). One that 45.0 installed and noted is taken out at the next login after the upgrade: `tinkero-provision --session` runs `omarchy-agent-integrate-herdr --drop opencode`, which acts only on that note, only warns when it cannot, and does nothing once the note is gone. Both have tests. opencode's line is fixed by this ruling; it was not checked again in the VM.

## Step 3: the GNOME comparison

Recorded as in stage 3 (`/opt/t5/snap`, `cmp`): GNOME before Tinkero with the firewall already closed (S0), once more after logging out and in (S1, the control: only Epiphany's web app helper and realmd differ), and after everything below (S2). Between S1 and S2: Tinkero installed, three agents installed (Claude Code, opencode, Pi), the agent's widget, a cloned and an added plugin, a package (`fcitx5-hangul`), the theme of the first login, a session of Claude Code armed with `omarchy agent resume set --agent claude --continue --dir ~/Work`, a restart from the menu, a Tinkero login in which that session came back as it was (`resumed.png`: Claude Code, auto mode, the conversation of step 1), and a logout from the menu. Then a GNOME login.

| Compared | Result |
|---|---|
| Settings database, gsettings, the session's variables and services, sound, the power profile, secrets | Pass: no difference (only GNOME's own Identity and Online Accounts services have another number) |
| Default programs | Pass. The terminal is now GNOME Console by `xdg-terminal-exec`, which Tinkero brings (the README names its list); the font count went up with the fonts Tinkero needs |
| Programs in GNOME's list | Pass: the seven the README names |
| Home folder | Pass: what the README lists (the agents' skills, `~/.agents`, the launchers of the three agents, mise and its programs, herdr's hooks, the settings of programs used in both, `~/Work`, one line in `.bashrc`, Tinkero's own state), and what the agents and dnf wrote for themselves (`~/.claude.json`, `.claude/`, opencode's and Pi's folders, `.local/state/dnf5.log`). See the note below |
| `/etc` | Pass: Tinkero's own files, the COPR's, files of the packages Fcitx 5, foot and i2c-tools, and the check's own `t6.repo` |

Note: Claude Code added `x-scheme-handler/claude-cli=claude-code-url-handler.desktop` to `~/.config/mimeapps.list` and put that launcher in `~/.local/share/applications`. That is Claude Code's own doing at its first start, the README's "What a program does itself"; Tinkero changes nothing there.

## Step 4: updates

| Check | Result |
|---|---|
| `mise up` with the agents running, then a start of each | Pass. All three were the newest, so each was first put one version back (Claude Code 2.1.352, opencode 2.6.4, Pi 1.9.1) and started (`old-agents-running.png`). `mise up` brought 2.1.353, 2.6.5 and 1.10.0; the running ones went on from their old folders, which mise keeps (`after-mise-up-running.png`). Then each was started again: Pi from the agent key, Claude Code continuing its session, opencode, all at the new versions (`new-agents-started.png`). opencode 2.6.6 was held back by mise's own `minimum_release_age` (24 hours) |
| `dnf upgrade` from the published 45.0 to a local 45.1, in a terminal of the running session | Pass: `sudo dnf upgrade -y tinkero-45.1-1...rpm`, the password typed, "Complete!" (`update-sudo-asks.png`, `update-in-session.png`) |
| The session goes on | Pass: the shell answers, one Quickshell and one Hyprland, no configuration error, no failed unit |
| The lock still locks and unlocks | Pass: `Super` + `Ctrl` + `L`, `locked: true` (the screen goes dark, `update-locked.png`), the password opens it (`update-unlocked.png`) |
| The next login sets up 45.1 | Pass: the release is `45.1-1`, the steps ran again at that login, the desktop is complete (`update-next-login.png`) |
| The user's files are kept | Pass: the theme chosen before (Nord), a line of the user's own at the end of `~/.config/hypr/bindings.lua` and `~/Work/notes.txt`: the same checksums before and after. Of the files in the home folder, with their sizes, four are not the same afterwards: Tinkero's dconf database, Hyprland's note of its version and two ibus session files. 40 files recorded, as before |

## After the final review

A local 45.1 built from the fix wave (#130), from the clean checkpoint, with the firewall closed but for the installation of the published 45.0:

| Check | Result |
|---|---|
| 45.0 with herdr's opencode plugin and its note, made by 45.0's own `omarchy-agent-integrate-herdr opencode`; `dnf upgrade` to 45.1; log out and in | Pass: the plugin and the note are gone, herdr says "opencode: not installed", `omarchy-sleep-lock.service` is active, no unit failed |
| A plugin hangs the shell; `systemctl suspend` 7 seconds later; woken by a key | Pass: sleep-lock leaves its flag, the machine sleeps unlocked; on waking the watchdog starts the shell again, which locks before it says that the plugins are off: secure 16 seconds after waking. The password opens it |
| The same, with the suspend just after the watchdog had started the shell again | Pass: secure 4 seconds after waking |

The virtual screen stays dark after waking (virtio-gpu reports errors), so the lock was read from the shell and from Hyprland, not seen. The clock alarm did not wake the virtual machine; a key did.

## 45.1 published

On 2026-12-21 `tinkero` 45.1-1 was built in the COPR `dromero/tinkero`, for `fedora-45-x86_64` only, as build 11570128, from commit `8e63ef8`, which is tagged `v45.1`. No other package was built. Then two rounds in `tinkero-45-fresh`, each from its clean checkpoint, with no repository of our own in the VM and `TINKERO_REPO_URL` not set. The firewall was Task 6's: closed, and opened only while something was installed. The checkpoint was not changed; pictures and logs are in `~/scratch/tinkero-stage4/t7/`.

**(a) Installed as a stranger would.**

| Check | Result |
|---|---|
| The README's command at `v45.1`, word for word, typed in GNOME's terminal, every question answered by hand: yes, the password, yes to the repository, `Enter` for dnf's suggestion, yes to the packages and to the key, the password, yes to the settings | Pass, 107 packages, "provisioned for 45.1-1". `sudo` asked a second time before `tinkero-pam-sync`, because the download took longer than its five minutes |
| The package comes from the COPR, signed | Pass: dnf names `copr:copr.fedorainfracloud.org:dromero:tinkero` as the source of `tinkero-45.1-1.fc45` and 21 others; rpm shows the COPR's key `61882ff71c79e3bd` |
| `omarchy-version` | Pass: `45.1-1`. The first login set everything up: the shell answers, no configuration error, no failed unit |
| The lock | Pass: `Super` + `Ctrl` + `L` locks (secure), a wrong password is refused and counted, the right one opens it and clears the count |
| A theme | Pass: `Super` + `Ctrl` + `T`, Nord chosen, the desktop changes |
| One agent from the menu | Pass: Install > AI > CLI > Claude Code, 2.1.353 through mise, "Done! Press any key to close". It was not started; `claude --version` answers. The firewall let only mise's hosts through for the installation and was closed again at once. mise's first try at GitHub was dropped (an address that was not in the window) and its second went through |
| Logged out in the menu, then GNOME, compared with the record from before the installation | Pass: as in stage 3 and Task 6, only what the README names (the seven programs, GNOME Console as the terminal through `xdg-terminal-exec`, the fonts, Tinkero's files in `/etc` and the COPR's, the agent's launcher, the skills, mise, the settings files, one line in `.bashrc`) and what dnf and the programs wrote for themselves |
| Removal by the README's steps, from GNOME | Pass: `tinkero-provision --remove` lists what it keeps, `sudo dnf remove tinkero` takes 107 packages, `dnf copr remove` the repository. GNOME and the login screen are as before. What stays in the home folder is what stage 3 found, plus Claude Code's own files under mise |
| SELinux | Enforcing, no AVC, USER_AVC or SELINUX_ERR, before and after the removal |

**(b) Updated from the published 45.0.**

| Check | Result |
|---|---|
| 45.0 from the COPR | `dnf copr enable`, `dnf install tinkero-45.0-1.fc45` (signed with the same key), then what `install.sh` runs after it: `tinkero-pam-sync`, `--tally`, `tinkero-provision --yes` |
| In the 45.0 session: Nord chosen, a line of the user's own at the end of `~/.config/hypr/bindings.lua`, `~/Work/notes.txt` | Done |
| `sudo dnf upgrade` in a terminal of the running session | Pass: the password, 13 packages with `tinkero` 45.1-1 from the COPR among them (and `selinux-policy`), "Complete!" |
| The session goes on | Pass: the same Hyprland and shell as before the upgrade, the shell answers, no failed unit, no configuration error. Tinkero's idle lock came on during the download and opened with the password |
| The lock | Pass: `Super` + `Ctrl` + `L` locks (secure), a wrong password is refused, the right one opens it |
| The next login sets up 45.1 | Pass: logged out in the menu and in again; the release is `45.1-1`, the steps ran at that login, the desktop is complete with Nord |
| The user's files are kept | Pass: `bindings.lua` (counted as "yours"), `notes.txt` and `.bashrc` have the same checksums. The other files in the home folder that changed or came are logs, session and state files, Fcitx's own settings and Tinkero's dconf database |
| SELinux | Enforcing, no AVC |

## Left as it is

- The first-login notices ("Welcome to Tinkero", "Set your default agent") are critical: they stay on screen until clicked, also after a restart, and the invitation stays after an agent was chosen in the panel.
- Pi tries to download `fd` at its first start (here it could not), and Pi 1.9.1 shows its own advertisement screen at start. Both are Pi's own.
- An install window from the menu stays open after "Press any key"; with GNOME Console it becomes "Read Only" (Task 5's note on Console).

## Diego's list

Things that need a real account, on the laptop:

1. Sign in to Claude, Codex and Grok in the agents panel: each opens its own sign-in page and then shows the plan; the sign-in file is where `docs/guides/agents.md` says.
2. Add a second Claude account, then switch accounts in the panel while a Claude session runs in the console: the running session goes on, the next one uses the other account, one whole sign-in file is left.
3. Press `Super` + `` ` `` (the console): the default agent opens, and a harmless command it chooses, such as `ls`, runs without asking.
4. Ask it "build me a bar widget that shows the CPU temperature": a widget appears in the bar.
5. Ask it "install the Korean keyboard, fcitx5-hangul": auto mode does not refuse, the dialog says "Packages to install: fcitx5-hangul", and the password installs it.
6. Compare the panel's numbers with each provider's own usage page; with Grok, look again at the start of a new week: the numbers are not marked old.
7. Sign in to Antigravity and Copilot: Passwords and Keys shows their entries (Antigravity's as service `gemini`, user `antigravity`); forgetting Antigravity in the panel takes only that entry out.
8. Sign in a second time to Antigravity, Copilot, Cursor, Muse and opencode, and cancel each second sign-in halfway (close the browser): the first sign-in still works. That is the program's own doing, and Codex shows that it need not be so.
9. Log out of Copilot (`/logout`), Muse, Cursor and opencode: their sign-in is gone and the panel no longer shows them as signed in.
10. In a terminal, `crush run "say hello"` and then `echo $?`: the answer, then 0.
11. On a computer that ran Tinkero 45.0 with opencode installed, update to 45.1 and log in again: opencode starts without "1 plugin failed", `~/.local/state/tinkero/herdr-integrations` has no `opencode` line, and the screen locks before suspend.
