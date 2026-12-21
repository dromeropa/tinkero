# Tinkero

**A tinkerable desktop for Hyprland, bring your own distro.**

Tinkero is a desktop for Fedora 45 Workstation, installed beside GNOME: Hyprland tiling, a Quickshell shell with panels and plugins, themes, and an agent as part of the desktop. It is made of parts chosen from [Omarchy](https://omarchy.org) v4.6.1, adapted to Fedora and kept in this repository. It does not follow Omarchy's releases: a feature comes in when someone wants it.

It is pronounced tin-KEH-ro. It is deliberately not an "omakase" project: Omarchy is the chef's choice, Tinkero is the kit you cook with.

## Status

Tinkero 45 can be installed once its package is in the [COPR](https://copr.fedorainfracloud.org/coprs/dromero/tinkero/), Fedora's service for packages made by its users. This command tells you, and changes nothing: it prints a line that begins with `tinkero` when the package is there for Fedora 45, and nothing when it is not.

```bash
dnf repoquery --quiet --repofrompath=tinkero,https://download.copr.fedorainfracloud.org/results/dromero/tinkero/fedora-45-x86_64/ --repo=tinkero tinkero
```

Without the package, the command under Install stops before it changes anything. What was checked in a virtual machine is in [docs/research](docs/research/).

Tinkero 4.0.4, for Fedora 44, is no longer developed. Remove it as described under Remove, then delete `/etc/tmpfiles.d/tinkero-lockout-USER.conf`, where USER is your login name.

The [design](docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md) says what is in, what is out, and the stages. [How work lands](docs/guides/workflow.md) is the contribution loop.

## Install

You need Fedora 45 Workstation on an x86_64 computer, with its own login screen (GDM), and an account that may use `sudo`. In a terminal, as yourself and not as root:

```bash
curl -fsSLO https://raw.githubusercontent.com/dromeropa/tinkero/v45.1/install.sh && bash install.sh
```

The script first checks the computer and changes nothing. Then it shows what it will do and asks, twice: before it adds the repository and the packages, and before it writes settings into your home folder. `sudo` asks for your password, and `dnf` asks too: whether to enable the repository, perhaps how to treat packages from different sources (press `Enter` for its suggestion), then whether to install the packages it lists, and whether to import the repository's key. A no to any of these stops the script, which says what was done until then. After a no to the question about your settings, choosing Tinkero at the login screen still creates its settings, as it does for any user. A settings file you already have is never overwritten, with one exception: a `~/.config/hypr/hyprland.lua` exactly as Hyprland itself generates it, which nobody has edited, makes room for Tinkero's, and a copy stays beside it.

If it stops halfway, it says what failed. Run it again: it goes on from there. On a finished installation it changes nothing.

## First steps

1. Log out. At the login screen choose your name, then **Tinkero** with the gear in the corner, and log in. The same gear brings you back to GNOME.
2. Press `Super` + `K` for the list of all keys. `Super` is the key with the Windows logo, or Command on a Mac keyboard.
3. These are enough to begin:

| Keys | What |
|---|---|
| `Super` + `Space` | Tinkero's menu: settings, themes, installing programs, logging out |
| `Super` + `Alt` + `Space` | your programs |
| `Super` + `Return` | a terminal |
| `Super` + `Shift` + `Return` | the browser |
| `Super` + `W` | close the window |
| `Super` + `Ctrl` + `T` | change the theme |
| `Super` + `Ctrl` + `L` | lock the screen |
| `Super` + `Escape` | lock, log out, restart, shut down |

A coding agent is installed from the menu, under Install > AI > CLI. [The agents](docs/guides/agents.md) says how Tinkero starts each one, what it may then do without asking, and where it keeps its sign-in. The default browser, terminal and editor are under Setup > Defaults, and count in Tinkero only. Your own keys go into `~/.config/hypr/bindings.lua`.

If something goes wrong, log into GNOME: it is as you left it. After a crash, Hyprland starts once in a safe mode without your settings; `Super` + `M` leaves it.

## Update

Run `tinkero-update` in a terminal, or choose Update > Packages in the menu. It updates Fedora's packages with Tinkero's among them, the tools that mise installed, and your Flatpaks. Then log out and in: the first login after an update brings your settings up to date. A file you changed is kept; `tinkero-provision` in a terminal names those whose default has changed.

## More than one user

Everybody with an account on the computer can choose Tinkero at the login screen. Their first Tinkero login sets up their settings by itself and keeps the files they already have. If one of those files is a `~/.config/hypr/hyprland.lua` of their own that does not load Tinkero, choosing Tinkero starts Hyprland the way that file says, without Tinkero's bar, menu and lock screen; `tinkero-provision` in a terminal says so, and `tinkero-provision --reset .config/hypr/hyprland.lua` puts Tinkero's there and keeps a copy. Two things are left to do once for each person besides the one who ran `install.sh`:

- **An administrator** runs `sudo tinkero-pam-sync --tally USER`, where USER is the other person's login name. Without it the lock screen does not count that person's wrong passwords, so it never makes anyone wait after ten of them.
- **That person** runs `tinkero-provision` in a terminal and answers yes. This adds one line to their `~/.bashrc`, which gives bash Tinkero's setup in a Tinkero session. Everything else works without it.

## Remove

Log into GNOME first. Then, in this order:

1. Every person who used Tinkero runs `tinkero-provision --remove`. It comes first because the command goes away with the package.
2. An administrator runs `sudo dnf remove tinkero` and `sudo dnf copr remove dromero/tinkero`.

What stays in a home folder is yours to delete, and the command lists it:

- **`~/.local/state/omarchy`, which holds private data:** what you copied (the last 500 entries, with pictures), the notifications you got, the sign-ins of agent accounts you added in Tinkero, and the token counts of your agents. The commands in `agent-accounts/bin`, which start Claude Code, Codex and Grok as the account you chose, are there too; they do nothing without Tinkero.
- **`~/.local/state/Omarchy`,** with a capital O: copies of your last screenshots, which Omasnap keeps. The command does not look there, and says so.
- **`~/.config/omarchy`:** plugins, wallpapers, themes and hooks you added, and your choices, such as the default agent.
- Settings files you changed, and backups of them with `.bak.` and a number in their names.
- `~/Work`.
- `~/.local/share/mise`, the agents and tools that mise installed, with their commands in `~/.local/share/mise/shims`, and `~/.config/mise/config.toml`, mise's list of them. If you used mise before Tinkero, your own tools are in there as well.

To delete the first three, with everything in them:

```bash
rm -rf ~/.local/state/omarchy ~/.local/state/Omarchy ~/.config/omarchy
```

Two things to know before that. With several accounts of one agent, the sign-in you had first may be in there, so you may have to sign in again. And if the command listed a terminal's settings as changed, take out the line in them that names `~/.local/state/omarchy`.

Not listed, and left too: programs you installed from the menu, what mise itself keeps in `~/.local/state/mise` and `~/.cache/mise`, the files that Fcitx writes for itself in `~/.config/fcitx5` and `~/.config/fcitx`, Hyprland's `~/.local/share/hyprland/lastVersion`, and empty folders.

## What Tinkero shares with GNOME

Both desktops use the same home folder and the same computer. Tinkero keeps its own settings where GNOME does not look: launchers, default apps, the terminal, fonts, the glassy look and the compose sequences (`~/.config/omarchy/XCompose`, unless you have a `~/.XCompose`) belong to its session. A power profile chosen in Tinkero goes back to the one from before when you log out, restart or shut down. After a power cut, or when the session is ended with `loginctl`, it stays until you change it in GNOME's own menu or the next Tinkero session ends, and the glassy look may leave a line in `~/.config/gtk-4.0/gtk.css` that does nothing in GNOME. This is shared on purpose:

- **Settings of programs you use in both.** btop, tmux, starship, alacritty, kitty, ghostty, foot, lazygit, herdr, opencode and Fcitx get Tinkero's settings, only where you have none. So tmux, for one, then behaves this way in a GNOME terminal too, and a font or text size chosen in Tinkero's menu also changes these terminals in GNOME.
- **The theme in other programs.** Claude Code, Pi, herdr, btop, tmux, Fcitx and the terminals get a file with the colours of Tinkero's theme. The theme called `omarchy` in Claude Code and Fcitx, and `omarchy-system` in Pi, is that file: one you had under that name is replaced. VS Code, VS Code Insiders, VSCodium and Cursor are switched to it in their own settings, and get an extension with the theme; the toggles `skip-vscode-theme-changes`, `skip-vscode-insiders-theme-changes`, `skip-codium-theme-changes` and `skip-cursor-theme-changes` (`omarchy toggle NAME`) leave them alone.
- **What the agents use.** The links to Tinkero's skills, `~/.agents/AGENTS.md` and the links to it, the launchers of installed agents (hidden in GNOME), and the programs mise installs, with their commands in `~/.local/share/mise/shims` and mise's list of them in `~/.config/mise/config.toml`. Installing Pi, omp, Claude Code, Codex, Grok, Copilot, Antigravity or Cursor also puts herdr's hooks into that agent's own settings, so that herdr can show its state and resume it.
- **The keyring.** Antigravity and Copilot keep their sign-in in the keyring that GNOME and its programs use. Forgetting Antigravity in the agents panel takes out that one entry, and Copilot takes out its own with `/logout`. The other agents keep theirs in [files in your home folder](docs/guides/agents.md#where-the-sign-in-is).
- **`~/Work`**, and one line in `~/.bashrc` that does something only in a Tinkero session.
- **The computer's own switches.** Volume, sound device, brightness, Wi-Fi, Bluetooth, a battery limit and a fingerprint are the computer's, whichever desktop you set them in.
- **Reminders.** One that comes due after you changed to GNOME shows there.
- **Programs that came along.** GNOME's list of programs also gains Fcitx 5 Configuration, Keyboard layout viewer, Foot, Foot Server, Foot Client, Screenshot (Omasnap) and uuctl, from the packages Tinkero needs. Removing Tinkero takes them away.
- **What a program does itself.** A program you use in both keeps its own files, such as a browser its history and the windows it had open. A browser's own "Set as default" button changes GNOME's default browser, wherever you press it. Tinkero's menu changes only Tinkero's.

`tinkero-provision --remove` takes back what you did not change, and lists what it keeps. It takes out the herdr hooks that Tinkero put in; settings files that herdr made for an agent may stay, empty, and Codex keeps its hooks switched on. It does not change back the theme of VS Code, VS Code Insiders, VSCodium and Cursor: choose another one in those programs yourself, and remove the extension with Tinkero's there too.

## Principles

- Keep the host distro's conventions: dnf, RPM, SELinux enforcing, GDM, GRUB, firewalld, the stock kernel.
- Updates stay `tinkero-update`: `dnf upgrade`, `mise up`, `flatpak update`. Nothing rolls under you.
- Hold what was chosen and own it. A new Omarchy release creates no work.
- The default agent is part of the desktop: it customizes it and builds plugins for it.

## Screen recording

The desktop portal asks what to record, and nothing else. The recorder's authors report that this fails with AMD graphics under Hyprland, and it has not been tried on such a machine here. When the portal fails, the notification offers to record directly, which asks for an administrator's password each time. To record directly always, put `hl.env("OMARCHY_SCREENRECORD_USE_PORTAL", "false")` in `~/.config/hypr/hyprland.lua`.

## Plugins and the lock screen

The bar, the panels and the lock screen are one program, the shell, and the plugins you add run inside it. A plugin that hangs freezes the lock screen with it. So Tinkero asks the shell every 5 seconds whether it still answers. After about 20 seconds without an answer it starts the shell again, without your plugins for the rest of that session, and says so; `omarchy plugin enable ID` turns one on again. If the lid is closed, or the computer suspended, in the half minute after a plugin hung, the screen cannot lock first and the computer sleeps unlocked. When it wakes, the first shell that answers locks the screen, within about a quarter of a minute.

## What the agents panel asks

The agents panel in the bar shows how much of your plans is used. For every agent you are signed in to, it asks that agent's own provider. Every question carries your sign-in there, and nothing of your conversations:

| Agent | Who is asked | What is sent besides the sign-in |
|---|---|---|
| Claude Code | Anthropic, `api.anthropic.com` | Nothing |
| Codex | OpenAI, by Codex's own program, which the panel starts for a moment and which chooses the address | What Codex sends when it starts: it may renew the sign-in and fetch its list of plugins |
| Grok Build | xAI, `cli-chat-proxy.grok.com` | Nothing |
| Cursor | Cursor, `api2.cursor.sh` | The last seven days, as dates, because the token counts come from there too |
| Copilot | GitHub, `api.github.com`, once there is a `~/.copilot` | Nothing. The sign-in is the one of the `gh` command, or a token in `COPILOT_QUOTA_TOKEN`, `GH_TOKEN` or `GITHUB_TOKEN` |
| Muse Code | Meta, `api.meta.ai` | Nothing. The answer holds a key for Muse's models, which Tinkero does not keep |
| Antigravity | Google, by the program `agy`. Without it, or when you signed in to Antigravity in omp, Pi or opencode, the panel asks `daily-cloudcode-pa.googleapis.com` | The Google project that the first answer names. A lapsed sign-in of omp is renewed by `omp usage` |
| opencode, for its Go plan | OpenCode, `opencode.ai` | The id of your workspace, if you signed in to the OpenCode Console. The key is opencode's, Pi's or omp's, or the one in `OPENCODE_API_KEY` or `OPENCODE_GO_API_KEY` |
| Qwen Code | Nobody | |

For an agent without a sign-in nothing is asked. What the panel asks by itself goes only to the address in its row, with the sign-in, also when the answer points elsewhere. Codex's program, `agy` and omp, which the panel starts for this, also contact their own sign-in and plugin servers, which are not listed here. To count tokens the panel also reads the sessions these agents, Pi and omp keep on this computer, and those counts stay here.

It asks at login, every 15 minutes, and when you open the panel. With several accounts of one agent it asks every 3 minutes while the one in use is nearly used up. A provider that cannot be reached is asked again after half a minute. In a terminal in the Tinkero session:

- All off, and the panel with it: `omarchy plugin disable omarchy.agents`. `enable` brings it back.
- One off: `omarchy bar set omarchy.agents providers '{"codex": {"enabled": false}}' --json`. Name every agent you want off in the same command, because the next one replaces it. The names are `claude`, `codex`, `grok`, `cursor`, `copilot`, `muse`, `agy`, `qwen` and `opencode`.
- Less often: `omarchy bar set omarchy.agents refreshIntervalSec 3600 --json` is once an hour.

## The network panel

While the network panel is open, it pings `1.1.1.1` (Cloudflare) and your router every second and a half, to show how fast they answer.

## Dictation

Dictation needs [voxtype](https://github.com/peteonrails/voxtype), which Tinkero does not install. It records the microphone only while you dictate: from `Alt` + `Space` until you press it again, or while you hold the right `Alt` key. As it comes, it turns speech into text on this computer and keeps neither. It downloads the speech model you choose once, when you set it up. Its own settings can change this: they can name a server to send the recordings to, or turn on a history.

## Web searches of Pi

Tinkero gives the agent Pi, if you install it, a web search. Pi sends its web searches to [Exa](https://exa.ai), without an account, unless `SEARXNG_URL`, `TAVILY_API_KEY`, `BRAVE_API_KEY` or `EXA_API_KEY` names another service.

When it starts for the first time, Pi also downloads the program [`fd`](https://github.com/sharkdp/fd), which finds files, from GitHub into `~/.pi/agent/bin`, unless `fd` is installed.

## Branding

Nothing on screen says Omarchy, apart from the attribution. The mark and the wordmark are Tinkero's, still placeholders, and live in `branding/`. Commands, paths and plugin ids keep Omarchy's names, because they are identifiers. Tinkero says that it is built on Omarchy in the About screen, in every plugin's author line and here.

## Wallpapers

Most wallpapers come from [`omarchy-themes-backgrounds`](https://github.com/omacom/omarchy-themes-backgrounds), which is published under the MIT licence and does not say where its pictures come from. The build fetches one pinned commit of it and ships the 74 pictures a person approved, listed in `branding/images.tsv`. Another 20, flat wordmarks, are drawn at build time from Tinkero's own.

## License

MIT. Omarchy and `omarchy-themes-backgrounds` are MIT licensed by their authors; both licences ship in `/usr/share/licenses/tinkero/`.
