#!/bin/bash
# The commands and the Hyprland configuration as Tinkero cut them for Fedora, run in a scratch home.
# PATH holds only stubs, desktop/bin and links to the tools needed, so no command of the host's
# session, package manager or network is reached.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); D=$ROOT/desktop; R=$D/bin; export LOG=$d/log
mkdir -p "$d/bin" "$d/tools" "$d/run"
for t in awk base64 basename bash cat chmod cksum cmp comm cp curl cut date dirname env find flock grep head id ionice jq ln ls md5sum mkdir mktemp mv nproc paste ps python3 readlink realpath rm rmdir sed seq sha256sum sleep sort stat stty tail tee timeout touch tr uname uniq wc xargs; do
  if p=$(type -P "$t"); then ln -s "$p" "$d/tools/$t"; fi
done
rm -f "$d/tools/curl"   # a stub below
# stub NAME [SCRIPT]: logs its arguments, then runs SCRIPT
stub() { printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n%s\n' "$1" "${2:-}" > "$d/bin/$1"; chmod +x "$d/bin/$1"; }
# shellcheck disable=SC2016  # the stubs read these at run time
{
  stub hyprctl 'case "$*" in *activeworkspace*) echo "{\"id\":3,\"tiledLayout\":\"${LAYOUT:-dwindle}\"}" ;; *getoption*) echo "{\"str\":\"dwindle\"}" ;; *-j*) echo "${CLIENTS:-[]}" ;; esac'
  stub pgrep 'exit 1'; stub pkill 'exit 1'; stub setsid 'exec "$@"'; stub uwsm-app
  stub rpm '[[ ${*: -1} == */owned.desktop ]] && echo owned-package'
  stub flatpak 'exit 1'
  stub nmcli '[[ -f $HOME/browsed ]] && echo full || echo portal'
  stub quickshell '[[ $* == *startup-cover* ]] || exit 0'
  stub systemd-cat 'shift 3; exec "$@"'
  stub systemd-run 'exit 0'
}
for s in curl sudo pkexec dnf gsettings dconf busctl gdbus systemctl notify-send magick ssh logger update-desktop-database xdg-settings brightnessctl dbus-update-activation-environment; do stub "$s"; done
export PATH=$d/bin:$R:$d/tools OMARCHY_PATH=$D XDG_RUNTIME_DIR=$d/run PYTHONDONTWRITEBYTECODE=1
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_DATA_DIRS XDG_STATE_HOME XDG_CACHE_HOME WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE NO_COLOR
newhome() { export HOME=$d/home; rm -rf "$HOME"; mkdir -p "$HOME/.config" "$HOME/.local/share/applications"; : > "$LOG"; }
lacks() { if grep -qF -- "$2" <<<"$1"; then not_ok "$3" "found '$2' in: ${1:0:300}"; else ok "$3"; fi; }
# code FILE...: without whole-line comments
code() { grep -hvE '^[[:space:]]*(#|--|//)' "$@"; }

# --- the default programs: no installing
for c in "browser firefox" "browser chromium" "terminal kitty" "editor helix" "dictation voxtype"; do
  newhome; read -r kind name <<<"$c"
  out=$("omarchy-default-$kind" "$name" 2>&1); rc=$?
  assert_eq "$rc" 1 "default $kind $name: exits 1 when it is not installed"
  assert_contains "$out" "is not installed" "default $kind $name: says so"
  assert_eq "$(cat "$LOG")" "" "default $kind $name: installs and changes nothing"
  assert_eq "$(find "$HOME" -type f)" "" "default $kind $name: writes nothing"
done
mkdir "$d/apps"; for c in firefox chromium-browser kitty hx voxtype; do printf '#!/bin/bash\n' > "$d/apps/$c"; chmod +x "$d/apps/$c"; done
newhome; PATH=$PATH:$d/apps omarchy-default-browser firefox >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "xdg-settings set default-web-browser org.mozilla.firefox.desktop" "default browser firefox: Fedora's desktop file"
newhome; PATH=$PATH:$d/apps omarchy-default-browser chromium >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "xdg-settings set default-web-browser chromium-browser.desktop" "default browser chromium: Fedora's desktop file"
newhome; PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1
assert_contains "$(cat "$HOME/.config/xdg-terminals.list")" "kitty.desktop" "default terminal kitty: recorded"
newhome; PATH=$PATH:$d/apps omarchy-default-editor helix >/dev/null 2>&1
assert_eq "$(omarchy-default-editor)" hx "default editor helix: Fedora's command"
printf '#!/bin/bash\necho "vi $*" >> "$LOG"\n' > "$d/apps/vi"; chmod +x "$d/apps/vi"
newhome; PATH=$PATH:$d/apps omarchy-launch-editor --inline note.txt >/dev/null 2>&1
assert_eq "$(cat "$LOG")" "vi -- note.txt" "editor: vi, which Fedora always has, when nothing is chosen and Neovim is absent"
newhome; PATH=$PATH:$d/apps omarchy-default-dictation voxtype >/dev/null 2>&1
assert_eq "$(omarchy-default-dictation)" voxtype "default dictation: recorded"
for b in hex superwhisper 'x/y'; do
  newhome; PATH=$PATH:$d/apps omarchy-default-dictation "$b" >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 1 "default dictation: $b is refused"
  mkdir -p "$HOME/.config/omarchy/defaults"; echo "$b" > "$HOME/.config/omarchy/defaults/dictation"
  omarchy-default-dictation >/dev/null 2>&1; rc=$?; assert_eq "$rc" 1 "default dictation: a saved $b is not used"
done
newhome; out=$(omarchy-setup-input mozc 2>&1); rc=$?
assert_eq "$rc" 1 "setup-input: exits 1 when the engine is not installed"
assert_contains "$out" "is not installed" "setup-input: says so"
lacks "$(cat "$LOG")" "dnf" "setup-input: installs nothing"
for p in $(jq -r '.[].packages[]' "$D/default/input-methods/presets.json"); do
  if grep -q "^$p"$'\tdnf\t' "$ROOT/distro/fedora/pkgmap.tsv"; then ok "setup-input: $p is on the name map"; else not_ok "setup-input: $p is on the name map"; fi
done

rm -rf "$d"; finish
