# Capture and Sharing

Read this before taking screenshots or screen recordings, extracting text from
the screen, or sharing files with other machines.

## Screenshots

```bash
omarchy screenshot                            # Interactive smart-region flow
omarchy capture screenshot region             # Select a region
omarchy capture screenshot windows            # Pick a window
omarchy capture screenshot fullscreen save    # Full screen, straight to disk (no editor)
omarchy capture screenshot scroll             # Capture and stitch a scrolling region
omarchy screenshot --editor=overlay           # Opt into annotation before output
```

The first argument picks the Omasnap mode (`smart|region|windows|fullscreen|scroll`). By default, a capture saves to disk, copies to the clipboard, and shows a notification with the shot's thumbnail and Open and Edit buttons. Use its Edit button to annotate, or pass `--editor=overlay` or `--editor=window` to edit before output. A second argument of `copy` or `save` sends the screenshot straight to that destination. Saved screenshots land in `~/Pictures/Screenshots` by default (override with `OMASNAP_SCREENSHOT_DIR`; the legacy `OMARCHY_SCREENSHOT_DIR` is also honored by the Tinkero command). Set `[output] autosave = false` in `~/.config/omasnap/omasnap.conf` to disable automatic saving; captures are then only copied and shown in a 10-second preview.

## Screen Recording

```bash
omarchy screenrecord                          # Start; the user picks a screen, window or region
# ...exercise whatever you want on film...
omarchy screenrecord --stop-recording         # Stop; prints the saved path
```

Optional flags: `--with-desktop-audio`, `--with-microphone-audio`,
`--with-webcam` (plus `--webcam-device=` and `--webcam-size=`), and
`--resolution=<size>`. The desktop portal's picker opens first and waits for the
user, so say that it will. `--fullscreen` has no effect with it.
With `--direct`, or `OMARCHY_SCREENRECORD_USE_PORTAL=false`, a region picker opens instead, or
`--fullscreen` records the focused screen, and the user is asked for an
administrator's password each time. That is for a portal that cannot record: the
recorder's authors report it of AMD graphics under Hyprland.
Recordings land in the configured Videos directory (override with
`OMARCHY_SCREENRECORD_DIR`). Resize a live webcam overlay with
`omarchy capture webcam resize <smaller|larger|reset|small|medium|large>`.

If recording fails to start, rerun with `OMARCHY_SCREENRECORD_DEBUG=true` to
collect a log at `$XDG_RUNTIME_DIR/omarchy-screenrecord.log` (or `${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/omarchy-screenrecord.log` without a session runtime directory) worth attaching to a bug
report.

## Text Capture (OCR)

```bash
omarchy capture text    # Select a region; extracted text goes to the clipboard
```

It reads English with `tesseract`. For another language, install its `tesseract-langpack-*` package as [`host.md`](host.md) describes and name it in `OMARCHY_OCR_LANGS`, for example `eng+deu`.

## Sharing Files

These need LocalSend (`localsend` on the PATH), which Tinkero does not install:

```bash
omarchy share clipboard               # Share the clipboard with nearby devices
omarchy share file <path...>          # Share files with nearby devices
omarchy share folder <path>           # Share a folder
```

Shrink large captures before sharing them:

```bash
omarchy transcode [input] [format] [resolution]   # Re-encode pictures/videos for sharing (picker without input)
```
