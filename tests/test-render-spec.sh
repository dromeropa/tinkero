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
L
}
r() { TINKERO_LOCK=$d/lock TINKERO_BUILD_DATE='Thu Sep 17 2026' "$ROOT/build/render-spec" "$d/out.spec"; }
# refused MESSAGE NAME: the lock as it stands is refused by the validator that says MESSAGE
refused() { out=$(r 2>&1) && rc=0 || rc=$?; assert_eq "$rc" 1 "$2 is refused"; assert_contains "$out" "$1" "by the validator"; reset_lock; }
reset_lock; r >/dev/null; s=$(cat "$d/out.spec")
assert_contains "$s" "Version:        45.0" "version is Tinkero's own"
assert_contains "$s" "Release:        3%{?dist}" "release is the lock's"
assert_contains "$s" "Requires:       (hyprland >= 0.57.2 with hyprland < 0.58)" "hyprland range is derived from the lock"
assert_contains "$s" "Requires:       (quickshell = 0.3.2^7.git2b4501a with quickshell >= 0.3.2^7.git2b4501a-1)" "quickshell pin is verbatim and needs Tinkero's patched release"
assert_contains "$s" "Requires:       xdg-utils" "xdg-utils is required: omarchy-launch-browser asks xdg-settings for the browser (issue #51)"
assert_contains "$s" "tinkero-nerd-fonts" "the Nerd font from the COPR is a hard requirement"
assert_contains "$s" "ppd-service" "power profiles through the virtual provide, not power-profiles-daemon"
if [[ $s != *power-profiles-daemon* ]]; then ok "power-profiles-daemon is not required by name"; else not_ok "power-profiles-daemon is not required by name"; fi
assert_contains "$s" " fcitx5" "fcitx5 is a hard requirement"
assert_contains "$s" " fastfetch" "fastfetch is a hard requirement (drives the About screen)"
assert_contains "$s" "Source0:        tinkero-src.tar.gz" "the one source is this repository"
assert_eq "$(grep -c '^Source' "$d/out.spec")" 1 "and there is no other"
assert_contains "$s" "%posttrans" "posttrans scriptlet present (plan 2F, PAM sync)"
assert_contains "$s" "/usr/bin/tinkero-pam-sync" "posttrans runs tinkero-pam-sync"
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

sed -i 's/^hyprland=.*/hyprland=0.09.1/' "$d/lock"
r >/dev/null; s2=$(cat "$d/out.spec")
assert_contains "$s2" "hyprland < 0.10" "a zero-padded minor is not read as octal"

TINKERO_LOCK=$d/lock TINKERO_BUILD_DATE='Thu|Sep' "$ROOT/build/render-spec" "$d/o2.spec" >/dev/null 2>&1; assert_eq "$?" 1 "a build date with unsupported characters is rejected"
out=$(TINKERO_BUILD_DATE='Thu Sep 17 2026' "$ROOT/build/render-spec" "$d/o3.spec" 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "the repository's own versions.lock renders"
rm -rf "$d"; finish
