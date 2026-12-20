#!/bin/bash
# Static checks on the COPR package set under distro/fedora/specs/ (no rpm tooling needed).
source "$(dirname "$0")/lib.sh"
D=$ROOT/distro/fedora/specs
mapfile -t order < <(grep -vE '^\s*(#|$)' "$D/build-order.txt")
assert_eq "${#order[@]}" 25 "build-order.txt lists 25 packages: the 24 here and tinkero"
assert_eq "${order[-1]}" tinkero "tinkero is the last one, after everything it requires"
specs=("$D"/*.spec); assert_eq "${#specs[@]}" 24 "there are 24 spec files in distro/fedora/specs (tinkero.spec.in is at the root)"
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
for p in omasnap omarchy-screensaver; do
  if in_order "$p"; then ok "$p is in build-order.txt"; else not_ok "$p is in build-order.txt"; fi
done
for p in tensaku voxtype ttfx; do
  if in_order "$p"; then not_ok "$p is not in build-order.txt"; else ok "$p is not in build-order.txt"; fi
done
assert_file "$ROOT/tinkero.spec.in" "tinkero.spec.in present at the root"
assert_file "$D/srpm.sh" "srpm.sh present"; assert_file "$D/macros.hyprland" "hyprland macros present"
assert_file "$D/herdr-libvt-only.patch" "herdr patch present"
assert_file "$D/quickshell-pam-acct-mgmt.patch" "quickshell patch present"
assert_contains "$(cat "$D/quickshell.spec")" "Patch0:             quickshell-pam-acct-mgmt.patch" "quickshell.spec applies the pam_acct_mgmt patch"
# the screensaver: what it draws when the user has no file of their own says Tinkero, and its effects
# library, which Cargo takes from git, is built from the vendored copy and ships its licence
ss=$(cat "$D/omarchy-screensaver.spec")
if cmp -s "$ROOT/branding/logo.txt" "$D/omarchy-screensaver-logo.txt"; then ok "the screensaver's drawing is branding/logo.txt"; else not_ok "the screensaver's drawing is branding/logo.txt"; fi
logo=$(sed -nE 's/^Source([0-9]+):\s+omarchy-screensaver-logo\.txt$/\1/p' <<<"$ss")
assert_contains "$ss" "cp -f %{SOURCE${logo:-none}} assets/screensaver.txt" "omarchy-screensaver.spec replaces the drawing that says omarchy"
assert_contains "$ss" '[source."git+https://github.com/omacom/ttfx?tag=v0.5.1"]' "omarchy-screensaver.spec takes ttfx from the vendored crates"
assert_contains "$ss" "%license LICENSE.ttfx" "omarchy-screensaver.spec ships the licence of ttfx"
assert_contains "$ss" "%license NOTICE.ttfx" "omarchy-screensaver.spec ships the notice of ttfx, which credits the effects"
if sed -n '/^%check/,/^%files/p' <<<"$ss" | grep -v '^#' | grep -q '|'; then not_ok "omarchy-screensaver.spec: %check hides no exit status in a pipe"; else ok "omarchy-screensaver.spec: %check hides no exit status in a pipe"; fi
assert_contains "$ss" "Requires:       fontconfig" "omarchy-screensaver.spec requires what finds its font"
t=$(cat "$ROOT/tinkero.spec.in"); req=$(grep -E '^Requires:' <<<"$t" | tr ' ' '\n')
for p in omasnap omarchy-screensaver libatomic; do
  if grep -qx "$p" <<<"$req"; then ok "tinkero requires $p"; else not_ok "tinkero requires $p"; fi
done
# what the features of the menu, the keys and the panels run, also where Workstation has it already
for p in gpu-screen-recorder tesseract tesseract-langpack-eng ImageMagick v4l-utils /usr/bin/ffmpeg file nautilus ripgrep \
    vim-minimal pulseaudio-utils pipewire-utils upower iw iproute iputils dbus-tools libxkbcommon-utils dconf procps-ng gawk \
    libsecret python3 python3-gobject-base hostname; do
  if grep -qxF "$p" <<<"$req"; then ok "tinkero requires $p"; else not_ok "tinkero requires $p"; fi
done
# nothing here uses these: the icons are Adwaita's and the glyphs tinkero-nerd-fonts'
for p in pamixer udiskie yaru-icon-theme fontawesome-fonts-all; do
  if grep -qxF "$p" <<<"$req"; then not_ok "tinkero does not require $p"; else ok "tinkero does not require $p"; fi
  assert_eq "$(grep -rliE "\\b(${p%%-*}|${p%-icon-theme})\\b" "$ROOT"/{desktop,bin,provision,session,systemd,branding} | paste -sd' ')" "" "and nothing names $p"
done
if grep -qxE 'ffmpeg|ffmpeg-free' <<<"$req"; then not_ok "ffmpeg is required by path, so that RPM Fusion's will do"; else ok "ffmpeg is required by path, so that RPM Fusion's will do"; fi
if grep -E '^Recommends:' <<<"$t" | tr ' ' '\n' | grep -qx ddcutil; then ok "tinkero recommends ddcutil"; else not_ok "tinkero recommends ddcutil"; fi
# gnome-keyring takes the secrets service from oo7; tensaku and ttfx are not in the package set
for p in gnome-keyring tensaku ttfx; do
  if grep -qx "$p" <<<"$req"; then not_ok "tinkero does not require $p"; else ok "tinkero does not require $p"; fi
done
assert_contains "$(sed -n '/^%description/,/^%prep/p' <<<"$t" | tr '\n' ' ')" "built from parts of Omarchy v4.6.1" "the description says what Tinkero is built from"
if grep -qE 'hicolor|@TAG@|@COMMIT@' <<<"$t"; then not_ok "the template ships no upstream icon and names no upstream tag"; else ok "the template ships no upstream icon and names no upstream tag"; fi
lock=$ROOT/versions.lock
qs_rel=$(grep -m1 -E '^Release:' "$D/quickshell.spec" | awk '{print $2}' | sed 's/%.*//')
assert_eq "$qs_rel" "$(grep -E '^quickshell_release=' "$lock" | cut -d= -f2)" "quickshell.spec Release matches the lock's quickshell_release"
qs_commit=$(grep -m1 -E '^%global commit ' "$D/quickshell.spec" | awk '{print $3}')
assert_eq "$qs_commit" "$(grep -E '^quickshell_commit=' "$lock" | cut -d= -f2)" "quickshell.spec commit matches the lock's quickshell_commit"
hypr=$(grep -m1 -E '^Version:' "$D/hyprland.spec" | awk '{print $2}')
assert_eq "$hypr" "$(grep -E '^hyprland=' "$lock" | cut -d= -f2)" "hyprland.spec Version matches the lock"
qs=$(grep -m1 -E '^Version:' "$D/quickshell.spec" | awk '{print $2}')
assert_eq "$qs" "$(grep -E '^quickshell=' "$lock" | cut -d= -f2)" "quickshell.spec Version matches the lock"
if grep -q 'bundled(lua)' "$D/hyprland.spec"; then not_ok "hyprland.spec uses Fedora's Lua 5.5"; else ok "hyprland.spec uses Fedora's Lua 5.5"; fi
# a package must start nothing in GNOME: no spec ships a systemd user preset
hits=$(grep -ln '%{_userpresetdir}' "${specs[@]}" || true)
if [[ -z $hits ]]; then ok "no spec enables a user unit by preset"; else not_ok "no spec enables a user unit by preset" "$hits"; fi
# nor does one give a program more rights than its user has: no file capability, no setuid or setgid mode
raises() { sed '/^%changelog/,$d' "$1" | grep -nE '^[^#]*(\b(setcap|setpriv)\b|%caps|%attr\( *0?[2-7][0-7]{3} *,|\b(chmod|install)\b.*[[:space:]](-[A-Za-z]*m *|--mode[= ])?0?[2-7][0-7]{3}\b|\bchmod +[ugoa]*\+[rwxt]*s)'; }
for x in 'setcap cap_sys_admin+ep %{_bindir}/x || :' '%caps(cap_sys_admin=ep) /usr/bin/x' '%attr(4755,root,root) /usr/bin/x' '%attr(2755, root, root) /usr/bin/x' 'chmod u+s /usr/bin/x' 'install -Dm4755 x /usr/bin/x' 'install -m 4755 x /usr/bin/x'; do
  if raises <(echo "$x") >/dev/null; then ok "found in a spec: $x"; else not_ok "found in a spec: $x"; fi
done
for x in '%attr(0644,root,root) /etc/x' 'install -Dm0755 x /usr/bin/x' 'install -Dpm 755 x /usr/bin/x' '# setcap is not used'; do
  if raises <(echo "$x") >/dev/null; then not_ok "allowed in a spec: $x"; else ok "allowed in a spec: $x"; fi
done
# nor does one set a kernel module's options: they are the whole computer's, GNOME's too
for s in "${specs[@]}" "$ROOT/tinkero.spec.in"; do
  hits=$(sed '/^%changelog/,$d' "$s" | grep -nE '^[^#]*modprobe\.d' || true)
  if [[ -z $hits ]]; then ok "no kernel module option in $(basename "$s")"; else not_ok "no kernel module option in $(basename "$s")" "$hits"; fi
done
assert_contains "$(grep '^%meson ' "$D/gpu-screen-recorder.spec")" "-Dnvidia_suspend_fix=false" "the recorder is built without its NVIDIA kernel option"
for s in "${specs[@]}" "$ROOT/tinkero.spec.in"; do
  hits=$(raises "$s" || true)
  if [[ -z $hits ]]; then ok "$(basename "$s"): no file capability and no setuid or setgid program"; else not_ok "$(basename "$s"): no file capability and no setuid or setgid program" "$hits"; fi
done
if grep -q "omedora-self" "$D/srpm.sh"; then not_ok "srpm.sh still has the self-source mode"; else ok "srpm.sh has no self-source mode"; fi
finish
