#!/bin/bash
# branding/render-wallpapers, branding/contact-sheet, the branding step of build/install-desktop and
# the wordmark check of ci/gate-branding, against fixtures.
# Needs ImageMagick and python3-fonttools; without them the file skips itself (CI has both).
source "$(dirname "$0")/lib.sh"
if ! command -v magick >/dev/null || ! python3 -c 'import fontTools' 2>/dev/null; then
  echo "1..0 # skip ImageMagick and python3-fonttools are needed (sudo dnf install ImageMagick python3-fonttools)"; exit 0
fi
d=$(mktmp); B=$ROOT/branding
export TINKERO_WALLPAPER_SIZE=384x216   # full size takes seconds a picture; one case below uses it
tree() { mkdir -p "$1"; printf 'accent = "#7AA2F7"\nbackground = "#1a1b26"\n' > "$1/colors.toml"; }
t=$d/tree; th=$t/themes/tokyo; nb=$t/themes/bare; own=$t/themes/own
tree "$th"; tree "$nb"; tree "$own"; printf 'accent = "#FF9F0A"\nbackground = "#1c1c1e"\n' > "$nb/colors.toml"
mkdir "$th/backgrounds" "$own/backgrounds"
magick -size 16x9 xc:red "$th/backgrounds/1-keep.png"; cp "$th/backgrounds/1-keep.png" "$own/backgrounds/"
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 10"><rect fill="currentColor" width="40" height="10"/></svg>\n' > "$d/wordmark.svg"
tsv=$d/images.tsv
printf '# rows\nthemes/tokyo/backgrounds/%s\t0\t%s\n' > "$tsv" 1-keep.png keep
printf 'themes/tokyo/backgrounds/%s\t0\t%s\n' omarchy.webp regenerate 3-omarchy.webp regenerate 2-gone.jpg delete >> "$tsv"
snapshot() { find "$t/themes" -type f | sort | tr '\n' ' '; }
render() { out=$("$B/render-wallpapers" "$t" "$tsv" "$d/wordmark.svg" 2>&1) && rc=0 || rc=$?; }
before=$(snapshot)

# 1. refusals leave the tree untouched
cp "$th/colors.toml" "$d/colors.bak"; printf 'background = "#1a1b26"\n' > "$th/colors.toml"; render
assert_eq "$rc" 1 "render: a theme without an accent is refused before anything is written"
assert_contains "$out" "themes/tokyo/colors.toml: no 6-digit hex 'accent'" "render: and says which key"
cp "$d/colors.bak" "$th/colors.toml"; echo 'mode = "dark"' > "$nb/colors.toml"; render
assert_eq "$rc" 1 "render: so is one that has no picture and no colours"
assert_contains "$out" "themes/bare/colors.toml: no 6-digit hex 'accent'" "render: and named"
printf 'accent = "#FF9F0A"\nbackground = "#1c1c1e"\n' > "$nb/colors.toml"
sed 's/3-omarchy/3-other/' "$tsv" > "$d/odd.tsv"
out=$("$B/render-wallpapers" "$t" "$d/odd.tsv" "$d/wordmark.svg" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: a regenerate row that is not named for upstream is refused"
out=$(TINKERO_WALLPAPER_SIZE=big "$B/render-wallpapers" "$t" "$tsv" "$d/wordmark.svg" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: a size that is not WIDTHxHEIGHT is refused"
assert_eq "$(snapshot)" "$before" "render: nothing written after the refusals"

# 2. success
render
assert_eq "$rc" 0 "render: exit 0"; assert_contains "$out" "3 wordmark(s)" "render: the summary"
assert_eq "$(cd "$t/themes" && find . -type f -name '*.png' | sort | paste -sd' ')" \
  "./bare/backgrounds/tinkero.png ./own/backgrounds/1-keep.png ./tokyo/backgrounds/1-keep.png ./tokyo/backgrounds/3-tinkero.png ./tokyo/backgrounds/tinkero.png" \
  "render: one for each regenerate row, with its number, and one for the theme without a picture"
assert_eq "$(magick identify -format '%w %h' "$th/backgrounds/tinkero.png")" "384 216" "render: in the size asked for"
assert_eq "$(magick "$th/backgrounds/tinkero.png" -format '%[hex:p{1,1}]' info: | cut -c1-6 | tr '[:upper:]' '[:lower:]')" "1a1b26" "render: the corner is the theme background"
colours() { magick "$1" -format %c histogram:info:- | sort -rn | head -n2 | grep -oE '#[0-9A-Fa-f]{6}' | tr '[:upper:]' '[:lower:]' | sort | paste -sd' '; }
assert_eq "$(colours "$th/backgrounds/tinkero.png")" "#1a1b26 #7aa2f7" "render: the two most frequent colours are the background and the accent"
assert_eq "$(colours "$nb/backgrounds/tinkero.png")" "#1c1c1e #ff9f0a" "render: each theme in its own"
t3=$d/tree3; tree "$t3/themes/one"; : > "$d/empty.tsv"
env -u TINKERO_WALLPAPER_SIZE "$B/render-wallpapers" "$t3" "$d/empty.tsv" "$d/wordmark.svg" >/dev/null 2>&1
assert_eq "$(magick identify -format '%w %h' "$t3/themes/one/backgrounds/tinkero.png" 2>&1)" "3840 2160" "render: 3840 by 2160 when no size is asked for"

# 3. the contact sheet
out=$("$B/contact-sheet" "$t" "$d/sheet.jpg" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "sheet: renders"
assert_eq "$(magick identify -format '%m' "$d/sheet.jpg")" JPEG "sheet: in the format its name asks for"
assert_contains "$out" "5 wallpapers on $d/sheet.jpg" "sheet: counts the wallpapers"

# 4. the desktop's own command, for a theme that a person made without a picture
mkdir -p "$d/omarchy" "$d/home"; cp "$B/wordmark.svg" "$d/omarchy/logo.svg"
made=$d/made; tree "$made"
out=$(env -i HOME="$d/home" PATH="$ROOT/desktop/bin:/usr/bin:/bin" OMARCHY_PATH="$d/omarchy" "$ROOT/desktop/bin/omarchy-theme-bg-generate" "$made" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "bg-generate: exit 0"
assert_eq "$(cd "$made" && find . -type f | sort | paste -sd' ')" "./backgrounds/tinkero.png ./colors.toml" "bg-generate: writes tinkero.png and nothing else"
env -u TINKERO_WALLPAPER_SIZE "$B/render-wallpapers" "$t3" "$d/empty.tsv" "$B/wordmark.svg" >/dev/null 2>&1   # has a picture: nothing new
rm "$t3/themes/one/backgrounds/tinkero.png"; env -u TINKERO_WALLPAPER_SIZE "$B/render-wallpapers" "$t3" "$d/empty.tsv" "$B/wordmark.svg" >/dev/null 2>&1
assert_eq "$(magick compare -metric AE "$made/backgrounds/tinkero.png" "$t3/themes/one/backgrounds/tinkero.png" null: 2>&1 | cut -d' ' -f1)" 0 "bg-generate: the same picture as the build's wordmark"
sed -i 's|^accent = .*|accent = "rgb(122 162 247 / 100%)"|' "$made/colors.toml"; rm -r "$made/backgrounds"
out=$(env -i HOME="$d/home" PATH="$ROOT/desktop/bin:/usr/bin:/bin" OMARCHY_PATH="$d/omarchy" "$ROOT/desktop/bin/omarchy-theme-bg-generate" "$made" 2>&1) && rc=0 || rc=$?
assert_eq "$rc:$(find "$made/backgrounds" -type f 2>/dev/null | wc -l)" "0:1" "bg-generate: an accent may hold a slash"

# 5. install-desktop's branding step, on a fixture root that has branding/
r=$("$ROOT/tests/fixtures/make-root.sh" "$d/root"); src=$r/desktop
python3 - "$src/default/fonts/omarchy/omarchy.ttf" <<'PY'
import sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
def square(x0, y0, x1, y1):
    p = TTGlyphPen(None); p.moveTo((x0, y0)); p.lineTo((x0, y1)); p.lineTo((x1, y1)); p.lineTo((x1, y0)); p.closePath(); return p.glyph()
fb = FontBuilder(1024, isTTF=True)
fb.setupGlyphOrder([".notdef", "omarchy", "pi"]); fb.setupCharacterMap({0xE900: "omarchy", 0xE901: "pi"})
fb.setupGlyf({".notdef": TTGlyphPen(None).glyph(), "omarchy": square(0, 0, 1024, 1024), "pi": square(64, 64, 960, 960)})
fb.setupHorizontalMetrics({".notdef": (1024, 0), "omarchy": (1024, 0), "pi": (1024, 64)}); fb.setupHorizontalHeader(ascent=1024, descent=0)
fb.setupNameTable({"familyName": "omarchy", "styleName": "Regular"}); fb.setupOS2(); fb.setupPost(); fb.save(sys.argv[1])
PY
mkdir -p "$src/themes/tokyo" "$r/branding"
cp "$th/colors.toml" "$src/themes/tokyo/"
cp "$B"/{rebuild-font,render-wallpapers,mark.svg} "$r/branding/"
"$ROOT/tests/fixtures/make-archive.py" "$d/w.tar.gz" LICENSE=licence tokyo/1-sea.webp=sea tokyo/omarchy.webp=mark
row() { printf 'themes/tokyo/backgrounds/%s\t%s\t%s\n' "$1" "$(printf '%s' "$2" | sha256sum | cut -d' ' -f1)" "$3"; }
{ row 1-sea.webp sea keep; row omarchy.webp mark regenerate; } > "$r/branding/images.tsv"
printf 'wallpapers_commit=%040d\nwallpapers_sha256=%s\n' 0 "$(sha256sum < "$d/w.tar.gz" | cut -d' ' -f1)" >> "$r/versions.lock"
export TINKERO_ROOT=$r TINKERO_WALLPAPERS=$d/w.tar.gz
out=$(TINKERO_WALLPAPERS='' "$ROOT/build/install-desktop" "$d/dest" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "install: without the wallpapers it stops"; assert_contains "$out" "run build/fetch-wallpapers" "install: and says what to run"
echo tampered > "$d/other.tar.gz"
out=$(TINKERO_WALLPAPERS=$d/other.tar.gz "$ROOT/build/install-desktop" "$d/dest" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "install: another archive is refused"; assert_contains "$out" "checksum mismatch" "install: and says so"
assert_no_path "$d/dest" "install: nothing is written before the archive is verified"
cp "$d/wordmark.svg" "$r/branding/"; echo 'T logo' > "$r/branding/logo.txt"; echo 'T icon' > "$r/branding/icon.txt"
out=$("$ROOT/build/install-desktop" "$d/dest" 2>&1) && rc=0 || rc=$?
o=$d/dest/usr/share/omarchy
assert_eq "$rc" 0 "install: the branding step runs on a root with branding/"
mark() { python3 -c 'from fontTools.ttLib import TTFont; import sys; g=TTFont(sys.argv[1])["glyf"]["omarchy"]; print(g.numberOfContours, g.xMin)' "$1" 2>&1; }
assert_eq "$(mark "$d/dest/usr/share/fonts/omarchy/omarchy.ttf")" "1 148" "install: the shipped font carries the mark at U+E900"
assert_eq "$(mark "$o/default/fonts/omarchy/omarchy.ttf")" "1 148" "install: the tree's copy too"
assert_eq "$(cd "$o/themes/tokyo/backgrounds" && printf '%s ' *)" "1-sea.webp tinkero.png " "install: the theme has its reviewed picture and a wordmark"
assert_eq "$(cat "$d/dest/usr/share/licenses/tinkero/LICENSE.omarchy-themes-backgrounds" 2>&1)" licence "install: the wallpapers' licence ships"
assert_eq "$(cat "$o/logo.txt" "$o/icon.txt" 2>/dev/null)" $'T logo\nT icon' "install: logo.txt and icon.txt come from branding/"
if cmp -s "$d/wordmark.svg" "$o/logo.svg"; then ok "install: logo.svg is the wordmark"; else not_ok "install: logo.svg is the wordmark"; fi
assert_eq "$(magick identify -format '%w %h %m' "$o/icon.png" 2>/dev/null)" "300 300 PNG" "install: icon.png rendered from the mark"

# 6. the gate takes a wordmark only when it is one: the name alone is not enough
: > "$d/allow"
gate() { out=$("$ROOT/ci/gate-branding" "$d/dest" "$r/branding/images.tsv" "$d/allow" 2>&1) && rc=0 || rc=$?; }
gate; assert_eq "$rc" 0 "gate: a rendered wordmark passes"; assert_contains "$out" "1 wordmark(s)" "gate: and is counted"
w=$o/themes/tokyo/backgrounds/tinkero.png; cp "$w" "$d/w.bak"
magick -size 64x36 gradient:red-blue "$w"
gate; assert_eq "$rc" 1 "gate: another picture under the wordmark's name fails"
assert_contains "$out" "not a wordmark in the theme's colours: themes/tokyo/backgrounds/tinkero.png" "gate: and is named"
cp "$d/w.bak" "$o/themes/tokyo/backgrounds/2-tinkero.png"; cp "$d/w.bak" "$w"
gate; assert_contains "$out" "no row in $r/branding/images.tsv: themes/tokyo/backgrounds/2-tinkero.png" "gate: a wordmark under a name nothing renders fails"
rm "$o/themes/tokyo/backgrounds/2-tinkero.png"
mkdir -p "$o/themes/tinkero-t/backgrounds"; cp "$o/themes/tokyo/colors.toml" "$o/themes/tinkero-t/"
cp "$d/w.bak" "$o/themes/tinkero-t/backgrounds/3-tinkero.png"
{ cat "$r/branding/images.tsv"; printf 'themes/tinkero-t/backgrounds/3-omarchy.webp\t0\tregenerate\n'; } > "$d/images2.tsv"
out=$("$ROOT/ci/gate-branding" "$d/dest" "$d/images2.tsv" "$d/allow" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "gate: a file rendered for a regenerate row passes, in a theme named for Tinkero too"
assert_contains "$out" "2 wordmark(s)" "gate: and the summary counts the wordmarks"
rm -rf "$d"; finish
