#!/bin/bash
# build/import-desktop on a small fixture archive. Properties only; no real counts.
source "$(dirname "$0")/lib.sh"
IMP=$ROOT/build/import-desktop
d=$(mktmp)
top=omarchy-fixture
mkdir -p "$d/src/$top/bin" "$d/src/$top/applications" "$d/src/$top/default"
printf '#!/bin/bash\necho hi\n' > "$d/src/$top/bin/omarchy-hi";  chmod 775 "$d/src/$top/bin/omarchy-hi"
printf 'one\r\ntwo' > "$d/src/$top/default/plain.conf";         chmod 664 "$d/src/$top/default/plain.conf"
printf '[Desktop Entry]\n' > "$d/src/$top/applications/Activity Monitor.desktop"
printf 'MIT\n' > "$d/src/$top/LICENSE"
printf 'later\n' > "$d/src/$top/default/later.conf"
ln -s plain.conf "$d/src/$top/default/link.conf"
tar -C "$d/src" -czf "$d/a.tar.gz" "$top"
printf '%s\n' LICENSE "applications/Activity Monitor.desktop" bin/omarchy-hi default/plain.conf > "$d/list"
sha() { sha256sum "$1" | cut -d' ' -f1; }
# A fingerprint of a folder (or its absence): paths, modes and content.
snap() { if [[ -e $1 ]]; then (cd "$1" && find . -printf '%p %m %y\n' | LC_ALL=C sort && find . -type f -exec sha256sum {} + | LC_ALL=C sort -k2); else echo absent; fi; }

D=$d/out
"$IMP" "$d/a.tar.gz" v9.9.9 "$d/list" "$D" >/dev/null 2>&1; assert_eq "$?" 0 "import succeeds"
while IFS= read -r p; do
  if cmp -s "$d/src/$top/$p" "$D/$p"; then ok "identical bytes: $p"; else not_ok "identical bytes: $p"; fi
done < "$d/list"
assert_eq "$(stat -c %a "$D/bin/omarchy-hi" | cut -c1)" 7 "an executable file stays executable"
if [[ -x $D/default/plain.conf || -x $D/LICENSE ]]; then not_ok "plain files stay non-executable"; else ok "plain files stay non-executable"; fi
assert_no_path "$D/default/later.conf" "unlisted files are not imported"
assert_no_path "$D/default/link.conf" "unlisted symlinks are not imported"

tab=$'\t'
assert_eq "$(head -n1 "$D/origin.tsv" | cut -c1)" "#" "origin.tsv starts with one comment line"
assert_eq "$(grep -c '^#' "$D/origin.tsv")" 1 "and holds only one"
row=$(grep -F "default/plain.conf${tab}" "$D/origin.tsv")
assert_eq "$row" "default/plain.conf${tab}default/plain.conf${tab}v9.9.9${tab}$(sha "$d/src/$top/default/plain.conf")" "a row holds path, upstream path, tag and sha256"
row=$(grep -F "applications/Activity Monitor.desktop${tab}" "$D/origin.tsv")
assert_contains "$row" "${tab}v9.9.9${tab}$(sha "$d/src/$top/applications/Activity Monitor.desktop")" "a path with a space gets a right row"
assert_eq "$(tail -n +2 "$D/origin.tsv" | wc -l)" "$(wc -l < "$d/list")" "one row per listed path"
assert_eq "$(tail -n +2 "$D/origin.tsv" | cut -f1 | LC_ALL=C sort -c 2>&1; echo $?)" 0 "rows are sorted"

# refusals leave DESKTOP untouched
refuse() { # description, list contents; expects exit 1 and no change
  local desc=$1 before after rc out
  printf '%b' "$2" > "$d/bad"
  before=$(snap "$D"); out=$("$IMP" "${ARC:-$d/a.tar.gz}" v9.9.9 "$d/bad" "$D" 2>&1) && rc=0 || rc=$?
  after=$(snap "$D")
  assert_eq "$rc" 1 "$desc: exits 1"
  assert_contains "$out" "FAIL:" "$desc: says FAIL, no traceback"
  assert_eq "$after" "$before" "$desc: leaves DESKTOP untouched"
}
refuse "a path the archive lacks" 'default/later.conf\nnot/there\n'
refuse "an absolute path" 'default/later.conf\n/etc/passwd\n'
refuse "a path with .." 'default/later.conf\n../x\n'
refuse "a path with .. inside" 'default/later.conf\ndefault/../../x\n'
refuse "a symlink" 'default/later.conf\ndefault/link.conf\n'
refuse "an existing target" 'default/later.conf\ndefault/plain.conf\n'
python3 -I - "$d/odd.tar.gz" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as t:
    for n in ("top/ok", "top/a", "top/a/b", "top/origin.tsv", "top/origin.tsv.tmp"):
        i = tarfile.TarInfo(n); i.size = 2; i.mode = 0o644; t.addfile(i, io.BytesIO(b"x\n"))
PY
ARC=$d/odd.tar.gz
refuse "a path that is also a folder" 'ok\na\na/b\n'
refuse "the tool's own origin.tsv" 'ok\norigin.tsv\n'
refuse "the tool's own origin.tsv.tmp" 'ok\norigin.tsv.tmp\n'
unset ARC
refuse "a duplicate list entry" 'default/later.conf\ndefault/later.conf\n'
# a fresh DESKTOP stays absent
F=$d/fresh
"$IMP" "$d/a.tar.gz" v9.9.9 "$d/bad" "$F" >/dev/null 2>&1; assert_eq "$?" 1 "a bad list into a fresh folder exits 1"
assert_no_path "$F" "and creates nothing"
printf 'LICENSE\nnot/there\n' > "$d/bad"
"$IMP" "$d/a.tar.gz" v9.9.9 "$d/bad" "$F" >/dev/null 2>&1
assert_no_path "$F" "a missing path into a fresh folder creates nothing"

# a relative DESKTOP, as ./dev will pass it
printf 'LICENSE\nbin/omarchy-hi\n' > "$d/l4"
( cd "$d" && timeout 20 "$IMP" a.tar.gz v1 l4 rel >/dev/null 2>&1 ); assert_eq "$?" 0 "a relative DESKTOP works"
assert_file "$d/rel/bin/omarchy-hi" "and the file arrives"

# usage errors
"$IMP" >/dev/null 2>&1; assert_eq "$?" 2 "no arguments exit 2"
"$IMP" "$d/nope.tar.gz" v1 "$d/list" "$d/o2" >/dev/null 2>&1; assert_eq "$?" 2 "an unreadable archive exits 2"
"$IMP" "$d/a.tar.gz" v1 "$d/nolist" "$d/o2" >/dev/null 2>&1; assert_eq "$?" 2 "an unreadable list exits 2"

# a second import adds rows and keeps the file sorted
printf 'default/later.conf\n' > "$d/list2"
"$IMP" "$d/a.tar.gz" v9.9.10 "$d/list2" "$D" >/dev/null 2>&1; assert_eq "$?" 0 "a second import succeeds"
assert_eq "$(tail -n +2 "$D/origin.tsv" | wc -l)" "$(( $(wc -l < "$d/list") + 1 ))" "it adds its row"
assert_eq "$(grep -c '^#' "$D/origin.tsv")" 1 "and keeps one header"
assert_eq "$(tail -n +2 "$D/origin.tsv" | cut -f1 | LC_ALL=C sort -c 2>&1; echo $?)" 0 "and the rows stay sorted"
assert_contains "$(cat "$D/origin.tsv")" "LICENSE${tab}LICENSE${tab}v9.9.9${tab}" "earlier rows are kept"
assert_contains "$(cat "$D/origin.tsv")" "default/later.conf${tab}default/later.conf${tab}v9.9.10${tab}" "the new row carries the new tag"

# rollback: a failure while writing (not in the checks) undoes the files and folders made so far.
# A 300 byte name passes every check and fails the write with ENAMETOOLONG, as root too.
long=$(printf 'x%.0s' $(seq 300))
python3 -I - "$d/long.tar.gz" "$long" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as t:
    for n, b in (("top/new/dir/first", b"1\n"), ("top/LICENSE", b"2\n"), ("top/new/dir/" + sys.argv[2], b"3\n")):
        i = tarfile.TarInfo(n); i.size = len(b); i.mode = 0o644; t.addfile(i, io.BytesIO(b))
PY
printf 'LICENSE\nnew/dir/first\nnew/dir/%s\n' "$long" > "$d/l5"
R=$d/rb; mkdir -p "$R/keep"; echo k > "$R/keep/f"
before=$(snap "$R")
out=$("$IMP" "$d/long.tar.gz" v1 "$d/l5" "$R" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "a failing write exits 1"
assert_contains "$out" "FAIL:" "and says FAIL, no traceback"
assert_eq "$(snap "$R")" "$before" "and the rollback leaves DESKTOP as it was"
# an existing origin.tsv survives a failed write unchanged
printf '# keep\n' > "$R/origin.tsv"; before=$(snap "$R")
"$IMP" "$d/long.tar.gz" v1 "$d/l5" "$R" >/dev/null 2>&1
assert_eq "$(snap "$R")" "$before" "an existing origin.tsv is untouched by a failed write"
# unreadable existing origin.tsv: a directory (any user), and bytes that are not UTF-8
rm "$R/origin.tsv"; mkdir "$R/origin.tsv"
before=$(snap "$R")
out=$("$IMP" "$d/a.tar.gz" v1 "$d/l4" "$R" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "an origin.tsv that cannot be read exits 1"
assert_contains "$out" "FAIL:" "and says FAIL"
assert_eq "$(snap "$R")" "$before" "and changes nothing"
rmdir "$R/origin.tsv"; printf '\xff\xfe\n' > "$R/origin.tsv"; before=$(snap "$R")
out=$("$IMP" "$d/a.tar.gz" v1 "$d/l4" "$R" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "an origin.tsv that is not UTF-8 exits 1"
assert_contains "$out" "FAIL:" "and says FAIL (no traceback)"
assert_eq "$(snap "$R")" "$before" "and changes nothing"

# the archive is data: a member that escapes is never written, two top folders are refused
python3 -I - "$d/esc.tar.gz" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as t:
    for n in ("top/LICENSE", "top/../escaped", "/abs-escaped"):
        i = tarfile.TarInfo(n); i.size = 2; t.addfile(i, io.BytesIO(b"x\n"))
PY
mkdir "$d/e"; printf 'LICENSE\n' > "$d/l6"
"$IMP" "$d/esc.tar.gz" v1 "$d/l6" "$d/e/out" >/dev/null 2>&1
assert_no_path "$d/e/escaped" "a .. member is never written outside DESKTOP"
assert_no_path "$d/abs-escaped" "an absolute member is never written"
mkdir -p "$d/two/a" "$d/two/b"; echo x > "$d/two/a/f"; echo y > "$d/two/b/f"
tar -C "$d/two" -czf "$d/two.tar.gz" a b
printf 'f\n' > "$d/l3"
"$IMP" "$d/two.tar.gz" v1 "$d/l3" "$d/o3" >/dev/null 2>&1; assert_eq "$?" 1 "an archive with two top folders exits 1"
assert_no_path "$d/o3" "and creates nothing"
rm -rf "$d"; finish
