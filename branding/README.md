# Branding inputs

The pictures and marks that used to show Omarchy are generated at build time from this
directory (design spec 4.13). The words are changed once, in the files under `desktop/`, and
`ci/gate-branding` keeps them that way.
Identifiers (`omarchy-*` commands, paths, plugin ids, the font family name) keep upstream's names.

| File | Used for | Constraints |
|---|---|---|
| `mark.svg` | the glyph at `U+E900` of the icon font (the bar's menu button, the "Packages" row), `icon.png` | one SVG with a `viewBox`; `<path>` and the basic shapes (`rect`, `circle`, `ellipse`, `polygon`, `line`); no `transform` attributes (flatten them first); `fill="currentColor"`; monochrome, the shell colours it |
| `wordmark.svg` | the flat wallpapers (`backgrounds/tinkero.png`, rendered in the theme's accent on its background), `logo.svg` | same rules; `currentColor` is replaced by the accent before rendering |
| `icon.txt` | the About screen's logo (seeded to `~/.config/omarchy/branding/about.txt`) | at most 54 columns by 26 rows |
| `logo.txt` | the screensaver and the floating-terminal presentation screens | at most 26 rows; width is free |
| `images.tsv` | every picture of the pinned wallpapers (`versions.lock`), each with a person's verdict: `keep`, `regenerate` (a flat wordmark, rendered anew), `delete`, or `review` (not looked at yet; the build refuses it) | regenerate the rows with `branding/inventory-images`, look at the images with `branding/contact-sheet` |

The tools (`rebuild-font`, `render-wallpapers`) are run by
`build/install-desktop` and never carry a verdict of their own.

## The artwork is a placeholder

`mark.svg` is a block "T" and `wordmark.svg` is "TINKERO" in block letters; the two text files
are the same shapes in block characters. To replace them with the real mark:

1. Drop in `mark.svg` and `wordmark.svg` (constraints above).
2. Regenerate the text renderings with Omarchy's own tool, `omarchy-transcode-ascii` (not held
   here: run it from an Omarchy v4.6.1 tree; needs ImageMagick):

   ```bash
   omarchy-transcode-ascii branding/mark.svg branding/icon.txt --width 54 --height 26 --mode block
   omarchy-transcode-ascii branding/wordmark.svg branding/logo.txt --width 82 --height 10 --mode block
   ```

3. `./dev gates`: the font, the wallpapers, `icon.png` and `logo.svg` are rendered from the
   SVGs at build time. Nothing else changes.

## Reviewing wallpapers

The wallpapers are one commit of `omarchy-themes-backgrounds`, pinned in `versions.lock`. They are
not in this repository: `build/fetch-wallpapers` downloads the archive into `.cache/`, and
`build/wallpapers` installs the pictures that have a `keep` row. After a new pin:

```bash
archive=$(build/fetch-wallpapers)
branding/inventory-images "$archive" branding/images.tsv    # new or changed pictures become "review"
build/wallpapers unpack "$archive" .cache/look              # a folder that does not exist yet
branding/contact-sheet .cache/look .cache/wallpapers.jpg    # look at them
```

A picture that only moved is `review` too: compare its checksum with the old row's. Then edit the
`review` rows: `keep` for an image with nothing branded, `regenerate` for a flat wordmark on a
plain background (the name must contain `omarchy`; the theme's `colors.toml` supplies the
colours), `delete` for anything else that shows upstream's or a company's marks. `./dev gates`
looks at every picture the payload has under `themes/`. A theme needs no preview of its own: the
picker shows its first wallpaper.
