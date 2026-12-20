# Apps: Defaults, Launchers, and Installing

Read this before changing which app opens something, adding a launcher for a terminal program, or installing or removing software.

## Default Applications

| Role | Change it with |
|------|----------------|
| Terminal (foot, unless changed) | `omarchy default terminal <alacritty\|foot\|ghostty\|kitty>` |
| Browser | `omarchy default browser <chromium\|chrome\|brave\|brave-origin\|edge\|firefox\|zen\|ladybird>` |
| Editor (GUI and `$EDITOR`) | `omarchy default editor <code\|cursor\|zed\|sublime_text\|helix\|vim\|emacs\|nvim>` |
| Dictation | `omarchy default dictation voxtype` |
| Coding agent | `omarchy default agent <claude\|codex\|opencode\|pi\|...>` |
| Files | `omarchy cmd set default app <app>.desktop inode/directory`, and rebind Super+Shift+F, which always opens Files (Nautilus) |
| Images, video, music, PDF | `omarchy cmd set default app <app>.desktop <mimetype>...` |
| Email links | `omarchy cmd set default app <app>.desktop x-scheme-handler/mailto` |

Each `omarchy default` command prints the current choice when run without an argument. The terminal, browser, and editor choices are also in the menu under Setup > Defaults, which lists the ones that are installed. `omarchy default` sets a program that is already installed and says so when it is not; only `omarchy default agent <name>` installs a missing one. The terminal is reached through `xdg-terminal-exec` (`$TERMINAL`), and every editor through `omarchy-launch-editor` (`$EDITOR`), so bindings and scripts that use those follow the choice.

These choices are for the Tinkero session only. They go to `~/.config/hyprland-mimeapps.list` and `~/.config/hyprland-xdg-terminals.list`, which no other desktop reads. A type or a terminal that is not set there follows `~/.config/mimeapps.list` and `~/.config/xdg-terminals.list`, which GNOME reads too. Do not use `xdg-mime default` or `xdg-settings set` here: they write to GNOME's list. With no editor chosen and no Neovim installed, a text file opens in the program GNOME would use, and in `vi` in a terminal.

`omarchy menu keybindings --print` shows which apps have hotkeys.

## Launchers for Terminal Programs

A terminal program gets an entry of its own in the app launcher from a `.desktop` file in `~/.local/share/applications/`. This one opens it in a floating window; with `--app-id=TUI.tile` it opens tiled:

```ini
[Desktop Entry]
Type=Application
Name=Disk Usage
Exec=xdg-terminal-exec --app-id=TUI.float -e ncdu
Icon=utilities-terminal
Terminal=false
OnlyShowIn=Hyprland;
```

Without the line `OnlyShowIn=Hyprland;` GNOME lists such a launcher too. Tinkero's own launchers are in `/usr/share/tinkero/session/applications/`, which only its session looks in; a file of the same name in `~/.local/share/applications/` takes the place of one.

`omarchy tui remove "Disk Usage"` deletes it again; without a name it asks which. To put a terminal program on a key, use the `{ tui = ... }` binding form in [`hyprland.md`](hyprland.md).

## Installing and Removing Software

```bash
omarchy pkg add <name...>         # Packages the desktop itself asks for, by the names it uses
omarchy pkg drop <name...>        # Remove them
omarchy install ai cli <agent>    # A coding agent: claude, codex, opencode, pi, ...
```

`omarchy pkg add` says so when it does not know a name. Then, and for everything else, install with `dnf` or Flatpak as [`host.md`](host.md) describes.
