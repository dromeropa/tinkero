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
# one theme: a flat wordmark wallpaper, a numbered one, a keeper and one to delete
t=$d/tree; th=$t/themes/tokyo; mkdir -p "$th/backgrounds"
printf 'accent = "#7AA2F7"\nbackground = "#1a1b26"\n' > "$th/colors.toml"
magick -size 64x36 xc:'#1a1b26' "$th/backgrounds/omarchy.png"
magick -size 32x18 xc:'#1a1b26' "$th/backgrounds/3-omarchy.png"
magick -size 16x9 xc:red "$th/backgrounds/1-keep.png"
magick -size 16x9 xc:blue "$th/backgrounds/2-gone.jpg"
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 10"><rect fill="currentColor" width="40" height="10"/></svg>\n' > "$d/wordmark.svg"
tsv=$d/images.tsv; "$B/inventory-images" "$t" "$tsv" >/dev/null
verdict() { sed -i "s|^\(themes/tokyo/backgrounds/$1\t[0-9a-f]*\t\)[a-z]*$|\1$2|" "$tsv"; }
snapshot() { find "$t/themes" -type f | sort | tr '\n' ' '; }
render() { "$B/render-wallpapers" "$t" "$tsv" "$d/wordmark.svg" 2>&1; }
before=$(snapshot)

# 1. refusals leave the tree untouched
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: unreviewed rows are refused"
assert_contains "$out" "not reviewed yet: themes/tokyo/backgrounds/1-keep.png" "render: and named"
assert_eq "$(snapshot)" "$before" "render: nothing written on refusal"
verdict omarchy.png regenerate; verdict 3-omarchy.png regenerate; verdict 1-keep.png keep; verdict 2-gone.jpg delete
magick -size 16x9 xc:green "$th/backgrounds/4-extra.png"
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: a wallpaper without a row is refused"
assert_contains "$out" "no row" "render: and named"
rm "$th/backgrounds/4-extra.png"
# back the keeper up and restore it by copy: a PNG written anew by magick carries creation-date
# chunks, so re-rendering it in a later second changes its bytes and its sha256
cp "$th/backgrounds/1-keep.png" "$d/keep.bak"; magick -size 16x9 xc:yellow "$th/backgrounds/1-keep.png"
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: a changed keeper is refused"
assert_contains "$out" "changed since it was reviewed" "render: and named"
cp "$d/keep.bak" "$th/backgrounds/1-keep.png"
printf 'themes/tokyo/backgrounds/ghost.png\t0000\tkeep\n' >> "$tsv"
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: a row without a file is refused"
assert_contains "$out" "row without a file" "render: and named"
sed -i '/ghost.png/d' "$tsv"
cp "$th/colors.toml" "$d/colors.bak"; printf 'background = "#1a1b26"\n' > "$th/colors.toml"
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 1 "render: a theme without an accent is refused before anything is written"
assert_contains "$out" "no 6-digit hex 'accent'" "render: and says which key"
cp "$d/colors.bak" "$th/colors.toml"
assert_eq "$(snapshot)" "$before" "render: still nothing written after the refusals"

# 2. success
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 0 "render: exit 0 once every row is decided"
assert_contains "$out" "4 wallpapers: 1 kept, 2 regenerated, 1 deleted" "render: the summary"
assert_no_path "$th/backgrounds/omarchy.png" "render: the flat source is gone"
assert_no_path "$th/backgrounds/2-gone.jpg" "render: the delete row is gone"
assert_file "$th/backgrounds/1-keep.png" "render: the keeper stays"
assert_file "$th/backgrounds/3-tinkero.png" "render: a numbered source keeps its number"
assert_eq "$(magick identify -format '%w %h' "$th/backgrounds/tinkero.png")" "64 36" "render: the source's pixel size"
assert_eq "$(magick "$th/backgrounds/tinkero.png" -format '%[hex:p{1,1}]' info: | cut -c1-6 | tr '[:upper:]' '[:lower:]')" "1a1b26" "render: the corner is the theme background"
top=$(magick "$th/backgrounds/tinkero.png" -format %c histogram:info:- | sort -rn | head -n2 | grep -oE '#[0-9A-Fa-f]{6}' | tr -d '#' | tr '[:upper:]' '[:lower:]' | sort | tr '\n' ' ')
assert_eq "$top" "1a1b26 7aa2f7 " "render: the two most frequent colours are the background and the accent"

# 3. the contact sheet
out=$("$B/contact-sheet" "$t" "$d/sheet.png" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "sheet: renders"
assert_eq "$(magick identify -format '%m' "$d/sheet.png")" PNG "sheet: a PNG"
assert_contains "$out" "3 wallpapers on $d/sheet.png" "sheet: counts the wallpapers"

# 4. A theme without a picture gets a wordmark in its own colours; so does every theme of a tree
# that has none at all, and then the reviewed rows of pictures that are elsewhere do not matter
nb=$t/themes/bare; mkdir -p "$nb"; printf 'accent = "#FF9F0A"\nbackground = "#1c1c1e"\n' > "$nb/colors.toml"
"$B/inventory-images" "$t" "$tsv" >/dev/null; sed -i 's/\treview$/\tkeep/' "$tsv"
out=$(render) && rc=0 || rc=$?
assert_eq "$rc" 0 "wordmark: a theme without a picture is no error"
assert_eq "$(magick identify -format '%w %h' "$nb/backgrounds/tinkero.png" 2>&1)" "384 216" "wordmark: it gets one, in the size asked for"
colours() { magick "$1" -format %c histogram:info:- | sort -rn | head -n2 | grep -oE '#[0-9A-Fa-f]{6}' | tr '[:upper:]' '[:lower:]' | sort | paste -sd' '; }
assert_eq "$(colours "$nb/backgrounds/tinkero.png")" "#1c1c1e #ff9f0a" "wordmark: in the theme's background and accent"
assert_contains "$out" "1 theme(s) without a picture got a wordmark" "wordmark: and the summary says so"
assert_eq "$(find "$th/backgrounds" -type f | wc -l)" 3 "wordmark: a theme that has pictures gets nothing more"
t3=$d/tree3; mkdir -p "$t3/themes/one"; cp "$nb/colors.toml" "$t3/themes/one/"
env -u TINKERO_WALLPAPER_SIZE "$B/render-wallpapers" "$t3" "$tsv" "$d/wordmark.svg" >/dev/null 2>&1
assert_eq "$(magick identify -format '%w %h' "$t3/themes/one/backgrounds/tinkero.png" 2>&1)" "3840 2160" "wordmark: 3840 by 2160 when no size is asked for"
out=$(TINKERO_WALLPAPER_SIZE=big "$B/render-wallpapers" "$t3" "$tsv" "$d/wordmark.svg" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "wordmark: a size that is not WIDTHxHEIGHT is refused"
t2=$d/tree2; mkdir -p "$t2/themes/one" "$t2/themes/two"; cp "$nb/colors.toml" "$t2/themes/one/"; cp "$th/colors.toml" "$t2/themes/two/"
out=$("$B/render-wallpapers" "$t2" "$tsv" "$d/wordmark.svg" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "wordmark: a tree with no picture at all renders, whatever rows there are"
assert_eq "$(find "$t2/themes" -name '*.png' | wc -l)" 2 "wordmark: one for each theme"
rm -r "$t2"/themes/*/backgrounds; echo 'mode = "dark"' > "$t2/themes/two/colors.toml"
out=$("$B/render-wallpapers" "$t2" "$tsv" "$d/wordmark.svg" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "wordmark: a theme without colours is refused"
assert_contains "$out" "themes/two/colors.toml: no 6-digit hex 'accent'" "wordmark: and named"
assert_eq "$(find "$t2/themes" -name '*.png' | wc -l)" 0 "wordmark: before anything is written"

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
mkdir -p "$src/shell/plugins/menu" "$src/themes/tokyo" "$r/branding"
printf '{\n  "id": "omarchy.menu",\n  "name": "Omarchy menu",\n  "author": "Omarchy"\n}\n' > "$src/shell/plugins/menu/manifest.json"
cp "$th/colors.toml" "$src/themes/tokyo/"
for f in logo.txt icon.txt logo.svg icon.png; do echo upstream > "$src/$f"; done
cp "$B"/{rebuild-font,rewrite-manifests,render-wallpapers,mark.svg,images.tsv} "$r/branding/"
cp "$d/wordmark.svg" "$r/branding/"; echo 'T logo' > "$r/branding/logo.txt"; echo 'T icon' > "$r/branding/icon.txt"
out=$(TINKERO_ROOT=$r "$ROOT/build/install-desktop" "$d/dest" 2>&1) && rc=0 || rc=$?
o=$d/dest/usr/share/omarchy
assert_eq "$rc" 0 "install: the branding step runs on a root with branding/"
mark() { python3 -c 'from fontTools.ttLib import TTFont; import sys; g=TTFont(sys.argv[1])["glyf"]["omarchy"]; print(g.numberOfContours, g.xMin)' "$1" 2>&1; }
assert_eq "$(mark "$d/dest/usr/share/fonts/omarchy/omarchy.ttf")" "1 148" "install: the shipped font carries the mark at U+E900"
assert_eq "$(mark "$o/default/fonts/omarchy/omarchy.ttf")" "1 148" "install: the tree's copy too"
assert_eq "$(grep -c '"author": "Tinkero (from Omarchy)"' "$o/shell/plugins/menu/manifest.json" 2>/dev/null)" 1 "install: manifests rewritten"
assert_file "$o/themes/tokyo/backgrounds/tinkero.png" "install: the theme has a wordmark wallpaper"
assert_eq "$(cat "$o/logo.txt" "$o/icon.txt" 2>/dev/null)" $'T logo\nT icon' "install: logo.txt and icon.txt replaced"
if cmp -s "$d/wordmark.svg" "$o/logo.svg"; then ok "install: logo.svg is the wordmark"; else not_ok "install: logo.svg is the wordmark"; fi
assert_eq "$(magick identify -format '%w %h %m' "$o/icon.png" 2>/dev/null)" "300 300 PNG" "install: icon.png rendered from the mark"
assert_eq "$(cat "$src/logo.txt")" upstream "install: desktop/ itself is not touched"

# 6. the gate takes a wordmark only when it is one: the name alone is not enough
: > "$d/allow"
gate() { out=$("$ROOT/ci/gate-branding" "$d/dest" "$B/images.tsv" "$d/allow" 2>&1) && rc=0 || rc=$?; }
gate; assert_eq "$rc" 0 "gate: a rendered wordmark passes"; assert_contains "$out" "1 wordmark(s)" "gate: and is counted"
w=$o/themes/tokyo/backgrounds/tinkero.png; cp "$w" "$d/w.bak"
magick -size 64x36 gradient:red-blue "$w"
gate; assert_eq "$rc" 1 "gate: another picture under the wordmark's name fails"
assert_contains "$out" "not a wordmark in the theme's colours: themes/tokyo/backgrounds/tinkero.png" "gate: and is named"
cp "$d/w.bak" "$o/themes/tokyo/backgrounds/2-tinkero.png"; cp "$d/w.bak" "$w"
gate; assert_contains "$out" "no row in $B/images.tsv: themes/tokyo/backgrounds/2-tinkero.png" "gate: a wordmark under a name nothing renders fails"
rm "$o/themes/tokyo/backgrounds/2-tinkero.png"
mkdir -p "$o/themes/tinkero-t/backgrounds"; cp "$o/themes/tokyo/colors.toml" "$o/themes/tinkero-t/"
cp "$d/w.bak" "$o/themes/tinkero-t/backgrounds/3-tinkero.png"
printf 'themes/tinkero-t/backgrounds/3-omarchy.png\t0\tregenerate\n' > "$d/images2.tsv"
out=$("$ROOT/ci/gate-branding" "$d/dest" "$d/images2.tsv" "$d/allow" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "gate: a file rendered for a regenerate row passes, in a theme named for Tinkero too"
assert_contains "$out" "2 wordmark(s)" "gate: and the summary counts the wordmarks"
rm -rf "$d"; finish
