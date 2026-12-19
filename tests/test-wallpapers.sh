#!/bin/bash
# The wallpapers' way into the payload: build/fetch-wallpapers (with a stand-in for curl),
# build/wallpapers and branding/inventory-images, on small archives made here. The pictures are
# plain text: nothing decodes them. No network.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); W=$ROOT/build/wallpapers; mk=$ROOT/tests/fixtures/make-archive.py
sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
row() { printf 'themes/%s\t%s\t%s\n' "$1" "$(sha "$2")" "$3"; }

# --- fetching
mkdir "$d/stub"
cat > "$d/stub/curl" <<'S'
#!/bin/bash
echo "curl $*" >> "$LOG"
while (( $# )); do [[ $1 == -o ]] && out=$2; shift; done
[[ -n ${SERVE:-} ]] || exit 22
cp "$SERVE" "$out"
S
chmod +x "$d/stub/curl"; export LOG=$d/log; : > "$LOG"
echo "the archive" > "$d/good"; echo "something else" > "$d/bad"
c=0123456789abcdef0123456789abcdef01234567
lock() { printf 'wallpapers_commit=%s\nwallpapers_sha256=%s\n' "$1" "$2" > "$d/lock"; }
lock "$c" "$(sha256sum "$d/good" | cut -d' ' -f1)"
fetch() { out=$(PATH=$d/stub:$PATH SERVE=${serve:-} TINKERO_CACHE=$d/cache TINKERO_LOCK=$d/lock "$ROOT/build/fetch-wallpapers" "$@" 2>"$d/err") && rc=0 || rc=$?; }
held=$d/cache/omarchy-themes-backgrounds-$c.tar.gz
serve=$d/bad fetch
assert_eq "$rc" 1 "fetch: a wrong checksum is refused"
assert_contains "$(cat "$d/err")" "checksum mismatch" "fetch: and says so"
assert_eq "$(find "$d/cache" -type f 2>/dev/null)" "" "fetch: and nothing is kept"
serve='' fetch; assert_eq "$rc" 1 "fetch: a failed download is an error"
assert_eq "$(find "$d/cache" -type f 2>/dev/null)" "" "fetch: and leaves nothing"
: > "$LOG"; serve=$d/good fetch
assert_eq "$rc $out" "0 $held" "fetch: prints the verified archive's path"
assert_contains "$(cat "$LOG")" "https://github.com/omacom/omarchy-themes-backgrounds/archive/$c.tar.gz" "fetch: from the pinned commit"
: > "$LOG"; serve=$d/good fetch
assert_eq "$rc $(wc -l < "$LOG")" "0 0" "fetch: a held archive is not fetched again"
cp "$d/bad" "$held"; serve=$d/good fetch
assert_eq "$rc $(wc -l < "$LOG")" "0 1" "fetch: a held archive that changed is fetched anew"
if cmp -s "$d/good" "$held"; then ok "fetch: and replaced"; else not_ok "fetch: and replaced"; fi
serve=$d/good fetch --out "$d/sources/w.tar.gz"
assert_eq "$rc $out" "0 $d/sources/w.tar.gz" "fetch: --out names the copy"
if cmp -s "$d/good" "$d/sources/w.tar.gz"; then ok "fetch: --out writes it"; else not_ok "fetch: --out writes it"; fi
serve=$d/good fetch --elsewhere; assert_eq "$rc" 1 "fetch: an unknown option is refused"
lock "master" "$(sha x)"; serve=$d/good fetch; assert_eq "$rc" 1 "fetch: a branch name is no pin"
lock "$c" "abc"; serve=$d/good fetch; assert_eq "$rc" 1 "fetch: nor is half a checksum"

# --- what is installed
pics=(LICENSE="the licence" README.md=readme .github/ .github/scripts/ .github/scripts/check=x alpha/ alpha/1-sea.webp=sea alpha/omarchy.webp=mark
  alpha/2-logo.jpg=logo beta/ beta/omarchy.webp=mark2)
"$mk" "$d/a.tar.gz" "${pics[@]}"
tsv=$d/images.tsv
rows() { echo "# a comment"; row alpha/backgrounds/1-sea.webp sea "${1:-keep}"; row alpha/backgrounds/2-logo.jpg logo delete
  row alpha/backgrounds/omarchy.webp mark regenerate; row beta/backgrounds/omarchy.webp mark2 regenerate; }
rows > "$tsv"
fresh() { t=$(mktemp -d "$d/tree.XXXX"); mkdir -p "$t/themes/alpha" "$t/themes/beta"; }
install() { fresh; out=$("$W" install "${1:-$d/a.tar.gz}" "$tsv" "$t" "$t/LICENSE.w" 2>&1) && rc=0 || rc=$?; files=$(cd "$t" && find . -type f | sort | paste -sd' '); }
install
assert_eq "$rc" 0 "install: succeeds when every picture has a verdict"
assert_eq "$files" "./LICENSE.w ./themes/alpha/backgrounds/1-sea.webp" "install: the kept picture and the licence, nothing else"
assert_eq "$(cat "$t/themes/alpha/backgrounds/1-sea.webp" "$t/LICENSE.w")" "seathe licence" "install: their bytes"
assert_eq "$(stat -c %a "$t/themes/alpha/backgrounds/1-sea.webp")" 644 "install: mode 0644"
assert_contains "$out" "1 kept, 2 wordmarks to render, 1 deleted" "install: the summary"
refused() {   # MESSAGE WHAT
  assert_eq "$rc" 1 "install: $2 stops the build"; assert_contains "$out" "$1" "install: and is named ($2)"
  assert_eq "$files" "" "install: nothing is written ($2)"
}
rows review > "$tsv"; install; refused "not reviewed yet: themes/alpha/backgrounds/1-sea.webp" "a review row"
rows | sed "s/^\(themes.alpha.backgrounds.1-sea.webp\t\)[0-9a-f]*/\1$(sha other)/" > "$tsv"; install; refused "changed since it was reviewed: themes/alpha/backgrounds/1-sea.webp" "a changed picture"
rows | sed "s/^\(themes.alpha.backgrounds.2-logo.jpg\t\)[0-9a-f]*/\1$(sha other)/" > "$tsv"; install; refused "changed since it was reviewed: themes/alpha/backgrounds/2-logo.jpg" "a changed picture of a delete row"
rows | grep -v 1-sea > "$tsv"; install; refused "no row: themes/alpha/backgrounds/1-sea.webp" "a picture without a row"
{ rows; row alpha/backgrounds/9-gone.jpg gone keep; } > "$tsv"; install; refused "row without a picture: themes/alpha/backgrounds/9-gone.jpg" "a row without a picture"
{ rows; row alpha/backgrounds/1-sea.webp sea delete; } > "$tsv"; install; refused "two rows: themes/alpha/backgrounds/1-sea.webp" "a second row"
rows maybe > "$tsv"; install; refused "unknown verdict" "an unknown verdict"
{ rows; row alpha/../../x/backgrounds/1.jpg x keep; } > "$tsv"; install; refused "not themes/THEME/backgrounds/NAME" "a row that leaves the folder"
rows > "$tsv"
"$mk" "$d/b.tar.gz" "${pics[@]}" gamma/1.jpg=g; row gamma/backgrounds/1.jpg g keep >> "$tsv"; install "$d/b.tar.gz"; refused "no such theme: gamma" "a picture for a theme that is not held"
rows > "$tsv"
"$mk" "$d/b.tar.gz" "${pics[@]:1}"; install "$d/b.tar.gz"; refused "no LICENSE" "an archive without a licence"

rows > "$tsv"; fresh; echo mine > "$t/LICENSE.w"
out=$("$W" install "$d/a.tar.gz" "$tsv" "$t" "$t/LICENSE.w" 2>&1) && rc=0 || rc=$?
assert_eq "$rc:$(cat "$t/LICENSE.w")" "1:mine" "install: a file in the way stops it, and is kept"
assert_contains "$out" "stopped partway" "install: and says it stopped partway, not that nothing was written"

# --- an archive is data from outside
bad() {   # WHAT MESSAGE SPEC...
  local what=$1 msg=$2; shift 2
  "$mk" "$d/b.tar.gz" "${pics[@]}" "$@"; install "$d/b.tar.gz"; refused "$msg" "$what"
}
bad "a path that leaves the folder" "not a plain path" ":top/alpha/../../../evil.jpg=x"
bad "an absolute path" "not a plain path" ":/etc/evil.jpg=x"
bad "a second top folder" "more than one top folder" ":other/alpha/1.jpg=x"
bad "a symbolic link" "not a regular file: alpha/3.jpg" "alpha/3.jpg@/etc/passwd"
bad "a hard link" "not a regular file: alpha/3.jpg" "alpha/3.jpg%top/LICENSE"
bad "a link as a theme" "not a regular file: delta" "delta@/etc"
bad "a name twice" "twice in the archive: alpha/1-sea.webp" "alpha/1-sea.webp=other"
bad "a picture in a deeper folder" "not a picture's place: alpha/more/1.jpg" "alpha/more/1.jpg=x"
echo "no archive" > "$d/b.tar.gz"; install "$d/b.tar.gz"; refused "cannot read" "a file that is no archive"

# --- the inventory, which a person's verdicts outlive
inv=$ROOT/branding/inventory-images
rows > "$tsv"; "$mk" "$d/new.tar.gz" LICENSE=l alpha/1-sea.webp=sea alpha/2-logo.jpg=other alpha/omarchy.webp=mark alpha/3-new.webp=new
out=$("$inv" "$d/new.tar.gz" "$tsv" 2>&1) && rc=0 || rc=$?
v() { grep -v '^#' "$tsv" | awk -F'\t' -v p="themes/alpha/backgrounds/$1" '$1 == p { print $3 }'; }
assert_eq "$rc" 0 "inventory: reads the archive"
assert_eq "$(v 1-sea.webp) $(v omarchy.webp)" "keep regenerate" "inventory: a row whose path and checksum match keeps its verdict"
assert_eq "$(v 2-logo.jpg) $(v 3-new.webp)" "review review" "inventory: a changed picture and a new one are review"
assert_eq "$(grep -c beta "$tsv")" 0 "inventory: a picture that is gone loses its row"
assert_contains "$out" "4 wallpapers, 1 new, 1 changed, 1 gone; 2 to review" "inventory: the summary"
assert_eq "$(grep -v '^#' "$tsv" | cut -f1)" "$(grep -v '^#' "$tsv" | cut -f1 | LC_ALL=C sort)" "inventory: sorted by path"
rows > "$tsv"; cp "$tsv" "$d/before"; "$mk" "$d/none.tar.gz" LICENSE=l README.md=r
"$inv" "$d/none.tar.gz" "$tsv" >/dev/null 2>&1 && rc=0 || rc=$?
assert_eq "$rc" 1 "inventory: an archive without pictures is refused"
if cmp -s "$d/before" "$tsv"; then ok "inventory: and drops no reviewed row"; else not_ok "inventory: and drops no reviewed row"; fi
"$inv" "$d/nothing" "$tsv" >/dev/null 2>&1 && rc=0 || rc=$?; assert_eq "$rc" 1 "inventory: so is a missing one"
if cmp -s "$d/before" "$tsv"; then ok "inventory: which leaves the rows too"; else not_ok "inventory: which leaves the rows too"; fi

# --- for a person to look at
"$W" unpack "$d/a.tar.gz" "$d/look" >/dev/null 2>&1
assert_eq "$(cd "$d/look" 2>/dev/null && find . -type f | sort | paste -sd' ')" "./themes/alpha/backgrounds/1-sea.webp ./themes/alpha/backgrounds/2-logo.jpg ./themes/alpha/backgrounds/omarchy.webp ./themes/beta/backgrounds/omarchy.webp" "unpack: every picture, where branding/contact-sheet looks"
"$W" unpack "$d/a.tar.gz" "$d/look" >/dev/null 2>&1 && rc=0 || rc=$?; assert_eq "$rc" 1 "unpack: never into a folder that exists"

# --- the real list
real=$ROOT/branding/images.tsv
assert_eq "$(grep -v '^#' "$real" | cut -f3 | sort -u | paste -sd' ')" "delete keep regenerate" "images.tsv: every picture has a verdict, none is review"
assert_eq "$(grep -v '^#' "$real" | grep -i omarchy | cut -f3 | sort -u | paste -sd' ')" "delete regenerate" "images.tsv: nothing named for upstream is kept"
assert_eq "$(grep -v '^#' "$real" | cut -f2 | grep -vcE '^[0-9a-f]{64}$')" 0 "images.tsv: every row has a checksum"
assert_eq "$(cut -f1 "$real" | grep -v '^#' | cut -d/ -f2 | sort -u | while read -r x; do [[ -d $ROOT/desktop/themes/$x ]] || echo "$x"; done)" "" "images.tsv: every theme is held"
rm -rf "${d:?}"; finish
