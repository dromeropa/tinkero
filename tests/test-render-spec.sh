#!/bin/bash
source "$(dirname "$0")/lib.sh"
d=$(mktmp)
reset_lock() {
  cat > "$d/lock" <<'L'
version=45.0
release=3
fedora=44
hyprland=0.57.2
quickshell=0.3.2^7.git2b4501a
quickshell_commit=2b4501a282689792b62e94f3fb30d8f512324fe6
quickshell_release=1
wallpapers_commit=0123456789abcdef0123456789abcdef01234567
wallpapers_sha256=3ff444c75b86e9305912bf62104c8f2350716240e36abc6fa6d6028262d4d473
L
}
r() { TINKERO_LOCK=$d/lock TINKERO_BUILD_DATE='Thu Sep 17 2026' "$ROOT/build/render-spec" "$d/out.spec"; }
# refused MESSAGE NAME: the lock as it stands is refused by the validator that says MESSAGE
refused() { out=$(r 2>&1) && rc=0 || rc=$?; assert_eq "$rc" 1 "$2 is refused"; assert_contains "$out" "$1" "by the validator"; reset_lock; }
reset_lock; r >/dev/null; s=$(cat "$d/out.spec")
assert_contains "$s" "Version:        45.0" "version is Tinkero's own"
assert_contains "$s" "Release:        3%{?dist}" "release is the lock's"
assert_contains "$s" "Requires:       (hyprland-no-session >= 0.57.2 with hyprland-no-session < 0.58)" "hyprland range is derived from the lock"
# the package "hyprland" is only the login screen's entry for a bare Hyprland
if grep -E '^(Requires|Recommends):' "$d/out.spec" | grep -qE '[ (]hyprland( |\)|$)'; then not_ok "and Hyprland's own login entry is not asked for"; else ok "and Hyprland's own login entry is not asked for"; fi
assert_contains "$s" "Requires:       (quickshell = 0.3.2^7.git2b4501a with quickshell >= 0.3.2^7.git2b4501a-1)" "quickshell pin is verbatim and needs Tinkero's patched release"
# an older build gave its helper a file capability (tests/test-specs.sh), and an upgrade must not keep it
gsr=$ROOT/distro/fedora/specs/gpu-screen-recorder.spec
gsr=$(sed -nE 's/^Version:\s+(\S+)$/\1/p' "$gsr")-$(sed -nE 's/^Release:\s+([0-9]+).*/\1/p' "$gsr")
assert_contains "$s" "Requires:       gpu-screen-recorder >= $gsr" "the recorder is the build without a capability, $gsr"
if [[ $gsr != 5.14.1-1 ]]; then ok "which is a later one than the first"; else not_ok "which is a later one than the first"; fi
assert_contains "$s" "Requires:       xdg-utils" "xdg-utils is required: links and files are opened with xdg-open"
assert_contains "$s" "tinkero-nerd-fonts" "the Nerd font from the COPR is a hard requirement"
assert_contains "$s" "ppd-service" "power profiles through the virtual provide, not power-profiles-daemon"
if [[ $s != *power-profiles-daemon* ]]; then ok "power-profiles-daemon is not required by name"; else not_ok "power-profiles-daemon is not required by name"; fi
assert_contains "$s" " fcitx5" "fcitx5 is a hard requirement"
assert_contains "$s" " fastfetch" "fastfetch is a hard requirement (drives the About screen)"
assert_contains "$s" "Source0:        https://github.com/omacom/omarchy-themes-backgrounds/archive/0123456789abcdef0123456789abcdef01234567.tar.gz#/omarchy-themes-backgrounds-0123456789abcdef0123456789abcdef01234567.tar.gz" "the wallpapers are a source, under the name build/fetch-wallpapers gives them"
assert_contains "$s" "Source1:        tinkero-src.tar.gz" "this repository is the other"
assert_eq "$(grep -c '^Source' "$d/out.spec")" 2 "and there are no more"
# most of them are WebP, which the shell decodes with Qt's plugin; the picker's thumbnails are vipsthumbnail's
for p in qt6-qtimageformats vips-tools; do
  if grep -qE "^Requires:.* $p( |$)" "$d/out.spec"; then ok "requires $p"; else not_ok "requires $p"; fi
done
assert_contains "$s" "TINKERO_WALLPAPERS=%{SOURCE0}" "the install step gets the archive from the source RPM"
assert_contains "$s" "%license %{_datadir}/licenses/tinkero/LICENSE.omarchy-themes-backgrounds" "the wallpapers' licence is a licence file"
assert_contains "$s" "%dir %{_datadir}/licenses/tinkero" "the folder of the licences goes with the package"
assert_contains "$s" "%posttrans" "posttrans scriptlet present (plan 2F, PAM sync)"
assert_contains "$s" "/usr/bin/tinkero-pam-sync" "posttrans runs tinkero-pam-sync"
# what "tinkero-pam-sync --tally" wrote goes with the package: run the scriptlet as rpm does, with the
# number of versions left, on a folder of our own
t=$d/etc/tmpfiles.d; mkdir -p "$t"
postun() { touch "$t"/{tinkero-lockout-ann.conf,tinkero-lockout-bob.b.conf,tinkero.conf,other.conf}
  sed -n '/^%postun$/,/^$/p' "$d/out.spec" | sed "1d; s|%{_sysconfdir}|$d/etc|g" | sh -es "$1"; echo "$? $(cd "$t" && LC_ALL=C && echo *)"; }
assert_eq "$(postun 1)" "0 other.conf tinkero-lockout-ann.conf tinkero-lockout-bob.b.conf tinkero.conf" "postun: an update keeps every user's lockout file"
assert_eq "$(postun 0)" "0 other.conf tinkero.conf" "postun: removing the package deletes them, and nothing else"
assert_eq "$(rm -f "$t"/tinkero-*; sed -n '/^%postun$/,/^$/p' "$d/out.spec" | sed "1d; s|%{_sysconfdir}|$d/etc|g" | sh -es 0; echo $?)" 0 "postun: with none there it is no error"
assert_contains "$s" "%ghost %attr(0644,root,root) %{_sysconfdir}/pam.d/omarchy-lock-password" "ghost: the password PAM file, no %config (D9)"
assert_contains "$s" "%ghost %attr(0644,root,root) %{_sysconfdir}/pam.d/omarchy-lock-fingerprint" "ghost: the fingerprint PAM file, no %config (D9)"
assert_contains "$s" "diffutils" "requires diffutils, for tinkero-pam-sync's cmp"
assert_eq "$(grep -c '@[A-Z_]*@' "$d/out.spec")" "0" "no placeholder left"
sed -i 's/^version=.*/version=v45/' "$d/lock"
refused "version must be FEDORA.COUNTER" "a malformed version"
sed -i 's/^release=.*/release=1a/' "$d/lock"
refused "release must be an integer" "a malformed release"
sed -i 's/^fedora=.*/fedora=f44/' "$d/lock"
refused "fedora must be an integer" "a malformed Fedora release"
sed -i 's/^hyprland=.*/hyprland=0.57/' "$d/lock"
refused "hyprland must be MAJOR.MINOR.PATCH" "a malformed hyprland version"
sed -i 's/^quickshell=.*/quickshell=0.3|x/' "$d/lock"
refused "quickshell has characters that cannot appear in an RPM version" "a quickshell value with unsupported characters"
sed -i 's/^quickshell_commit=.*/quickshell_commit=abc/' "$d/lock"
refused "quickshell_commit must be a full commit id" "a truncated quickshell_commit"
sed -i 's/^quickshell_release=.*/quickshell_release=2a/' "$d/lock"
refused "quickshell_release must be an integer" "a non-integer quickshell_release"

sed -i 's/^wallpapers_commit=.*/wallpapers_commit=master/' "$d/lock"
refused "wallpapers_commit must be a full commit id" "a wallpapers_commit that is a branch"
sed -i 's/^wallpapers_sha256=.*/wallpapers_sha256=3ff4/' "$d/lock"
refused "wallpapers_sha256 must be a SHA-256" "a truncated wallpapers_sha256"

sed -i 's/^hyprland=.*/hyprland=0.09.1/' "$d/lock"
r >/dev/null; s2=$(cat "$d/out.spec")
assert_contains "$s2" "hyprland-no-session < 0.10" "a zero-padded minor is not read as octal"

TINKERO_LOCK=$d/lock TINKERO_BUILD_DATE='Thu|Sep' "$ROOT/build/render-spec" "$d/o2.spec" >/dev/null 2>&1; assert_eq "$?" 1 "a build date with unsupported characters is rejected"
out=$(TINKERO_BUILD_DATE='Thu Sep 17 2026' "$ROOT/build/render-spec" "$d/o3.spec" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "the repository's own versions.lock renders"
rm -rf "$d"; finish
