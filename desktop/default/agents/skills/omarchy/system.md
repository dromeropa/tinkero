# System: Environment, Toggles, Hardware, and Agents

Read this before setting environment variables or changing idle, power, network, audio, security, agent, or dictation behavior.

## Environment Variables and Shell Setup

- Shell aliases, functions, and exports for terminals go in `~/.bashrc`. Updates never overwrite it.
- Variables the whole desktop should see go in a file in `~/.config/uwsm/env.d/` (e.g. `~/.config/uwsm/env.d/20-mine`, with `export NAME=value` lines). They take effect at the next login. These files run before the desktop starts, so a shell error in one sends the user back to the login screen: keep the syntax plain, and tell the user that moving the file out of `env.d` undoes it.
- Tinkero's own session defaults (`TERMINAL=xdg-terminal-exec`, `EDITOR="omarchy-launch-editor --inline"`, and so on) are in `$OMARCHY_PATH/default/uwsm/default`; override them in `~/.config/uwsm/env.d/`.
- A file there that replaces `XDG_DATA_DIRS` drops Tinkero's launchers and default terminal from the session. Put a folder in front of it instead: `export XDG_DATA_DIRS="/my/folder:$XDG_DATA_DIRS"`.

## Toggles

```bash
omarchy toggle idle [stay-awake|allow-idle|status]   # Keep the machine awake (Super+Ctrl+I)
omarchy toggle notification silencing                # Do not disturb
omarchy toggle nightlight                            # Warm the screen now
omarchy toggle screensaver                           # Screensaver on idle
omarchy toggle crash-capture                         # "Process crashed" notifications
omarchy crash mute <program> [on|off]                # ...for one program only
```

A scheduled night light needs hyprsunset running from login: set the profiles in `~/.config/hypr/hyprsunset.conf`, add `o.launch_on_start("hyprsunset")` to `~/.config/hypr/autostart.lua`, then `omarchy restart hyprsunset` to start it now.

## Power and Sleep

```bash
omarchy powerprofiles list
omarchy powerprofiles set [autodetect|ac|battery] [power-saver|balanced|performance]  # Remembered per power source
omarchy battery limit [on|off|once|status]     # Stop charging at 80%, where the laptop supports it
```

Idle and lock timing is in [`shell.md`](shell.md).

## Network, Bluetooth, and Audio

Network and Bluetooth panels are on Super+Ctrl+N and Super+Ctrl+B, and `nmcli` works for anything they don't cover.

```bash
omarchy network band [auto|2.4|5|6]          # Pin the Wi-Fi band
omarchy bluetooth power <on|off|toggle>
omarchy audio output switch                  # Next output, keeping mute
omarchy audio input mute                     # Mute or unmute the microphone
omarchy restart audio                        # When one gets stuck; also: restart bluetooth, restart wifi
```

`omarchy network password <interface>` prints the Wi-Fi password. Leave it to the user, in a terminal of their own: what you read goes to your provider.

DNS is set per connection in GNOME Settings or with `nmcli`; see [`host.md`](host.md).

## Security

```bash
omarchy setup security fingerprint     # Enroll a finger: lock screen, login, sudo and polkit
omarchy remove security fingerprint    # Stop asking for it, everywhere
```

Both change the whole computer, GNOME's login screen included, and ask for a password: run them in a terminal the user can see. [`host.md`](host.md) says what they change.

## Updates and Recovery

Update with `tinkero-update`, in a terminal the user can see: it runs `sudo dnf upgrade --refresh`, then updates the tools `mise` manages and the installed Flatpaks, and asks before it changes packages. [`host.md`](host.md) covers package history and how to restore the packaged defaults.

## AI Agents and Dictation

- `omarchy default agent <name>` picks the coding agent that `omarchy agent` and the bar's agents panel use. Personal rules for every agent go in `~/.agents/AGENTS.md` (`omarchy agent instructions --edit`).
- `omarchy agent account list|add|use|rename|remove` manages Claude, Codex and Grok subscription accounts, and `omarchy agent account threshold` sets when to offer a change to the next one.
- `omarchy agent resume set [--agent <name>] [--session <id>|--continue] [--dir <path>] [--prompt <text>|--prompt-file <path>]` arms a one-shot resume that reopens the coding agent on the next login and disarms itself automatically (`status` inspects it, `off` cancels it). Pass `--session <id>` when you know your current session/conversation ID, `--continue` to rejoin the latest session in `--dir` (supported for `agy`, `claude`, `codex`, `pi`, and `opencode`), or omit both to open a fresh session with a concrete handoff prompt; if the agent needs another reboot, arm it again. The agent reopens only at the first Tinkero login (not GNOME) after a restart, and only within 12 hours of arming; later the resume is dropped.
- Dictation uses Voxtype, and its keys exist only while `voxtype` is installed: Alt+Space, or hold Right Alt to talk. `omarchy voxtype model` picks the speech model and `omarchy voxtype config` opens its settings.
