#!/bin/bash
# Static checks on the COPR package set under distro/fedora/specs/ (no rpm tooling needed).
source "$(dirname "$0")/lib.sh"
D=$ROOT/distro/fedora/specs
mapfile -t order < <(grep -vE '^\s*(#|$)' "$D/build-order.txt")
assert_eq "${#order[@]}" 23 "build-order.txt lists 23 packages"
specs=("$D"/*.spec); assert_eq "${#specs[@]}" 23 "there are 23 spec files in distro/fedora/specs (tinkero.spec.in is at the root)"
for s in "${specs[@]}"; do
  n=$(basename "$s" .spec)
  name=$(grep -m1 -E '^Name:' "$s" | awk '{print $2}')
  assert_eq "$name" "$n" "$n: Name matches the file name"
  printf '%s\n' "${order[@]}" | grep -qx "$n" || not_ok "$n is not in build-order.txt"
  assert_file "$s.sources" "$n: has a .sources pin file"
  grep -qE '^Release:\s+[0-9]+.*%\{\?dist\}' "$s" || not_ok "$n: Release must carry %{?dist}"
  # every remote source (not the vendor/zig-cache tarballs srpm.sh generates) has a sha256 pin:
  # names use spec macros, so compare counts, and require the pin lines to be well-formed
  urls=$(grep -E '^Source[0-9]*:' "$s" | grep -E '://|%\{[a-z_]*url\}' | grep -vcE 'vendor\.tar|zig-cache' || true)
  pins=$(grep -cvE '^\s*(#|$)' "$s.sources" || true)
  assert_eq "$pins" "$urls" "$n: one sha256 pin per remote source"
  bad=$(grep -vE '^\s*(#|$)' "$s.sources" | grep -vE '^[0-9a-f]{64}  \S+$' || true)
  [[ -z $bad ]] || not_ok "$n: malformed pin line" "$bad"
  # no dependency on the project we forked from, and no bar or launcher recommended in
  # gnome-keyring takes the secrets service from Fedora 45's oo7, in GNOME too
  hits=$(grep -nE '^(Requires|BuildRequires|Recommends|Suggests|Provides|Obsoletes|Conflicts):.*(omedora|wofi|nwg-panel|playerctl|whiptail|newt|gnome-keyring)' "$s" || true)
  [[ -z $hits ]] || not_ok "$n: forbidden dependency line" "$hits"
  hits=$(sed '/^%changelog/,$d' "$s" | grep -nE '^[^#]*agaspar' || true)
  [[ -z $hits ]] || not_ok "$n: names the COPR it was forked from" "$hits"
done
ok "per-spec checks ran"
in_order() { printf '%s\n' "${order[@]}" | grep -qx "$1"; }
if in_order omasnap; then ok "omasnap is in build-order.txt"; else not_ok "omasnap is in build-order.txt"; fi
# tinkero.spec.in still builds the 4.0.4 desktop; stage 2 of the Fedora 45 work puts it back
for p in tensaku voxtype ttfx tinkero; do
  if in_order "$p"; then not_ok "$p is not in build-order.txt"; else ok "$p is not in build-order.txt"; fi
done
assert_file "$ROOT/tinkero.spec.in" "tinkero.spec.in present at the root"
assert_file "$D/srpm.sh" "srpm.sh present"; assert_file "$D/macros.hyprland" "hyprland macros present"
assert_file "$D/herdr-libvt-only.patch" "herdr patch present"
assert_file "$D/quickshell-pam-acct-mgmt.patch" "quickshell patch present"
assert_contains "$(cat "$D/quickshell.spec")" "Patch0:             quickshell-pam-acct-mgmt.patch" "quickshell.spec applies the pam_acct_mgmt patch"
lock=$ROOT/upstream.lock
qs_rel=$(grep -m1 -E '^Release:' "$D/quickshell.spec" | awk '{print $2}' | sed 's/%.*//')
assert_eq "$qs_rel" "$(grep -E '^quickshell_release=' "$lock" | cut -d= -f2)" "quickshell.spec Release matches the lock's quickshell_release"
qs_commit=$(grep -m1 -E '^%global commit ' "$D/quickshell.spec" | awk '{print $3}')
assert_eq "$qs_commit" "$(grep -E '^quickshell_commit=' "$lock" | cut -d= -f2)" "quickshell.spec commit matches the lock's quickshell_commit"
hypr=$(grep -m1 -E '^Version:' "$D/hyprland.spec" | awk '{print $2}')
assert_eq "$hypr" "$(grep -E '^hyprland=' "$lock" | cut -d= -f2)" "hyprland.spec Version matches the lock"
qs=$(grep -m1 -E '^Version:' "$D/quickshell.spec" | awk '{print $2}')
assert_eq "$qs" "$(grep -E '^quickshell=' "$lock" | cut -d= -f2)" "quickshell.spec Version matches the lock"
assert_eq "$(grep -E '^fedora=' "$lock")" "fedora=45" "the lock names Fedora 45"
if grep -q 'bundled(lua)' "$D/hyprland.spec"; then not_ok "hyprland.spec uses Fedora's Lua 5.5"; else ok "hyprland.spec uses Fedora's Lua 5.5"; fi
# a package must start nothing in GNOME: no spec ships a systemd user preset
hits=$(grep -ln '%{_userpresetdir}' "${specs[@]}" || true)
if [[ -z $hits ]]; then ok "no spec enables a user unit by preset"; else not_ok "no spec enables a user unit by preset" "$hits"; fi
if grep -q "omedora-self" "$D/srpm.sh"; then not_ok "srpm.sh still has the self-source mode"; else ok "srpm.sh has no self-source mode"; fi
finish
