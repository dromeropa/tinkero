# Tinkero

**A tinkerable desktop for Hyprland, bring your own distro.**

Tinkero is a desktop for Fedora 45 Workstation, installed beside GNOME: Hyprland tiling, a Quickshell shell with panels and plugins, themes, and an agent as part of the desktop. It is made of parts chosen from [Omarchy](https://omarchy.org) v4.6.1, adapted to Fedora and kept in this repository. It does not follow Omarchy's releases: a feature comes in when someone wants it.

It is pronounced tin-KEH-ro. It is deliberately not an "omakase" project: Omarchy is the chef's choice, Tinkero is the kit you cook with.

## Status

**Tinkero 45 is not published yet.** The packages build, and the desktop runs in a virtual machine ([what was checked](docs/research/tinkero-45-stage-2-vm-check.md)). Until the `tinkero` package for Fedora 45 is in the [COPR](https://copr.fedorainfracloud.org/coprs/dromero/tinkero/), Fedora's service for packages made by its users, the command under Install does not work: the tag `v45.0` does not exist, and the script stops before it changes anything.

Tinkero 4.0.4, for Fedora 44, is no longer developed. Remove it as described under Remove, then delete `/etc/tmpfiles.d/tinkero-lockout-USER.conf`, where USER is your login name.

The [design](docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md) says what is in, what is out, and the stages. [How work lands](docs/guides/workflow.md) is the contribution loop.

## Install

You need Fedora 45 Workstation on an x86_64 computer, with its own login screen (GDM), and an account that may use `sudo`. In a terminal, as yourself and not as root:

```bash
curl -fsSLO https://raw.githubusercontent.com/dromeropa/tinkero/v45.0/install.sh
bash install.sh
```

The script first checks the computer and changes nothing. Then it shows what it will do and asks, twice: before it adds the repository and the packages, and before it writes settings into your home folder. `sudo` asks for your password, and `dnf` shows its own list and asks too. A settings file you already have is never overwritten.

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

A coding agent is installed from the menu, under Install > AI > CLI. The default browser, terminal and editor are under Setup > Defaults, and count in Tinkero only. Your own keys go into `~/.config/hypr/bindings.lua`.

If something goes wrong, log into GNOME: it is as you left it. After a crash, Hyprland starts once in a safe mode without your settings; `Super` + `M` leaves it.

## Update

Run `tinkero-update` in a terminal, or choose Update > Packages in the menu. It updates Fedora's packages with Tinkero's among them, the tools that mise installed, and your Flatpaks. Then log out and in: the first login after an update brings your settings up to date. A file you changed is kept; `tinkero-provision` in a terminal names those whose default has changed.

## More than one user

Everybody with an account on the computer can choose Tinkero at the login screen. Their first Tinkero login sets up their settings by itself and keeps the files they already have. Two things are left to do once for each person besides the one who ran `install.sh`:

- **An administrator** runs `sudo tinkero-pam-sync --tally USER`, where USER is the other person's login name. Without it the lock screen does not count that person's wrong passwords, so it never makes anyone wait after ten of them.
- **That person** runs `tinkero-provision` in a terminal and answers yes. This adds one line to their `~/.bashrc`, which gives bash Tinkero's setup in a Tinkero session. Everything else works without it.

## Remove

Log into GNOME first. Then, in this order:

1. Every person who used Tinkero runs `tinkero-provision --remove`. It comes first because the command goes away with the package.
2. An administrator runs `sudo dnf remove tinkero` and `sudo dnf copr remove dromero/tinkero`.

What stays in a home folder: settings files you changed, which the command lists, `~/Work`, themes you added, and the agents and other tools that mise installed, with their commands in `~/.local/bin`. Programs you installed from the menu stay too. They are yours to delete.

## What Tinkero shares with GNOME

Both desktops use the same home folder and the same computer. Tinkero keeps its own settings where GNOME does not look: launchers, default apps, the terminal, fonts, the glassy look and the compose sequences (`~/.config/omarchy/XCompose`, unless you have a `~/.XCompose`) belong to its session. A power profile chosen in Tinkero goes back to the one from before when the session ends. This is shared on purpose:

- **Settings of programs you use in both.** btop, tmux, starship, alacritty, kitty, ghostty, foot, lazygit, herdr, opencode and Fcitx get Tinkero's settings, only where you have none. So tmux, for one, then behaves this way in a GNOME terminal too, and a font or text size chosen in Tinkero's menu also changes these terminals in GNOME.
- **The theme in other programs.** Claude Code, Pi, herdr, btop, tmux, Fcitx and the terminals get a file with the colours of Tinkero's theme. VS Code, VS Code Insiders, VSCodium and Cursor are switched to it in their own settings, and get an extension with the theme; the toggles `skip-vscode-theme-changes`, `skip-vscode-insiders-theme-changes`, `skip-codium-theme-changes` and `skip-cursor-theme-changes` (`omarchy toggle NAME`) leave them alone.
- **What the agents use.** The links to Tinkero's skills, `~/.agents/AGENTS.md` and the links to it, the launchers of installed agents (hidden in GNOME), and the programs mise installs, with their commands in `~/.local/bin`. Installing Pi, omp, Claude Code, Codex, Grok, Copilot, opencode, Antigravity or Cursor also puts herdr's hooks into that agent's own settings, so that herdr can show its state and resume it.
- **`~/Work`**, and one line in `~/.bashrc` that does something only in a Tinkero session.
- **The computer's own switches.** Volume, sound device, brightness, Wi-Fi, Bluetooth, a battery limit and a fingerprint are the computer's, whichever desktop you set them in.
- **Reminders.** One that comes due after you changed to GNOME shows there.
- **What a program does itself.** A browser's own "Set as default" button changes GNOME's default browser, wherever you press it. Tinkero's menu changes only Tinkero's.

`tinkero-provision --remove` takes back what you did not change, and lists what it keeps. It takes out the herdr hooks that Tinkero put in; settings files that herdr made for an agent may stay, empty, and Codex keeps its hooks switched on. The theme of VS Code, VS Code Insiders, VSCodium and Cursor is changed back in those programs, where the extension with it is removed too.

## Principles

- Keep the host distro's conventions: dnf, RPM, SELinux enforcing, GDM, GRUB, firewalld, the stock kernel.
- Updates stay `tinkero-update`: `dnf upgrade`, `mise up`, `flatpak update`. Nothing rolls under you.
- Hold what was chosen and own it. A new Omarchy release creates no work.
- The default agent is part of the desktop: it customizes it and builds plugins for it.

## Screen recording

The desktop portal asks what to record, and nothing else. The recorder's authors report that this fails with AMD graphics under Hyprland, and it has not been tried on such a machine here. When the portal fails, the notification offers to record directly, which asks for an administrator's password each time. To record directly always, put `hl.env("OMARCHY_SCREENRECORD_USE_PORTAL", "false")` in `~/.config/hypr/hyprland.lua`.

## Web searches of Pi

Tinkero gives the agent Pi, if you install it, a web search. Pi sends its web searches to [Exa](https://exa.ai), without an account, unless `SEARXNG_URL`, `TAVILY_API_KEY`, `BRAVE_API_KEY` or `EXA_API_KEY` names another service.

## Branding

Nothing on screen says Omarchy, apart from the attribution. The mark and the wordmark are Tinkero's, still placeholders, and live in `branding/`. Commands, paths and plugin ids keep Omarchy's names, because they are identifiers. Tinkero says that it is built on Omarchy in the About screen, in every plugin's author line and here.

## Wallpapers

Most wallpapers come from [`omarchy-themes-backgrounds`](https://github.com/omacom/omarchy-themes-backgrounds), which is published under the MIT licence and does not say where its pictures come from. The build fetches one pinned commit of it and ships the 74 pictures a person approved, listed in `branding/images.tsv`. Another 20, flat wordmarks, are drawn at build time from Tinkero's own.

## License

MIT. Omarchy and `omarchy-themes-backgrounds` are MIT licensed by their authors; both licences ship in `/usr/share/licenses/tinkero/`.
