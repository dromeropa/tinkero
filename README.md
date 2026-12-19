# Tinkero

**A tinkerable desktop for Hyprland, bring your own distro.**

Tinkero is a desktop for Fedora 45 Workstation, installed beside GNOME: Hyprland tiling, a Quickshell shell with panels and plugins, themes, and an agent as part of the desktop. It is made of parts chosen from [Omarchy](https://omarchy.org) v4.6.1, adapted to Fedora and kept in this repository. It does not follow Omarchy's releases: a feature comes in when someone wants it.

It is pronounced tin-KEH-ro. It is deliberately not an "omakase" project: Omarchy is the chef's choice, Tinkero is the kit you cook with.

## Status

**Fedora 45 cannot be installed yet.** The packages build and the desktop runs in a virtual machine ([what was checked](docs/research/tinkero-45-stage-2-vm-check.md)), but the installer, the first setup and the published package come with the next stage. `install.sh` still accepts only Fedora 44, for the older Tinkero 4.0.4.

The [design](docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md) says what is in, what is out, and the stages. [How work lands](docs/guides/workflow.md) is the contribution loop.

## Remove

On a machine with Tinkero 4.0.4: `tinkero-provision --remove`, then `sudo dnf remove tinkero` and `sudo dnf copr remove dromero/tinkero`. Files you changed are listed and kept. Your GNOME session was never touched; logging into it is always a way back.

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
