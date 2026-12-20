#!/bin/bash
# The commands and the Hyprland configuration as Tinkero cut them for Fedora, run in a scratch home.
# PATH holds only stubs, desktop/bin and links to the tools needed, so no command of the host's
# session, package manager or network is reached.
# shellcheck disable=SC2016  # whole file: stubs and searched texts hold variables of their own
source "$(dirname "$0")/lib.sh"
d=$(mktmp); D=$ROOT/desktop; R=$D/bin; export LOG=$d/log
mkdir -p "$d/bin" "$d/tools" "$d/run"
for t in awk base64 basename bash cat chmod cksum cmp comm cp curl cut date dirname env find flock grep head id install ionice jq ln ls md5sum mkdir mktemp mv nproc paste ps python3 readlink realpath rm rmdir sed seq sha256sum sleep sort stat stty tac tail tee timeout touch tr truncate uname uniq wc xargs; do
  if p=$(type -P "$t"); then ln -s "$p" "$d/tools/$t"; fi
done
rm -f "$d/tools/curl"   # a stub below
# stub NAME [SCRIPT]: logs its arguments, then runs SCRIPT
stub() { printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n%s\n' "$1" "${2:-}" > "$d/bin/$1"; chmod +x "$d/bin/$1"; }
{
  stub hyprctl 'case "$*" in *activeworkspace*) echo "{\"id\":3,\"tiledLayout\":\"${LAYOUT:-dwindle}\"}" ;; *getoption*) echo "{\"str\":\"dwindle\"}" ;; *-j*) echo "${CLIENTS:-[]}" ;; *binds*) printf "%s\n" "${BINDS:-}" ;; esac'
  stub pgrep 'exit 1'; stub pkill 'exit 1'; stub setsid 'exec "$@"'; stub uwsm-app
  # rpm: -q answers from $RPMS; -qf says on stdout, as rpm does, that nobody owns a file
  stub rpm 'f=${*: -1}; case $1 in -q) [[ " ${RPMS:-} " == *" $f "* ]] ;; -qf) [[ $f == */owned.desktop ]] && echo owned-package || { echo "file $f is not owned by any package"; exit 1; } ;; esac'
  stub flatpak '[[ $1 == info && " ${FLATPAKS:-} " == *" ${*: -1} "* ]]'
  stub nmcli '[[ -f $HOME/browsed ]] && echo full || echo portal'
  stub quickshell '[[ $* == *startup-cover* ]] || exit 0'
  stub systemd-cat 'shift 3; exec "$@"'
  stub systemd-run; stub xkbcli
}
for s in curl sudo pkexec dnf gsettings dconf busctl gdbus systemctl notify-send magick ssh logger update-desktop-database xdg-settings brightnessctl dbus-update-activation-environment xdg-mime; do stub "$s"; done
export TINKERO_PKG_LIB=$ROOT/distro/fedora/lib/pkg.sh TINKERO_PKGMAP=$ROOT/distro/fedora/pkgmap.tsv
export PATH=$d/bin:$R:$d/tools OMARCHY_PATH=$D XDG_RUNTIME_DIR=$d/run PYTHONDONTWRITEBYTECODE=1
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_DATA_DIRS XDG_STATE_HOME XDG_CACHE_HOME WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE NO_COLOR
newhome() { export HOME=$d/home; rm -rf "$HOME"; mkdir -p "$HOME/.config" "$HOME/.local/share/applications"; : > "$LOG"; }
lacks() { if grep -qF -- "$2" <<<"$1"; then not_ok "$3" "found '$2' in: ${1:0:300}"; else ok "$3"; fi; }
# code FILE...: without whole-line comments
code() { grep -hvE '^[[:space:]]*(#|--|//)' "$@"; }

# --- themes
newhome; out=$(OMARCHY_THEME_WAIT=1 omarchy-theme-set nord 2>&1 </dev/null); rc=$?
assert_eq "$rc" 0 "theme-set nord: succeeds"
lacks "$out" "retint failed" "theme-set nord: no retint is reported as failed"
lacks "$out" "not found" "theme-set nord: calls nothing that is missing"
lacks "$(cat "$LOG")" "not applied" "theme-set nord: no 'not applied' warning"
assert_eq "$(cat "$HOME/.local/state/omarchy/current/theme.name")" nord "theme-set nord: is the current theme"
assert_file "$HOME/.local/state/omarchy/current/theme/foot.ini" "theme-set nord: the templates are rendered"
assert_contains "$(cat "$LOG")" "hyprctl --instance 0 reload" "theme-set nord: Hyprland reloads"
# GTK 3 has no dark Adwaita on Fedora: adw-gtk3-theme brings one
for t in "nord adw-gtk3-dark" "catppuccin-latte adw-gtk3"; do
  newhome; DBUS_SESSION_BUS_ADDRESS=none OMARCHY_THEME_WAIT=1 omarchy-theme-set "${t% *}" >/dev/null 2>&1 </dev/null
  assert_eq "$(grep -c "gsettings set org.gnome.desktop.interface gtk-theme ${t#* }\$" "$LOG")" 1 "theme-set ${t% *}: GTK 3 programs get ${t#* }"
done
assert_contains "$(grep '^Requires:' "$ROOT/tinkero.spec.in")" "adw-gtk3-theme" "which the package requires"
# desktop/ holds no wallpapers and no logo: those are the build's. Give the theme a picture, as it has in the payload.
newhome; mkdir -p "$HOME/.config/omarchy/backgrounds/nord"; echo x > "$HOME/.config/omarchy/backgrounds/nord/1-sea.png"
out=$(OMARCHY_THEME_HEADLESS=1 omarchy-theme-set nord 2>&1 </dev/null); rc=$?
assert_eq "$rc:$out" "0:" "theme-set, headless: succeeds and says nothing"
assert_eq "$(omarchy-theme-default)" tokyo-night "the default theme is tokyo-night"
assert_file "$D/themes/tokyo-night/colors.toml" "which is held"
assert_eq "$(omarchy-theme-list --folders | paste -sd' ')" "$(cd "$D/themes" && printf '%s\n' * | sort -u | paste -sd' ')" "every held theme is offered, on any computer"
newhome; mkdir -p "$HOME/.local/state/omarchy/current"; : > "$HOME/pic.png"
out=$(omarchy-theme-bg-set "$HOME/pic.png" 2>&1); lacks "$out" "not found" "bg-set: calls nothing that is missing"
assert_symlink "$HOME/.local/state/omarchy/current/background" "$HOME/pic.png" "bg-set: changes the background without a shell"
cp "$HOME/pic.png" "$HOME/PIC 2.JPG"; omarchy-theme-bg-set "$HOME/PIC 2.JPG" >/dev/null 2>&1
assert_symlink "$HOME/.local/state/omarchy/current/background" "$HOME/PIC 2.JPG" "bg-set: a picture's name may be in capitals"
# pictures only: there is no video background
for f in clip.mp4 CLIP.WEBM notes.txt plain; do
  : > "$HOME/$f"; : > "$LOG"; out=$(omarchy-theme-bg-set "$HOME/$f" 2>&1); rc=$?
  assert_eq "$rc" 1 "bg-set $f: fails"; assert_contains "$out" "Not a picture" "bg-set $f: says why"
  assert_symlink "$HOME/.local/state/omarchy/current/background" "$HOME/PIC 2.JPG" "bg-set $f: the background stays"
  assert_eq "$(cat "$LOG")" "" "bg-set $f: and the shell is told nothing"
done
# (a thumbnailer for videos is at hand, so that nothing but the cut leaves them out)
stub ffmpegthumbnailer 'while [[ $# -gt 0 ]]; do [[ $1 != -o ]] || : > "$2"; shift; done'
# a theme's pictures are offered and its videos are not, whatever was chosen before
newhome; current=$HOME/.local/state/omarchy/current; own=$HOME/.config/omarchy/backgrounds/nord
mkdir -p "$own" "$current" "$HOME/.local/state/omarchy/theme-backgrounds"; : > "$own/0.mp4"; : > "$own/1.png"
echo "$own/0.mp4" > "$HOME/.local/state/omarchy/theme-backgrounds/nord"; ln -s "$own/0.mp4" "$current/background"
out=$(OMARCHY_THEME_WAIT=1 omarchy-theme-set nord 2>&1 </dev/null); rc=$?
assert_eq "$rc" 0 "theme-set over a video background: succeeds"
assert_symlink "$current/background" "$own/1.png" "theme-set: takes a picture, not the video remembered for the theme"
assert_eq "$(find "$HOME/.cache/omarchy/background-transitions" -name '*.mp4' 2>/dev/null)" "" "theme-set: no video is copied for the transition"
assert_eq "$(omarchy-menu-images --lazy-thumbnails --print-rows --selected "$own/0.mp4" "$own" 2>/dev/null | cut -f1)" "$own/1.png" "menu-images: pictures only"
assert_eq "$("$D/shell/plugins/image-picker/list.sh" "$own" 2>/dev/null | cut -f1)" "$own/1.png" "image picker: pictures only"
t=$HOME/.config/omarchy/themes/mine; mkdir -p "$t/backgrounds"; : > "$t/preview.mp4"; : > "$t/backgrounds/0.webm"; : > "$t/backgrounds/1.png"
assert_eq "$(omarchy-theme-switcher --print-rows 2>/dev/null | cut -f1 | grep /mine)" "$HOME/.cache/omarchy/theme-selector/previews/mine.png" "theme-switcher: a theme is shown by a picture"
assert_eq "$(readlink "$HOME/.cache/omarchy/theme-selector/previews/mine.png")" "$t/backgrounds/1.png" "theme-switcher: the first picture it has"
ln -nsf "$own/0.mp4" "$current/background"; : > "$LOG"
assert_eq "$(omarchy-bar-text-color top 26 '#ffffff' '#000000' --screen 1920x1080)" "#ffffff" "bar-text-color: a link at a video answers as a missing one"
lacks "$(cat "$LOG")" "magick" "bar-text-color: and no video is decoded"
rm "$d/bin/ffmpegthumbnailer"
newhome; out=$(omarchy-hyprland-corners rounded 2>&1); rc=$?
assert_eq "$rc" 0 "corners: succeeds"; lacks "$out" "not found" "corners: calls nothing that is missing"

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
# A choice made here is the session's alone: it goes to the lists that only Hyprland reads, and GNOME's stay.
# defaults FILE: its [Default Applications], sorted
defaults() { sed -n '/^\[Default Applications\]/,/^\[[^D]/p' "$1" | grep "=" | sort; }
own=$'[Added Associations]\ntext/html=mine.desktop;\n\n[Default Applications]\nimage/png=mine.desktop\ntext/html=mine.desktop'
newhome; cfg=$HOME/.config; printf '%s\n' "$own" > "$cfg/mimeapps.list"; cp "$cfg/mimeapps.list" "$d/gnome.list"
gnome_kept() { if cmp -s "$cfg/mimeapps.list" "$d/gnome.list"; then ok "$1: GNOME's mimeapps.list is as it was"; else not_ok "$1: GNOME's mimeapps.list is as it was" "$(cat "$cfg/mimeapps.list")"; fi; }
mkdir -p "$d/share2/applications"; printf '[Desktop Entry]\nExec=firefox %%u\n' > "$d/share2/applications/org.mozilla.firefox.desktop"
PATH=$PATH:$d/apps omarchy-default-browser firefox >/dev/null 2>&1; rc=$?
assert_eq "$rc" 0 "default browser firefox: succeeds"
assert_eq "$(defaults "$cfg/hyprland-mimeapps.list" 2>&1)" $'text/html=org.mozilla.firefox.desktop\nx-scheme-handler/http=org.mozilla.firefox.desktop\nx-scheme-handler/https=org.mozilla.firefox.desktop' "default browser firefox: links and pages, in the session's own list"
gnome_kept "default browser"
lacks "$(cat "$LOG")" "xdg-settings" "default browser: xdg-settings, which writes GNOME's list, is not asked"
for x in Hyprland "" GNOME; do
  assert_eq "$(PATH=$PATH:$d/apps XDG_DATA_DIRS=$d/share2 XDG_CURRENT_DESKTOP=$x omarchy-default-browser 2>&1)" firefox "default browser: and is firefox then (desktop '$x')"
done
PATH=$PATH:$d/apps omarchy-default-browser chromium >/dev/null 2>&1
assert_eq "$(grep -c 'chromium-browser.desktop$' "$cfg/hyprland-mimeapps.list"):$(grep -c firefox "$cfg/hyprland-mimeapps.list")" "3:0" "default browser chromium: takes its place"
PATH=$PATH:$d/apps omarchy-default-editor helix >/dev/null 2>&1; rc=$?
assert_eq "$rc:$(PATH=$PATH:$d/apps omarchy-default-editor)" "0:hx" "default editor helix: Fedora's command"
types=$(sed -n 's/^MimeType=//p' "$D/applications/omarchy-launch-editor.desktop" | tr ';' '\n' | sed '/^$/d' | sort)
assert_eq "$(sed -n 's/=omarchy-launch-editor.desktop$//p' "$cfg/hyprland-mimeapps.list" | sort)" "$types" "default editor helix: every text type, in the session's own list"
gnome_kept "default editor"
assert_eq "$(grep -c 'chromium-browser.desktop$' "$cfg/hyprland-mimeapps.list")" 3 "default editor: the browser stays"
assert_eq "$(find "$HOME/.local/share/applications" -type f)" "" "default editor: no launcher is written to the home folder"
# an agent's launcher does go there, but makes no cache of file types where there was none
newhome; apps=$HOME/.local/share/applications; omarchy-agent-launcher claude
assert_eq "$(ls "$apps"):$(cat "$LOG")" "omarchy-agent-claude.desktop:" "agent launcher: written, and no cache with it"
: > "$apps/mimeinfo.cache"; omarchy-agent-launcher claude
assert_eq "$(cat "$LOG")" "update-desktop-database $apps" "agent launcher: a cache that is there is kept right"
# a browser chosen in GNOME is the session's too, until one is chosen here
newhome; printf '[Default Applications]\nx-scheme-handler/http=org.mozilla.firefox.desktop\n' > "$HOME/.config/mimeapps.list"
assert_eq "$(PATH=$PATH:$d/apps XDG_DATA_DIRS=$d/share2 omarchy-default-browser 2>&1)" firefox "default browser: GNOME's, when none is chosen here"
# and without any list, the first that the caches name, but not the launcher that only asks this command again
newhome; printf '[MIME Cache]\nx-scheme-handler/https=omarchy-browser.desktop;org.mozilla.firefox.desktop;\n' > "$d/share2/applications/mimeinfo.cache"
assert_eq "$(PATH=$PATH:$d/apps XDG_DATA_DIRS=$d/share2 omarchy-default-browser 2>&1)" firefox "default browser: the first installed one, when no list names any"
assert_eq "$(grep -c '^xdg-' "$LOG")" 0 "default browser: found without xdg-settings or xdg-mime"

# the list itself: every other line and a link to a dotfiles folder survive
newhome; cfg=$HOME/.config; mkdir "$HOME/dots"; ln -s ../dots/apps.list "$cfg/hyprland-mimeapps.list"
printf '# mine\n%s\nx-scheme-handler/http=a.desktop;b.desktop;\nx-scheme-handler/httpx=c.desktop\nx-scheme-handler/http = d.desktop\n\n[Removed Associations]\nx-scheme-handler/http=e.desktop;' "$own" > "$HOME/dots/apps.list"
chmod 600 "$HOME/dots/apps.list"
omarchy-cmd-set-default-app new.desktop x-scheme-handler/http text/html 2>/dev/null; rc=$?
assert_eq "$rc" 0 "set-default-app: succeeds"
assert_symlink "$cfg/hyprland-mimeapps.list" ../dots/apps.list "set-default-app: a linked list stays a link"
assert_eq "$(cat "$HOME/dots/apps.list")" $'# mine\n[Added Associations]\ntext/html=mine.desktop;\n\n[Default Applications]\nx-scheme-handler/http=new.desktop\ntext/html=new.desktop\nimage/png=mine.desktop\nx-scheme-handler/httpx=c.desktop\n\n[Removed Associations]\nx-scheme-handler/http=e.desktop;' "set-default-app: every other line survives"
assert_eq "$(stat -c %a "$HOME/dots/apps.list")" 600 "set-default-app: and the file's mode"
cp "$HOME/dots/apps.list" "$d/before"; omarchy-cmd-set-default-app new.desktop x-scheme-handler/http text/html
assert_eq "$(cat "$HOME/dots/apps.list")" "$(cat "$d/before")" "set-default-app: a second time changes nothing"
newhome; printf '[Added Associations]\na/b=c.desktop;\n' > "$HOME/.config/hyprland-mimeapps.list"; omarchy-cmd-set-default-app new.desktop text/plain
assert_eq "$(cat "$HOME/.config/hyprland-mimeapps.list")" $'[Added Associations]\na/b=c.desktop;\n\n[Default Applications]\ntext/plain=new.desktop' "set-default-app: a list without defaults gets them at its end"
printf '\r\n[Default Applications]\r\ntext/plain=old.desktop\r\nimage/png=mine.desktop\r\n' > "$HOME/.config/hyprland-mimeapps.list"; omarchy-cmd-set-default-app new.desktop text/plain
assert_eq "$(tr -d '\r' < "$HOME/.config/hyprland-mimeapps.list")" $'\n[Default Applications]\ntext/plain=new.desktop\nimage/png=mine.desktop' "set-default-app: a list with CRLF endings is read too"
XDG_CONFIG_HOME=$HOME/other omarchy-cmd-set-default-app new.desktop text/plain; assert_file "$HOME/other/hyprland-mimeapps.list" "set-default-app: XDG_CONFIG_HOME, also when it is not there yet"
newhome; list=$HOME/.config/hyprland-mimeapps.list
for c in "" "a.desktop" "a text/plain" "a.desktop text" "a.desktop text/plain=b" "x/a.desktop text/plain"; do
  # shellcheck disable=SC2086  # words on purpose
  omarchy-cmd-set-default-app $c >/dev/null 2>&1; rc=$?; assert_eq "$rc:$(find "$HOME" -type f)" "1:" "set-default-app: '$c' is refused"
done
# a list that cannot be written: root may write anything, so the obstacle is a folder in its place, and one it would sit in
mkdir "$list"; out=$(PATH=$PATH:$d/apps omarchy-default-browser firefox 2>&1); rc=$?
assert_eq "$rc:$(find "$HOME" -type f)" "1:" "default browser: fails when the list cannot be written, and leaves nothing behind"
lacks "$(cat "$LOG")" "now the default" "default browser: and does not say it is set"
told() { assert_contains "$(cat "$LOG")" "$1 could not be made the default" "default $2: and a notification says so, for the menu shows no output"; assert_contains "$(cat "$LOG")" "$3" "default $2: with the reason"; lacks "$(cat "$LOG")" "now the default" "default $2: and nothing says it is set"; }
told Firefox browser "$list is not a file"; : > "$LOG"
out=$(PATH=$PATH:$d/apps omarchy-default-editor helix 2>&1); rc=$?
assert_eq "$rc:$(find "$HOME" -type f)" "1:" "default editor: the same"
told Helix editor "$list is not a file"
rmdir "$list"; mkdir -p "$HOME/.local/state/omarchy/defaults/editor"; : > "$LOG"; PATH=$PATH:$d/apps omarchy-default-editor helix >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "default editor: fails when the choice cannot be recorded"; told Helix editor "defaults/editor"
# a list that may not be changed is left alone, and the message names it, not a temporary file
printf '[Default Applications]\ntext/plain=old.desktop\n' > "$list"; cp "$list" "$d/before"
stub mktemp 'echo "mktemp: failed to create file via template ${*: -1}: Read-only file system" >&2; exit 1'
out=$(omarchy-cmd-set-default-app a.desktop text/plain 2>&1); rc=$?; rm "$d/bin/mktemp"
assert_eq "$rc:$out" "1:omarchy-cmd-set-default-app: cannot write $list" "set-default-app: a folder that is read-only"
assert_eq "$(cat "$list")" "$(cat "$d/before")" "set-default-app: and the list is as it was"
if ((EUID)); then
  chmod 444 "$list"; out=$(omarchy-cmd-set-default-app a.desktop text/plain 2>&1); rc=$?
  assert_eq "$rc:$out:$(cat "$list")" "1:omarchy-cmd-set-default-app: cannot write $list:$(cat "$d/before")" "set-default-app: a read-only list"
else ok "set-default-app: a read-only list: skipped, root may write it"; fi
rm -rf "$list" "$HOME/.local/state"; rm -r "$HOME/.config"; : > "$HOME/.config"; omarchy-cmd-set-default-app a.desktop text/plain 2>/dev/null; rc=$?
assert_eq "$rc:$(find "$HOME" -type f)" "1:$HOME/.config" "set-default-app: fails when there can be no folder for the list"

newhome; cfg=$HOME/.config; PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1
assert_eq "$(grep -v '^#' "$cfg/hyprland-xdg-terminals.list" 2>&1)" "kitty.desktop" "default terminal kitty: recorded for the session"
assert_eq "$(ls "$cfg")" hyprland-xdg-terminals.list "default terminal kitty: and nowhere else"
assert_eq "$(PATH=$PATH:$d/apps omarchy-default-terminal)" kitty "default terminal kitty: and read back"
printf '# mine\nghostty-mine.desktop\n/execarg_default:x.desktop:-x\n' > "$cfg/hyprland-xdg-terminals.list"
PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1; cp "$cfg/hyprland-xdg-terminals.list" "$d/before"
assert_eq "$(tail -n 4 "$cfg/hyprland-xdg-terminals.list")" $'kitty.desktop\n# mine\nghostty-mine.desktop\n/execarg_default:x.desktop:-x' "default terminal: a user's own lines stay, after the choice"
PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1; assert_eq "$(cat "$cfg/hyprland-xdg-terminals.list")" "$(cat "$d/before")" "default terminal: a second time changes nothing"
rm "$cfg/hyprland-xdg-terminals.list"; mkdir "$cfg/hyprland-xdg-terminals.list"; : > "$LOG"
PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1; rc=$?; assert_eq "$rc" 1 "default terminal: fails when the list cannot be written"
told Kitty terminal "$cfg/hyprland-xdg-terminals.list is not a file"
# a full disk, here a limit on the size of a file: the lines that were there survive, behind a link too
rmdir "$cfg/hyprland-xdg-terminals.list"; mkdir "$HOME/dots"; ln -s ../dots/terminals "$cfg/hyprland-xdg-terminals.list"
for i in {1..200}; do echo "terminal-$i.desktop"; done > "$HOME/dots/terminals"; cp "$HOME/dots/terminals" "$d/before"; : > "$LOG"
(trap '' XFSZ; ulimit -f 1; PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1); rc=$?
assert_eq "$rc" 1 "default terminal: fails when the disk is full"
if cmp -s "$HOME/dots/terminals" "$d/before"; then ok "default terminal: and the old list is whole"; else not_ok "default terminal: and the old list is whole" "$(wc -l < "$HOME/dots/terminals") lines of 200"; fi
assert_eq "$(ls "$HOME/dots")" terminals "default terminal: and no temporary file is left"; told Kitty terminal "terminals"
chmod 600 "$HOME/dots/terminals"; PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1
assert_symlink "$cfg/hyprland-xdg-terminals.list" ../dots/terminals "default terminal: a linked list stays a link"
assert_eq "$(stat -c %a "$HOME/dots/terminals"):$(grep -c '^terminal-' "$HOME/dots/terminals"):$(sed -n 3p "$HOME/dots/terminals")" "600:200:kitty.desktop" "default terminal: with its mode and its lines, the choice first"
if ((EUID)); then
  cp "$HOME/dots/terminals" "$d/before"; chmod 444 "$HOME/dots/terminals"; : > "$LOG"; PATH=$PATH:$d/apps omarchy-default-terminal foot >/dev/null 2>&1
  PATH=$PATH:$d/apps omarchy-default-terminal kitty >/dev/null 2>&1; rc=$?; assert_eq "$rc:$(cmp "$HOME/dots/terminals" "$d/before")" "1:" "default terminal: a read-only list is left alone"
else ok "default terminal: a read-only list: skipped, root may write it"; fi
# what opens: the user's xdg-terminals.list, unless one was chosen for the session, and foot by the session's own list
tdir=$d/tsession; mkdir -p "$tdir/applications" "$tdir/xdg-terminal-exec"; cp "$D/applications/foot.desktop" "$tdir/applications/"
cp "$D/default/xdg-terminal-exec/hyprland-xdg-terminals.list" "$tdir/xdg-terminal-exec/"
printf '[Desktop Entry]\nExec=kitty\nX-TerminalArgExec=--\nX-TerminalArgAppId=--class=\nX-TerminalArgDir=--directory=\n' > "$tdir/applications/kitty.desktop"
printf '#!/bin/bash\n' > "$d/apps/foot"; chmod +x "$d/apps/foot"
opens() { : > "$LOG"; PATH=$PATH:$d/apps XDG_DATA_DIRS=$tdir XDG_CURRENT_DESKTOP=Hyprland omarchy-launch-terminal --dir=/ >/dev/null 2>&1; grep -oE -- '-- [a-z-]+' "$LOG" | head -1; PATH=$PATH:$d/apps XDG_DATA_DIRS=$tdir XDG_CURRENT_DESKTOP=Hyprland omarchy-default-terminal; }
newhome; assert_eq "$(opens)" $'-- foot\nfoot' "terminal: foot when nothing is chosen"
echo kitty.desktop > "$HOME/.config/xdg-terminals.list"; assert_eq "$(opens)" $'-- kitty\nkitty' "terminal: the user's xdg-terminals.list wins over the session's default"
PATH=$PATH:$d/apps omarchy-default-terminal foot >/dev/null 2>&1; assert_eq "$(opens)" $'-- foot\nfoot' "terminal: and the choice made here over that"
assert_eq "$(cat "$HOME/.config/xdg-terminals.list")" kitty.desktop "terminal: which is left as it was"
rm "$d/apps/foot"
printf '#!/bin/bash\necho "vi $*" >> "$LOG"\n' > "$d/apps/vi"; chmod +x "$d/apps/vi"
newhome; PATH=$PATH:$d/apps omarchy-launch-editor --inline note.txt >/dev/null 2>&1
assert_eq "$(cat "$LOG")" "vi -- note.txt" "editor: vi, which Fedora always has, when nothing is chosen and Neovim is absent"
# With no editor chosen and no Neovim, a window's editor is the one GNOME would open the file with.
S=/usr/share/tinkero/session
stub gio 'echo "gio: desktop=$XDG_CURRENT_DESKTOP dirs=$XDG_DATA_DIRS" >> "$LOG"; [[ -z ${GIO:-} ]] && echo "No default applications for “text/plain”" || echo "Default application for “text/plain”: $GIO"'
printf '#!/bin/bash\necho "tui $*" >> "$LOG"\n' > "$d/bin/omarchy-launch-tui"; chmod +x "$d/bin/omarchy-launch-tui"
edit() { : > "$LOG"; PATH=$PATH:$d/apps XDG_CURRENT_DESKTOP=Hyprland XDG_DATA_DIRS=$S:/a:/b omarchy-launch-editor "$@" >/dev/null 2>&1; grep -v '^gio' "$LOG"; }
export WAYLAND_DISPLAY=wayland-1
newhome; assert_eq "$(GIO=org.gnome.TextEditor.desktop edit "/x/my note.txt")" "$(printf 'setsid uwsm-app -- org.gnome.TextEditor.desktop /x/my note.txt\nuwsm-app -- org.gnome.TextEditor.desktop /x/my note.txt')" "editor: GNOME's, when nothing is chosen and Neovim is absent"
assert_eq "$(grep '^gio' "$LOG")" $'gio mime text/plain\ngio: desktop=GNOME dirs=/a:/b' "editor: asked as GNOME, without the session's folder"
assert_eq "$(GIO=org.gnome.TextEditor.desktop edit "my note.txt" | tail -1)" "uwsm-app -- org.gnome.TextEditor.desktop $PWD/my note.txt" "editor: GNOME's gets the whole path, for uwsm makes a wrong address of a relative one"
assert_eq "$(GIO=org.gnome.TextEditor.desktop edit | tail -1)" "uwsm-app -- org.gnome.TextEditor.desktop" "editor: GNOME's, without a file"
assert_eq "$(GIO=omarchy-launch-editor.desktop edit n.txt)" "tui vi -- n.txt" "editor: vi when that is this command itself, which is not started again"
assert_eq "$(GIO='' edit n.txt)" "tui vi -- n.txt" "editor: vi when GNOME has none"
assert_eq "$(GIO=org.gnome.TextEditor.desktop edit --terminal n.txt)" "vi -- n.txt" "editor: vi in a terminal"
assert_eq "$(GIO=org.gnome.TextEditor.desktop edit --inline n.txt)" "vi -- n.txt" "editor: vi for a program that waits for it (\$EDITOR)"
assert_eq "$(GIO=org.gnome.TextEditor.desktop WAYLAND_DISPLAY='' edit n.txt)" "tui vi -- n.txt" "editor: vi without a display"
PATH=$PATH:$d/apps omarchy-default-editor helix >/dev/null 2>&1
assert_eq "$(GIO=org.gnome.TextEditor.desktop edit n.txt)" "tui hx -- n.txt" "editor: the chosen one"
mv "$d/apps/hx" "$d/hx"; assert_eq "$(GIO=org.gnome.TextEditor.desktop edit n.txt | tail -1)" "uwsm-app -- org.gnome.TextEditor.desktop $PWD/n.txt" "editor: GNOME's again when the chosen one was uninstalled"
assert_eq "$(GIO=omarchy-launch-editor.desktop edit n.txt)" "tui vi -- n.txt" "editor: or vi"; mv "$d/hx" "$d/apps/hx"
unset WAYLAND_DISPLAY; rm "$d/bin/omarchy-launch-tui"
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
assert_eq "$out" "fcitx5-mozc is not installed" "setup-input: says so, and nothing else"
lacks "$(cat "$LOG")" "dnf" "setup-input: installs nothing"
# a Fcitx on the bus that has mozc and keeps the group it is given
stub fcitx5-remote '[[ $1 == -q ]] && echo Default; exit 0'
stub busctl 'case "$*" in *AvailableInputMethods*) echo "{\"data\":[[[\"mozc\",\"Mozc\",\"\",\"\",\"\",\"ja\",true]]]}" ;; *SetInputMethodGroupInfo*) touch "$HOME/has-mozc" ;;
  *InputMethodGroupInfo*) [[ -f $HOME/has-mozc ]] && m=",[\"mozc\",\"\"]"; echo "{\"data\":[\"us\",[[\"keyboard-us\",\"\"]${m:-}]]}" ;; esac'
newhome; out=$(RPMS=fcitx5-mozc omarchy-setup-input mozc 2>&1); rc=$?
assert_eq "$rc" 0 "setup-input: succeeds when the engine is installed"
lacks "$out" "not found" "setup-input: calls nothing that is missing"; lacks "$out" "is not installed" "setup-input: and does not say it is missing"
assert_contains "$(cat "$LOG")" "SetInputMethodGroupInfo ssa(ss) Default us 2 keyboard-us  mozc" "setup-input: the engine joins Fcitx's group"
lacks "$(cat "$LOG")" "dnf" "setup-input: and nothing is installed"
rm "$d/bin/fcitx5-remote"; stub busctl
# nothing chosen, or the choice is gone: the command that names the editor and the one that opens it agree
editors() { omarchy-default-editor 2>&1; : > "$LOG"; omarchy-launch-editor --inline f >/dev/null 2>&1; cat "$LOG"; }
mkdir "$d/ed1" "$d/ed2"; for c in ed1/vi ed2/vi ed2/nvim ed2/hx; do printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "${c#*/}" > "$d/$c"; chmod +x "$d/$c"; done
choose() { newhome; [[ -z $1 ]] || { mkdir -p "$HOME/.local/state/omarchy/defaults"; echo "$1" > "$HOME/.local/state/omarchy/defaults/editor"; }; }
for c in ":ed1:vi" ":ed2:nvim" "hx:ed1:vi" "hx:ed2:hx" "zeditor:ed2:nvim"; do IFS=: read -r chosen dir want <<<"$c"
  choose "$chosen"; assert_eq "$(PATH=$PATH:$d/$dir editors | paste -sd'|')" "$want|$want -- f" "editor: chosen '$chosen' with $(cd "$d/$dir" && echo *) installed is $want, named and opened"
done
for p in $(jq -r '.[].packages[]' "$D/default/input-methods/presets.json"); do
  if grep -q "^$p"$'\tdnf\t' "$ROOT/distro/fedora/pkgmap.tsv"; then ok "setup-input: $p is on the name map"; else not_ok "setup-input: $p is on the name map"; fi
done

# --- what is not held is not named either
assert_eq "$(grep -rl 'browser-prewarm' "$D" "$ROOT"/{bin,provision,session,systemd} | paste -sd' ')" "" "nothing stops a hidden browser that nothing starts"
lacks "$(cat "$D/default/agents/skills/omarchy-make-theme/SKILL.md")" "keyboard" "the theme skill promises no keyboard colours"
assert_eq "$(find "$D" -name 'keyboard.rgb*')" "" "and no theme or template has any"
# what leaves the computer without being asked is said where a person reads first
assert_contains "$(cat "$D/default/agents/pi/lib/web-search.ts")" "https://mcp.exa.ai/mcp" "Pi's web search asks Exa"
assert_contains "$(tr '\n' ' ' < "$ROOT/README.md")" "Pi sends its web searches to [Exa]" "README: and it says so"

# --- names built at run time
for f in "$R"/omarchy-agent-usage-*; do [[ ${f##*/} == *-update ]] || readers+="${f##*-} "; done
assert_eq "$readers" "agy claude codex copilot cursor grok muse opencode qwen " "usage readers: those of the agents offered"
backends=$(sed -nE 's/^if \[\[ \$backend != "([a-z]+)" \]\].*/\1/p' "$R/omarchy-default-dictation")
assert_eq "$backends" "voxtype" "dictation: voxtype is the only backend"
assert_file "$R/omarchy-dictation-voxtype" "dictation: and it has its command"
assert_eq "$(cat "$D/config/omarchy/defaults/dictation")" "$backends" "dictation: and it is the one a new home starts with"
# cancel: what the lock calls. A daemon that does not answer is ended, with what it is typing with
newhome; mkdir -p "$HOME/.config/omarchy/defaults" "$d/run/voxtype"; echo voxtype > "$HOME/.config/omarchy/defaults/dictation"
took() { local from=${EPOCHREALTIME/./}; "$@" >"$d/said" 2>&1; rc=$?; ms=$(((${EPOCHREALTIME/./} - from) / 1000)); }
within() { if ((ms < $1)); then ok "$2"; else not_ok "$2" "$ms ms"; fi; }
took omarchy-dictation cancel; assert_eq "$rc:$(cat "$d/said")" "0:" "dictation cancel: without voxtype there is nothing to do"
stub voxtype; took omarchy-dictation cancel
assert_eq "$rc:$(grep voxtype "$LOG" | paste -sd,)" "0:voxtype record cancel" "dictation cancel: voxtype drops the recording, which 'stop' would type out"
stub voxtype 'exit 1'; took omarchy-dictation cancel; assert_eq "$rc" 1 "dictation cancel: a failure is told"
# nobody chose a backend, and a key of the user's own starts voxtype: the lock cancels that too
mv "$HOME/.config/omarchy/defaults/dictation" "$d/chosen"
stub voxtype; : > "$LOG"; took omarchy-dictation cancel
assert_eq "$rc:$(cat "$d/said"):$(grep voxtype "$LOG" | paste -sd,)" "0::voxtype record cancel" "dictation cancel: voxtype is told although no backend was chosen"
: > "$LOG"; took omarchy-dictation start; assert_eq "$rc:$(grep -c voxtype "$LOG")" "1:0" "dictation cancel: the other commands still want one"
rm "$d/bin/voxtype"; took omarchy-dictation cancel; assert_eq "$rc:$(cat "$d/said")" "0:" "dictation cancel: without a choice and without voxtype it is silent"
mv "$d/chosen" "$HOME/.config/omarchy/defaults/dictation"
# a daemon in the middle of typing: the CLI waits for an answer that does not come
cat > "$d/bin/voxtype-daemon" <<'S'
#!/bin/bash
typist & echo $$ > "$XDG_RUNTIME_DIR/voxtype/voxtype.lock"; wait; echo "voxtype fell back to another way to type" >> "$LOG"
S
printf '#!/bin/bash\nwhile :; do echo x >> "$XDG_RUNTIME_DIR/typed"; sleep 0.05; done\n' > "$d/bin/typist"; chmod +x "$d/bin/voxtype-daemon" "$d/bin/typist"
daemon() { rm -f "$d/run/voxtype/voxtype.lock" "$d/run/typed"; setsid voxtype-daemon & while [[ ! -s $d/run/voxtype/voxtype.lock || ! -s $d/run/typed ]]; do sleep 0.02; done; }
stub voxtype 'sleep 2'; daemon; took omarchy-dictation cancel
typed=$(wc -l < "$d/run/typed"); sleep 0.3
assert_eq "$(wc -l < "$d/run/typed")" "$typed" "dictation cancel: the typing stops at once when voxtype does not answer"
kill -KILL "$(<"$d/run/voxtype/voxtype.lock")" 2>/dev/null; command -p pkill -KILL -f "$d/bin/typist" 2>/dev/null
lacks "$(cat "$LOG")" "fell back" "dictation cancel: and voxtype does not go on another way"
within 1000 "dictation cancel: which takes less than half a second, and the lock takes that to show; some slack for a busy machine"
# the number in the lock file may belong to another program by now
sleep 30 & other=$!; echo "$other" > "$d/run/voxtype/voxtype.lock"; took omarchy-dictation cancel
if kill "$other" 2>/dev/null; then ok "dictation cancel: no other program is ended"; else not_ok "dictation cancel: no other program is ended"; fi
stub voxtype 'trap "" TERM; sleep 60'; took omarchy-dictation cancel; within 1500 "dictation cancel: a command that hangs is not waited for"
# a start or stop that hangs holds the lock of the commands
stub voxtype; ( exec 9> "$HOME/.config/omarchy/defaults/dictation.lock"; flock 9; sleep 3 ) & : > "$LOG"; sleep 0.1; took omarchy-dictation cancel
assert_contains "$(cat "$LOG")" "voxtype record cancel" "dictation cancel: is not held up by another dictation command"; within 1500 "dictation cancel: nor for long"
rm "$d/bin"/{voxtype,voxtype-daemon,typist}
verbs=$(sed -nE 's/^# omarchy:args=<([a-z|]+)>.*/\1/p' "$R/omarchy-menu-plugin")
assert_contains "$verbs" "enable" "plugins: the menu's verbs are read"
for v in ${verbs//|/ }; do assert_file "$R/omarchy-plugin-$v" "plugins: $v has its command"; done
for k in touchpad touchscreen; do assert_file "$R/omarchy-hw-$k" "input devices: $k has its command"; done
newhome; out=$(omarchy-bar defaults 2>&1); lacks "$out" "not found" "bar defaults: calls nothing that is missing"
lacks "$(code "$R/omarchy-bar")" "omarchy-runs-" "bar: no service's command is built from its name"

# --- root and the host
writers=$(cd "$R" && grep -lE '^[^#]*(\b(tee|install|cp|mv|rm|ln|mkdir|sed -i)\b[^#]*/etc/|>[[:space:]]*"?/etc/|\b(elevate|sudo|pkexec|as_root) (authselect|systemctl))' -- * | sort | paste -sd' ')
assert_eq "$writers" "omarchy-apply-lock omarchy-remove-security-fingerprint omarchy-setup-security-fingerprint" "only the lock and the fingerprint pair change /etc"
assert_eq "$(code "$R/omarchy-apply-lock" | grep -oE '/(etc|usr/lib)/[A-Za-z0-9_./-]+' | sort -u | paste -sd' ')" \
  "/etc/pam.d/omarchy-lock-fingerprint /etc/pam.d/system-auth" "apply-lock: names the fingerprint file it writes and the host's login it reads"
assert_eq "$(grep -rhoE '/usr/lib/omarchy-[a-z-]+' "$D/bin" "$D/default" "$D/install" | sort -u)" "/usr/lib/omarchy-screensaver" "the screensaver is the only program under /usr/lib/omarchy-*"
# --- the screensaver: a package of its own, started and stopped from here
spec=$ROOT/distro/fedora/specs/omarchy-screensaver.spec
prog=$(sed -nE 's/^exec (\S+) "\$@"$/\1/p' "$R/omarchy-launch-screensaver")
assert_eq "$prog" "/usr/lib/omarchy-screensaver/omarchy-screensaver" "screensaver: the launcher hands its arguments to the program"
held=$(sed '1,/^%files/d; /^%changelog/,$d; s#%{_prefix}#/usr#' "$spec" | grep -xF "$prog")
assert_eq "$held" "$prog" "screensaver: the package holds it at that path"
flag=.local/state/omarchy/toggles/screensaver-off; newhome; stub omarchy-notification-send
omarchy-toggle-screensaver; assert_file "$HOME/$flag" "screensaver: its toggle turns it off in the file the program reads"
assert_contains "$(cat "$LOG")" "Screensaver disabled" "screensaver: and says so"
omarchy-toggle-screensaver; assert_no_path "$HOME/$flag" "screensaver: and turns it on again"
rm "$d/bin/omarchy-notification-send"
# a screensaver that ignores SIGTERM: the lock is asked for first, then the program is killed
newhome; stub omarchy-shell; stub pkill; stub pidwait 'exec sleep 30'
start=$SECONDS; omarchy-system-lock; took=$((SECONDS - start))
assert_eq "$(grep -E '^(omarchy-shell|pkill|pidwait)' "$LOG" | head -4)" "omarchy-shell lock lock
pkill -f [/]usr/lib/omarchy-screensaver/omarchy-screensaver
pidwait -f [/]usr/lib/omarchy-screensaver/omarchy-screensaver
pkill -KILL -f [/]usr/lib/omarchy-screensaver/omarchy-screensaver" "lock: the session locks before anything waits for the screensaver"
if ((took < 10)); then ok "lock: a screensaver that does not end is killed"; else not_ok "lock: a screensaver that does not end is killed" "took ${took}s"; fi
assert_contains "$(cat "$LOG")" "invisible = false" "lock: and the pointer it hid is shown again"
rm "$d/bin/"{omarchy-shell,pidwait}; stub pkill 'exit 1'
newhome; omarchy-system-wake >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "invisible = false" "wake: a pointer that a crashed screensaver hid is shown again"
newhome; stub pgrep; omarchy-system-wake >/dev/null 2>&1; stub pgrep 'exit 1'
lacks "$(cat "$LOG")" "invisible" "wake: and left alone while the screensaver runs, which shows it when it ends"
platform=$(cd "$R" && grep -l '/usr/share/omarchy-platform' -- * | paste -sd' ')
assert_eq "$platform" "omarchy-brightness-display omarchy-hw-display omarchy-hw-fingerprint omarchy-menu-keybindings" "the commands that read /usr/share/omarchy-platform"
if [[ -e /usr/share/omarchy-platform ]]; then ok "platform: skipped, the folder is on this host"; else
  newhome; mkdir -p "$d/light/acpi_video0" "$d/light/intel_backlight" "$d/usb/1-1" "$d/usb-none"; echo "Goodix Fingerprint USB Device" > "$d/usb/1-1/product"
  out=$(OMARCHY_BACKLIGHT_PATH=$d/light omarchy-hw-display 2>&1); assert_eq "$?:$out" "0:intel_backlight" "hw-display, no platform folder: the panel's backlight"
  out=$(OMARCHY_USB_DEVICES_PATH=$d/usb omarchy-hw-fingerprint 2>&1); assert_eq "$?:$out" "0:" "hw-fingerprint, no platform folder: finds a reader"
  out=$(OMARCHY_USB_DEVICES_PATH=$d/usb-none omarchy-hw-fingerprint 2>&1); assert_eq "$?:$out" "1:" "hw-fingerprint, no platform folder: and none"
  stub omarchy-brightness-display-ddc 'echo 42'
  out=$(omarchy-brightness-display --monitor DP-1 2>&1); assert_eq "$?:$out" "0:42" "brightness-display, no platform folder: an external monitor answers over DDC"
  rm "$d/bin/omarchy-brightness-display-ddc"
  out=$(BINDS=$'bindd\n\tmodmask: 64\n\tsubmap: \n\tkey: T\n\tkeycode: 0\n\tcatchall: false\n\tdescription: Terminal here\n\tdispatcher: exec\n\targ: foot\n' omarchy-menu-keybindings --print 2>&1); rc=$?
  assert_eq "$rc" 0 "menu-keybindings, no platform folder: succeeds"; assert_contains "$out" "Terminal here" "menu-keybindings, no platform folder: lists a binding"
fi
# an external monitor without ddcutil, which is only recommended: the change says so, once a session, and reading does not
stub omarchy-notification-send; newhome; rm -rf "$d/run"; mkdir "$d/run"
omarchy-brightness-display --monitor DP-1 >/dev/null 2>&1; rc=$?; assert_eq "$rc:$(cat "$LOG")" "1:" "brightness, no ddcutil: reading fails and says nothing"
omarchy-brightness-display --monitor DP-1 +5% >/dev/null 2>&1; rc=$?; assert_eq "$rc" 1 "brightness, no ddcutil: the key changes nothing"
assert_contains "$(cat "$LOG")" "ddcutil is not installed" "brightness, no ddcutil: and says what is missing"
omarchy-brightness-display --monitor DP-1 +5% >/dev/null 2>&1; omarchy-brightness-display --no-osd --monitor DP-2 40% >/dev/null 2>&1
assert_eq "$(grep -c omarchy-notification-send "$LOG")" 1 "brightness, no ddcutil: once"
stub ddcutil 'exit 1'; newhome; rm -rf "$d/run"; mkdir "$d/run"; omarchy-brightness-display --monitor DP-1 +5% >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "ddcutil" "brightness, a monitor that does not answer: it was asked"
lacks "$(cat "$LOG")" "omarchy-notification-send" "brightness, a monitor that does not answer: ddcutil is not missing"
rm "$d/bin/"{ddcutil,omarchy-notification-send}
if (($(find "$R" -type f | wc -l) <= 292)); then ok "desktop/bin holds at most 292 commands"; else not_ok "desktop/bin holds at most 292 commands"; fi

# --- the lock screen's fingerprint file (patch 0011)
lock=$(code "$R/omarchy-apply-lock")
lacks "$lock" "omarchy-lock-password" "apply-lock: the password file is tinkero-pam-sync's"
lacks "$lock" "fprintd-resume" "apply-lock: no resume hook"
lacks "$lock" "system-local-login" "apply-lock: names no Arch PAM stack"
cp "$R/omarchy-apply-lock" "$d/apply-lock"; mkdir -p "$d/etc/pam.d"
sed -i "s#/etc/pam.d#$d/etc/pam.d#g; s#/usr/bin/fprintd-list#$d/bin/fprintd-list#g" "$d/apply-lock"
stub sudo 'exec "$@"'
pam=$d/etc/pam.d/omarchy-lock-fingerprint
finger() { printf '#!/bin/bash\necho "%s"\n' "$1" > "$d/bin/fprintd-list"; chmod +x "$d/bin/fprintd-list"; }
enrolled=" - #0: right-index-finger"
finger "$enrolled"; printf 'auth  sufficient  pam_fprintd.so\n' > "$d/etc/pam.d/system-auth"; USER=u bash "$d/apply-lock" >/dev/null 2>&1; rc=$?
assert_eq "$rc" 0 "apply-lock: succeeds"
assert_eq "$(sed 's/  */ /g' "$pam")" $'#%PAM-1.0\nauth required pam_fprintd.so\naccount include password-auth' "apply-lock: an enrolled finger and the host's own finger login give the file"
printf '#auth  sufficient  pam_fprintd.so\nauth sufficient pam_unix.so\n' > "$d/etc/pam.d/system-auth"; USER=u bash "$d/apply-lock" >/dev/null 2>&1
assert_no_path "$pam" "apply-lock: the host's finger login turned off removes it"
printf -- '-auth  sufficient  pam_fprintd.so\n' > "$d/etc/pam.d/system-auth"; USER=u bash "$d/apply-lock" >/dev/null 2>&1; assert_file "$pam" "apply-lock: an optional line counts"
finger "failed to claim device"; USER=u bash "$d/apply-lock" >/dev/null 2>&1; assert_file "$pam" "apply-lock: an unreadable reader keeps the file"
finger "User u has no fingers enrolled for x."; USER=u bash "$d/apply-lock" >/dev/null 2>&1; assert_no_path "$pam" "apply-lock: no enrolled finger removes it"
stub sudo

# --- removing a launcher entry (patch 0004)
newhome; share=$d/share; mkdir -p "$share/applications"; export XDG_DATA_DIRS=$share
printf '[Desktop Entry]\nExec=owned\n' | tee "$share/applications/owned.desktop" > "$share/applications/stray.desktop"
printf '[Desktop Entry]\nExec=mine\n' > "$HOME/.local/share/applications/mine.desktop"
printf '#!/bin/bash\necho "terminal $*" >> "$LOG"\n' > "$d/bin/omarchy-launch-floating-terminal-with-presentation"; chmod +x "$d/bin/omarchy-launch-floating-terminal-with-presentation"
assert_eq "$(omarchy-remove-launcher-entry owned "An App" 2>&1)" terminal "remove entry: a package's entry goes to a terminal"
for _ in {1..40}; do grep -q '^terminal' "$LOG" && break; sleep 0.05; done
assert_contains "$(cat "$LOG")" "terminal omarchy-remove-launcher-entry --package owned-package An\\ App" "remove entry: where the package that owns it is looked at first"
lacks "$(cat "$LOG")" "dnf remove" "remove entry: and nothing is removed before that"
assert_contains "$(cat "$LOG")" "rpm -qf --qf %{NAME}" "remove entry: asks rpm who owns it"
out=$(omarchy-remove-launcher-entry stray 2>&1); rc=$?; assert_eq "$rc:$out" "1:Don't know how to uninstall stray.desktop" "remove entry: an entry nobody owns is an error"
: > "$LOG"; assert_eq "$(FLATPAKS=stray omarchy-remove-launcher-entry stray 2>&1)" terminal "remove entry: a Flatpak's entry goes to a terminal"
for _ in {1..40}; do grep -q '^terminal' "$LOG" && break; sleep 0.05; done
assert_eq "$(grep '^terminal' "$LOG")" "terminal flatpak uninstall stray" "remove entry: and flatpak removes it, not dnf"
omarchy-remove-launcher-entry mine >/dev/null 2>&1; assert_no_path "$HOME/.local/share/applications/mine.desktop" "remove entry: a user's own entry is deleted"
if [[ -e $HOME/.local/share/applications/mimeinfo.cache ]] || grep -q '^update-desktop-database' "$LOG"; then not_ok "remove entry: and no cache is made where there was none"; else ok "remove entry: and no cache is made where there was none"; fi
# Tinkero's own launchers are part of the desktop
export TINKERO_SHARE=$d/tinkero; mkdir -p "$TINKERO_SHARE/session/applications"; XDG_DATA_DIRS=$TINKERO_SHARE/session:$share
for id in omarchy-terminal mine-tui; do printf '[Desktop Entry]\nExec=xdg-terminal-exec --app-id=x -e y\n' > "$TINKERO_SHARE/session/applications/$id.desktop"; done
find "$HOME" "$TINKERO_SHARE" | sort > "$d/before"
for id in omarchy-terminal mine-tui.desktop; do
  : > "$LOG"; out=$(omarchy-remove-launcher-entry "$id" "Terminal" 2>&1); rc=$?
  assert_eq "$rc" 1 "remove entry: $id, Tinkero's own, is refused"
  assert_contains "$out" "Terminal belongs to the desktop" "remove entry: $id: and says why"
  assert_contains "$(cat "$LOG")" "belongs to the desktop" "remove entry: $id: also on screen, where the launcher's output is not seen"
  assert_eq "$(grep -cE '^(dnf|pkexec|rpm|terminal)' "$LOG")" 0 "remove entry: $id: dnf is never called"
done
assert_eq "$(find "$HOME" "$TINKERO_SHARE" | sort)" "$(cat "$d/before")" "remove entry: and nothing is written or deleted"
unset TINKERO_SHARE
rm "$d/bin/omarchy-launch-floating-terminal-with-presentation"; unset XDG_DATA_DIRS
# the terminal's part: dnf says what it would remove (as dnf 5 of Fedora 45 prints it), and only then is it run
plan() {
  printf 'Package              Arch   Version         Repository      Size\nRemoving:\n %-19s x86_64 0:51.2-3.fc45   updates     14.1 MiB\n' "$1"; shift
  [[ $# == 0 ]] || { echo "Removing unused dependencies:"; printf ' %-19s noarch 1:2.2.6-1.fc45  fedora     282.6 KiB\n' "$@"; }
}
total() { printf '\nTransaction Summary:\n Removing:           %s package%s\n\nAfter this operation, 17 MiB will be freed (install 0 B, remove 17 MiB).\nOperation aborted by the user.\n' "$1" "$2"; }
stub dnf '[[ $* != *--assumeno* ]] || { cat "$HOME/plan"; exit "${PLAN_RC:-1}"; }'; stub pkexec
uninstall() { : > "$LOG"; cat > "$HOME/plan"; out=$(omarchy-remove-launcher-entry --package an-app "An App" 2>&1 </dev/null); rc=$?; }
ran="dnf remove --assumeno an-app|pkexec dnf remove an-app"
uninstall < <(plan an-app libportal gdm-themes; total 3 s)
assert_eq "$rc:$(paste -sd'|' "$LOG")" "0:$ran" "uninstall: the plan is read without root, then dnf shows its list and asks"
uninstall < <(plan an-app; total 1 ""); assert_eq "$rc:$(paste -sd'|' "$LOG")" "0:$ran" "uninstall: so for a program that takes nothing with it"
for p in tinkero hyprland-no-session quickshell gdm gnome-shell gnome-session; do
  uninstall < <(plan an-app libportal "$p"; total 3 s)
  assert_eq "$rc:$(cat "$LOG")" "1:dnf remove --assumeno an-app" "uninstall: nothing is removed when $p would go too"
  assert_contains "$out" "  $p" "uninstall: and the terminal names $p"
  assert_contains "$out" "Nothing was removed" "uninstall: and says that nothing was removed"
done
uninstall < <(plan an-app gdm gnome-shell; total 3 s); assert_contains "$out" $'  gdm\n  gnome-shell' "uninstall: all of them are named"
uninstall < <(plan gnome-shell; total 1 ""); assert_eq "$rc:$(grep -c pkexec "$LOG")" "1:0" "uninstall: nor is one of them removed by itself"
# no plan to read: dnf refuses, says nothing, finds nothing, or prints something else
uninstall < <(printf 'Failed to resolve the transaction:\nProblem: The operation would result in removing the following protected packages: systemd\n')
assert_eq "$rc:$(cat "$LOG")" "1:dnf remove --assumeno an-app" "uninstall: nothing is removed when dnf protects a package"
assert_contains "$out" "protected packages: systemd" "uninstall: and dnf's reason is shown"; assert_contains "$out" "Nothing was removed" "uninstall: with what came of it"
for c in "nothing" "only the rows" "only the total" "fewer rows than the total" "another program's rows"; do
  case $c in
    nothing) uninstall </dev/null ;;
    "only the rows") uninstall < <(plan an-app) ;;
    "only the total") uninstall < <(total 1 "") ;;
    fewer*) uninstall < <(plan an-app libportal; total 3 s) ;;
    another*) uninstall < <(plan other; total 1 "") ;;
  esac
  assert_eq "$rc:$(cat "$LOG")" "1:dnf remove --assumeno an-app" "uninstall: nothing is removed when the plan holds $c"
  assert_contains "$out" "Nothing was removed" "uninstall, $c: and the terminal says so"
done
lacks "$out" "does not say" "uninstall: dnf's own reason is not contradicted"
# an answer of no to dnf, or a closed password dialog, is no failure: 130 closes the terminal without "Failed!"
for c in "1|Is this ok [y/N]: Operation aborted by the user.|130" "126||130" "1|Error: the rpm database is locked|1" "0||0"; do
  IFS='|' read -r code words want <<<"$c"
  stub pkexec "echo '$words' >&2; exit $code"; uninstall < <(plan an-app; total 1 "")
  assert_eq "$rc" "$want" "uninstall: pkexec dnf ends with $code, '$words': $want"; assert_contains "$out" "$words" "uninstall: and its words are shown"; lacks "$out" "line " "uninstall: and no error of the shell's"
done
# nothing is left behind, also on Ctrl-C, which the whole group gets
mkdir "$d/tmp"; plan an-app > "$HOME/plan"; total 1 "" >> "$HOME/plan"; : > "$LOG"
for c in "exit 1" "exec sleep 5"; do
  stub pkexec "$c"; TMPDIR=$d/tmp timeout -s INT 1 omarchy-remove-launcher-entry --package an-app "An App" >/dev/null 2>&1 </dev/null
  assert_eq "$(grep -c '^pkexec' "$LOG"):$(ls -A "$d/tmp")" "1:" "uninstall: no file is left when dnf does '$c'"; : > "$LOG"
done
stub pkexec
PLAN_RC=0 uninstall < <(echo "Nothing to do."); assert_eq "$rc:$(grep -c pkexec "$LOG")" "1:0" "uninstall: nor when dnf has nothing to do"
for a in "" "-y"; do : > "$LOG"; omarchy-remove-launcher-entry --package "$a" "An App" >/dev/null 2>&1; rc=$?; assert_eq "$rc:$(cat "$LOG")" "1:" "uninstall: '$a' is no package"; done
assert_eq "$(code "$R/omarchy-remove-launcher-entry" | grep -cE 'dnf .*(-y|--assumeyes)\b')" 0 "uninstall: dnf is never told yes"
stub dnf

# --- About
printf 'version=45.0\nrelease=2\n' > "$d/lock"
assert_eq "$(TINKERO_LOCK=$d/lock omarchy-version)" 45.0-2 "omarchy-version: the installed lock's version and release"
assert_fails "omarchy-version: fails without a lock" env TINKERO_LOCK="$d/none" omarchy-version
ff=$D/etc/fastfetch/config.jsonc
if jq -e . "$ff" >/dev/null 2>&1; then ok "fastfetch: the config is JSON"; else not_ok "fastfetch: the config is JSON"; fi
assert_contains "$(cat "$ff")" 'echo \"Tinkero $version, built on Omarchy\"' "fastfetch: names Tinkero and what it is built on"
assert_contains "$(cat "$ff")" '"type": "os"' "fastfetch: names the Fedora underneath"
assert_eq "$(grep -oE 'omarchy-[a-z0-9-]+' "$ff" | grep -vx 'omarchy-i18n' | sort -u | paste -sd' ')" "omarchy-theme-current omarchy-version" "fastfetch: no branch, channel or package count"
for c in theme-current version i18n; do assert_file "$R/omarchy-$c" "fastfetch: omarchy-$c is held"; done
about=$(code "$R/omarchy-launch-about")
assert_contains "$about" "/usr/share/tinkero/fastfetch/config.jsonc" "about: runs Tinkero's config"
lacks "$about" "/etc/fastfetch" "about: leaves the host's alone"
newhome; sed -n '/^custom_fastfetch_config() {/,/^}/p; /^about_fastfetch() {/,/^}/p; /^ABOUT_CONFIG=/p' "$R/omarchy-launch-about" > "$d/about"
stub fastfetch '[[ $1 == --list-config-paths ]] && printf "%s\n" "$HOME/.config/fastfetch/" "/etc/fastfetch/ (*)"; true'
about() { : > "$LOG"; bash -c 'source "$1"; about_fastfetch --logo none' _ "$d/about"; tail -1 "$LOG"; }
assert_eq "$(about)" "fastfetch -c /usr/share/tinkero/fastfetch/config.jsonc --logo none" "about: without a config of the user's"
mkdir -p "$HOME/.config/fastfetch"; echo '{}' > "$HOME/.config/fastfetch/config.jsonc"
assert_eq "$(about)" "fastfetch --logo none" "about: the user's own config wins"

# --- what GNOME would see too
css=$d/home/.config/gtk-4.0/gtk.css
glassy() { mkdir -p "$HOME/.local/state/omarchy/toggles/hypr" "${css%/*}"; : > "$HOME/.local/state/omarchy/toggles/hypr/window-glassy.lua"; }
for mine in 'window { margin: 0 }\n' '@import "a.css";\nlabel { color: red }'; do
  newhome; glassy; printf '%b' "$mine" > "$css"; cp "$css" "$d/mine.css"; omarchy-theme-set-glass; omarchy-theme-set-glass
  assert_eq "$(grep -c 'omarchy-glass begin' "$css")" 1 "glassy: one block"
  assert_contains "$(cat "$css")" "@import url(\"file://$d/run/tinkero/glass.css\");" "glassy: it imports a file that only a session has"
  omarchy-theme-set-glass --clear-gtk; if cmp -s "$css" "$d/mine.css"; then ok "clear-gtk: the user's lines stay, byte for byte"; else not_ok "clear-gtk: the user's lines stay, byte for byte" "$(cat "$css")"; fi
  omarchy-theme-set-glass --clear-gtk; assert_eq "$(cmp "$css" "$d/mine.css" 2>&1)" "" "clear-gtk: nothing to take out, nothing changed"
done
newhome; glassy; printf 'a { }' > "$css"; omarchy-theme-set-glass; cp "$css" "$d/whole.css"; mv "$d/bin/truncate" "$d/truncate.real"; stub truncate 'kill -9 $PPID'
omarchy-theme-set-glass --clear-gtk 2>/dev/null; rm "$d/bin/truncate"; mv "$d/truncate.real" "$d/bin/truncate"; assert_eq "$(cmp "$css" "$d/whole.css" 2>&1)" "" "clear-gtk: stopped halfway, as by a shutdown, it has changed nothing"
omarchy-theme-set-glass --clear-gtk; assert_eq "$(printf 'a { }' | cmp - "$css" 2>&1)" "" "clear-gtk: and the next time it finishes"
newhome; glassy; omarchy-theme-set-glass; omarchy-theme-set-glass --clear-gtk; assert_no_path "$css" "clear-gtk: a file that held only the block is gone"
assert_file "$HOME/.local/state/omarchy/toggles/hypr/window-glassy.lua" "clear-gtk: glassy stays chosen"
omarchy-theme-set-glass --set-gtk; assert_contains "$(cat "$css")" "omarchy-glass begin" "set-gtk: the block is back"
newhome; omarchy-theme-set-glass --set-gtk; assert_no_path "$css" "set-gtk: not without the glassy look"
newhome; glassy; : > "$css"; omarchy-theme-set-glass --clear-gtk; assert_file "$css" "clear-gtk: an empty file of the user's stays"
omarchy-theme-set-glass; omarchy-theme-set-glass --clear-gtk; assert_file "$css" "clear-gtk: also after it held the block"; assert_eq "$(cat "$css")" "" "clear-gtk: and it is empty again"
for form in "$d/run/tinkero/glass.css" /usr/share/omarchy/default/gtk/glass.css; do
  printf 'a { }\n/* omarchy-glass begin */\n@import url("file://%s");\nmine { }\n/* omarchy-glass end */\nb { }\n' "$form" > "$css"; omarchy-theme-set-glass --clear-gtk
  assert_eq "$(paste -sd'|' "$css")" "a { }|mine { }|b { }" "clear-gtk: a line of the user's inside the block stays (${form##*/usr})"
done
for end in '/* omarchy-glass en */' '/* omarchy-glass end */ ' ''; do
  printf 'a { }\n/* omarchy-glass begin */\n@import url("file:///run/user/1/tinkero/glass.css");\n%s\nb { }\n@import url("file:///x/glass.css");\n' "$end" > "$css"; omarchy-theme-set-glass --clear-gtk
  assert_eq "$(grep -v '^$' "$css" | paste -sd'|')" 'a { }|b { }|@import url("file:///x/glass.css");' "clear-gtk: an end marker like '$end' takes nothing of the user's with it"
done
printf 'a { }' > "$css"; omarchy-theme-set-glass; echo 'b { }' >> "$css"; omarchy-theme-set-glass --clear-gtk; assert_eq "$(printf 'a { }\nb { }\n' | cmp - "$css" 2>&1)" "" "clear-gtk: a line added below keeps its line end"
newhome; glassy; mkdir "$HOME/dots"; echo 'a { }' > "$HOME/dots/gtk.css"; ln -s ../../dots/gtk.css "$css"; omarchy-theme-set-glass; omarchy-theme-set-glass --clear-gtk
assert_symlink "$css" ../../dots/gtk.css "clear-gtk: a link stays a link"; assert_eq "$(cat "$HOME/dots/gtk.css")" 'a { }' "clear-gtk: to the user's file"
: > "$HOME/dots/gtk.css"; omarchy-theme-set-glass; omarchy-theme-set-glass --clear-gtk; assert_symlink "$css" ../../dots/gtk.css "clear-gtk: even when that held nothing else"

stub fc-list 'echo "Some Mono"'
newhome; mkdir -p "$HOME/.config/fontconfig"; echo '<mine/>' > "$HOME/.config/fontconfig/fonts.conf"; OMARCHY_FONT_HEADLESS=1 omarchy-font-set "Some Mono" >/dev/null 2>&1
assert_eq "$(cat "$HOME/.config/fontconfig/fonts.conf")" '<mine/>' "font: the user's fonts.conf, which GNOME reads, is not touched"
assert_contains "$(cat "$HOME/.config/omarchy/fontconfig/60-font.conf")" "<string>Some Mono</string>" "font: the choice is in a file of the session's"
assert_contains "$(cat "$D/shell/Commons/Style.qml")" "/.config/omarchy/fontconfig/60-font.conf" "font: which the shell watches"
newhome; omarchy-input-method font jp; assert_file "$HOME/.config/omarchy/fontconfig/50-input-method.conf" "font: the forms of an input method too"; assert_no_path "$HOME/.config/fontconfig" "font: and not where GNOME looks"

export POWER=$d/power; cp "$d/bin/busctl" "$d/busctl.plain"; install -m 755 "$ROOT/tests/fixtures/stub-power-bus.sh" "$d/bin/busctl"
power() { "omarchy-powerprofiles-$1" "${@:2}" >/dev/null 2>&1; cat "$POWER"; }
newhome; echo power-saver > "$POWER"; assert_eq "$(power init)" power-saver "power: a login without a choice made in Tinkero changes nothing"
assert_eq "$(power set restore)" power-saver "power: and neither does its end"
assert_eq "$(power set ac performance)" performance "power: a choice is applied"; assert_eq "$(power set ac balanced)" balanced "power: and another"
assert_eq "$(power set restore)" power-saver "power: the end of the session brings back the profile from before"
assert_eq "$(power init)" balanced "power: the next login applies the choice"
assert_eq "$(power init)" balanced "power: so does one after a power cut"; assert_eq "$(power set restore)" power-saver "power: which did not forget the profile from before"
rm -f "$HOME/.local/state/omarchy/powerprofiles/before"; echo power-saver > "$POWER"; power set ac balanced >/dev/null; mv "$POWER" "$POWER.away"; omarchy-powerprofiles-set restore >/dev/null 2>&1; mv "$POWER.away" "$POWER"
assert_eq "$(power set restore)" power-saver "power: when the service could not be asked, as while the computer goes down, the next try does it"
stub systemd-inhibit 'while [[ $1 == --* ]]; do shift; done; exec "$@"'; stub dbus-monitor 'printf "signal\n   boolean false\nsignal\n   boolean true\n"; exec tail -f /dev/null'
glassy; echo 'a { }' > "$css"; omarchy-theme-set-glass
power set ac balanced >/dev/null; : > "$LOG"; timeout 20 omarchy-powerprofiles-init >/dev/null 2>&1; assert_eq "$?:$(cat "$POWER")" 0:power-saver "power: a restart from within the session waits until the profile is back"
assert_eq "$(cat "$css")" 'a { }' "power: and until the glassy look is out of the gtk.css that GNOME reads"
assert_contains "$(cat "$LOG")" "--what=shutdown --mode=delay" "power: with a delay, which is no veto"
# logind waits five seconds at most, and the service may be going down itself: what is ours alone comes first.
mv "$d/bin/busctl" "$d/busctl.power"; printf '#!/bin/bash\n[[ ! -e %q ]] || exec sleep 8\nexec %q "$@"\n' "$d/going" "$d/busctl.power" > "$d/bin/busctl"; chmod +x "$d/bin/busctl"
stub dbus-monitor ": > '$d/going'; printf '   boolean true\\n'; exec tail -f /dev/null"; echo 'a { }' > "$css"; omarchy-theme-set-glass
timeout 4 omarchy-powerprofiles-init >/dev/null 2>&1; assert_eq "$(cat "$css")" 'a { }' "power: a service that hangs does not keep the glassy look in gtk.css"
mv "$d/busctl.power" "$d/bin/busctl"; rm "$d/going"
stub dbus-monitor ''
assert_eq "$(cat "$d/power-real" 2>/dev/null; echo balanced > "$POWER"; omarchy-powerprofiles-list --active-state | paste -sd,)" $'power-saver\t0,balanced\t1,performance\t0' "power: the list comes from the service, whichever package offers it"
assert_eq "$(cd "$D" && grep -rl powerprofilesctl bin shell default | paste -sd' ')" "" "power: nothing needs powerprofilesctl, which stock Fedora does not have"
newhome; rm "$POWER"; for c in "list" "set ac balanced" "set autodetect unavailable"; do read -ra a <<<"$c"; out=$("omarchy-powerprofiles-${a[0]}" "${a[@]:1}" 2>&1); rc=$?; assert_eq "$rc" 1 "power: no service, '$c' fails"; assert_contains "$out" "No power profile service answers" "power: and says why"; done
assert_contains "$(cat "$LOG")" "Notify" "power: to who chose in the menu too, with a notification"
stub dbus-monitor 'printf "   boolean true\n"; exec tail -f /dev/null'; glassy; omarchy-theme-set-glass
timeout 20 omarchy-powerprofiles-init >/dev/null 2>&1; assert_eq "$?" 0 "power: no service is no failed unit"; assert_no_path "$css" "power: and a restart takes the glassy look out all the same"
assert_contains "$(cat "$D/shell/plugins/menu/Menu.qml")" 'I18n.t("menu.powerProfilesUnavailable")' "power: the menu says it as well"
assert_contains "$(cat "$D/shell/plugins/panels/power/Panel.qml")" 'I18n.t("power.noProfileService")' "power: and the panel"
echo power-saver > "$POWER"; newhome; power set ac balanced >/dev/null
power init >/dev/null; echo performance > "$POWER"; assert_eq "$(power set restore)" performance "power: a profile set since then, in GNOME after a power cut, stays"

mv "$d/busctl.plain" "$d/bin/busctl"
newhome; printf '[Desktop Entry]\nName=T\nExec=omarchy-launch-tui x\n' > "$HOME/.local/share/applications/T.desktop"; OMARCHY_REMOVE_NOTIFY=false omarchy-tui-remove T >/dev/null 2>&1
assert_no_path "$HOME/.local/share/applications/T.desktop" "tui-remove: the launcher goes"; lacks "$(cat "$LOG")" "update-desktop-database" "tui-remove: makes no cache where there was none"

newhome; mkdir -p "$HOME/.config/fcitx5/conf" "$HOME/.pi/agent" "$HOME/.config/btop/themes"; echo Theme=default > "$HOME/.config/fcitx5/conf/classicui.conf"; echo '{"theme":"own"}' > "$HOME/.pi/agent/settings.json"; echo own > "$HOME/.config/btop/themes/current.theme"
OMARCHY_THEME_HEADLESS=1 bash -eE "$D/install/user/theme.sh" >/dev/null 2>&1
assert_eq "$(cat "$HOME/.config/fcitx5/conf/classicui.conf" "$HOME/.pi/agent/settings.json" "$HOME/.config/btop/themes/current.theme" | paste -sd'|')" 'Theme=default|{"theme":"own"}|own' "first theme: Fcitx, Pi and btop keep what the user set"
newhome; OMARCHY_THEME_HEADLESS=1 bash -eE "$D/install/user/theme.sh" >/dev/null 2>&1
assert_eq "$(jq -r .theme "$HOME/.pi/agent/settings.json")|$(paste -sd, "$HOME/.config/fcitx5/conf/classicui.conf")" "omarchy-system|Theme=omarchy,DarkTheme=omarchy" "first theme: and follow the desktop where nothing was set"

newhome; stub systemd-run; omarchy-reminder 5 "Check the oven" >/dev/null 2>&1; out=$(cat "$LOG"); t=$(grep '^systemd-run' "$LOG")
assert_contains "$t" "Reminder" "reminder: its title is in the timer, which may fire in GNOME, where nothing can look it up"; lacks "$t" "omarchy-i18n" "reminder: and is not asked for then"
assert_no_path "$D/default/input-methods/org.fcitx.Fcitx5.service" "input methods: no D-Bus file for the home folder, which GNOME would use"; lacks "$(cat "$D/default/input-methods/configure.py")" "dbus-1" "input methods: and nothing that writes one"

lst=$d/home/.config/hyprland-mimeapps.list
newhome; omarchy-cmd-set-default-app a.desktop x/y; printf 'q/r=u.desktop\n' >> "$lst"; omarchy-cmd-set-default-app b.desktop x/y; omarchy-cmd-own-list undo "$lst"
assert_eq "$(grep -v '^$' "$lst" | paste -sd'|')" '[Default Applications]|q/r=u.desktop' "own-list: a line the user added between two choices stays"
own() { printf '[Default Applications]\ntext/html=own.desktop\nx-scheme-handler/http=own.desktop\nx-scheme-handler/https=own.desktop\nimage/png=eog.desktop\n' > "$lst"; }
web=(text/html x-scheme-handler/http x-scheme-handler/https); sorted() { sort "$lst" | paste -sd'|'; }
newhome; own; omarchy-cmd-set-default-app c.desktop "${web[@]}"; sed -i 's/eog/gimp/' "$lst"; omarchy-cmd-own-list undo "$lst"
assert_eq "$(sorted)" "[Default Applications]|image/png=gimp.desktop|text/html=own.desktop|x-scheme-handler/http=own.desktop|x-scheme-handler/https=own.desktop" "own-list: an edit beside ours loses nothing"
newhome; own; omarchy-cmd-set-default-app c.desktop "${web[@]}"; sed -i 's/eog/gimp/' "$lst"; omarchy-cmd-set-default-app d.desktop text/html; omarchy-cmd-own-list undo "$lst"
assert_eq "$(sorted)" "[Default Applications]|image/png=gimp.desktop|text/html=own.desktop|x-scheme-handler/http=own.desktop|x-scheme-handler/https=own.desktop" "own-list: nor does a second choice after it"
newhome; own; omarchy-cmd-set-default-app c.desktop "${web[@]}"; sed -i '/^text.html/a video/mp4=mpv.desktop' "$lst"; sed -i 's|^x-scheme-handler/http=.*|x-scheme-handler/http=mine.desktop|' "$lst"; omarchy-cmd-own-list undo "$lst"
assert_eq "$(sorted)" "[Default Applications]|image/png=eog.desktop|text/html=own.desktop|video/mp4=mpv.desktop|x-scheme-handler/http=mine.desktop|x-scheme-handler/https=own.desktop" "own-list: a line added beside ours stays, and one of ours that the user changed"
newhome; own; cp "$lst" "$d/own"; omarchy-cmd-set-default-app c.desktop "${web[@]}"; omarchy-cmd-own-list undo "$lst"; assert_eq "$(cmp "$lst" "$d/own" 2>&1)" "" "own-list: without edits, byte for byte"
newhome; printf '[Added Associations]\na/b=c.desktop;\n' > "$lst"; omarchy-cmd-set-default-app c.desktop x/y; echo '# hi' >> "$lst"; sed -i '/hi/d; s/a.b=c/a\/b=d/' "$lst"; omarchy-cmd-own-list undo "$lst"
assert_eq "$(cat "$lst")" $'[Added Associations]\na/b=d.desktop;' "own-list: the header that came with our lines goes with them"
trm=$d/home/.config/hyprland-xdg-terminals.list; terms() { printf '# mine\nkitty.desktop\nfoot.desktop\n' > "$trm"; printf '# ours\nfoot.desktop\n# mine\nkitty.desktop\n' > "$trm.new"; omarchy-cmd-own-list put "$trm" "$trm.new"; }
newhome; terms; sed -i 's/^kitty/ghostty/' "$trm"; sed -i '/ours/a top.desktop' "$trm"; omarchy-cmd-own-list undo "$trm"; assert_eq "$(paste -sd'|' "$trm")" "top.desktop|# mine|foot.desktop|ghostty.desktop" "own-list: terminals, an entry of the user's on top and one changed"
newhome; terms; printf '# ours\n# mine\nkitty.desktop\nnew.desktop\nfoot.desktop\n' > "$trm"; omarchy-cmd-own-list undo "$trm"; assert_eq "$(paste -sd'|' "$trm")" "# mine|kitty.desktop|new.desktop|foot.desktop" "own-list: terminals, the choice moved by the user stays where it is"
newhome; own; omarchy-cmd-set-default-app c.desktop text/html; rm "$lst"; mkdir "$lst"; omarchy-cmd-own-list undo "$lst" 2>/dev/null; assert_eq "$?:$(find "$HOME/.local/state/tinkero/lists" -type f | wc -l)" 1:2 "own-list: an undo that fails keeps what it needs for the next try"
newhome; omarchy-cmd-set-default-app a.desktop x/y; omarchy-cmd-own-list undo "$lst"; assert_no_path "$lst" "own-list: a list we made is gone"
newhome; echo x > "$lst"; omarchy-cmd-own-list undo "$lst"; assert_eq "$(cat "$lst")" x "own-list: a list we never wrote is not touched"

# --- the session
# The environment file calls tinkero-provision: a stand-in, never one this computer may have.
mkdir -p "$d/prov"; printf '#!/bin/bash\n' > "$d/prov/tinkero-provision"; chmod +x "$d/prov/tinkero-provision"; path_before=$PATH; PATH=$d/prov:$PATH
for c in "MISE_UPGRADE_AUTO_PRUNE=false" "MISE_HOOK_ENV_CACHE_TTL=5s"; do assert_contains "$(bash --posix -euc '. "$1"; env' _ "$ROOT/session/uwsm-env.d/20-tinkero" 2>&1)" "$c" "uwsm: $c, for mise in this session only"; done
assert_symlink "$d/run/tinkero" /usr/share/tinkero/session "uwsm: the session's folder is in the runtime directory, for what cannot be told by a variable"; rm -f "$d/run/tinkero"
out=$(env -u XDG_RUNTIME_DIR bash --posix -euc '. "$1"; echo on' _ "$ROOT/session/uwsm-env.d/20-tinkero" 2>&1); assert_eq "$out" on "uwsm: no runtime directory is no reason to stop a login"
# Before the compositor, which else writes a stock hyprland.lua that Tinkero then takes for the user's.
uw() { "$@" bash --posix -euc 'while read -r x; do . "$1"; echo "line $x"; done <<E
1
2
E
env' _ "$ROOT/session/uwsm-env.d/20-tinkero"; }
# shellcheck disable=SC2016  # the stub reads them when it runs
printf '#!/bin/bash\necho "$* profile=${DCONF_PROFILE:-none}" >> "$PROV_LOG"; echo said; cat; exit 3\n' > "$d/prov/tinkero-provision"; chmod +x "$d/prov/tinkero-provision"; export PROV_LOG=$d/prov.log
out=$(uw env 2>"$d/prov.err"); assert_eq "$?:$(grep -c ^line <<<"$out")" "0:2" "uwsm: provisioning that fails stops no login, and does not eat what uwsm reads"
assert_eq "$(head -1 "$PROV_LOG")" "--login profile=none" "uwsm: provisioning runs first, with GNOME's settings still in view"
assert_eq "$(grep -c said <<<"$out"):$(grep -c said "$d/prov.err")" "0:2" "uwsm: what it says goes to the journal, not into the environment"
lacks "$out" "PROV_WAIT" "uwsm: and it leaves no variable"
assert_contains "$(grep -v '^ *#' "$ROOT/session/uwsm-env.d/20-tinkero")" "timeout " "uwsm: a provisioning that hangs ends"
printf '#!/bin/bash\n' > "$d/prov/tinkero-provision"
sdir=/usr/share/tinkero/session
for c in ":$sdir:/usr/local/share:/usr/share" "/a:/b:$sdir:/a:/b" "$HOME/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share/:/usr/share/:$sdir:$HOME/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share/:/usr/share/"; do
  want=$sdir:${c##*"$sdir":}; dirs=${c%%":$sdir:"*}
  got=$(XDG_DATA_DIRS=$dirs bash --posix -euc '[ -n "$XDG_DATA_DIRS" ] || unset XDG_DATA_DIRS; . "$1"; env | grep ^XDG_DATA_DIRS=; . "$1"; echo "$XDG_DATA_DIRS"' _ "$ROOT/session/uwsm-env.d/20-tinkero" 2>&1)
  assert_eq "$got" "XDG_DATA_DIRS=$want"$'\n'"$want" "uwsm: the session's folder comes first in '$dirs', once, and the rest stays"
done
PATH=$path_before; rm -rf "$d/prov"
start=$(code "$D/default/hypr/autostart.lua")
assert_contains "$start" 'hl.exec_cmd("tinkero-provision --session")' "autostart: first run is tinkero-provision's"
lacks "$start" "systemctl" "autostart: starts no unit itself"
assert_contains "$start" "env -u _ dbus-update-activation-environment --systemd --all" "autostart: what uwsm would not take back stays out of the user manager"
while read -r c; do assert_file "$R/$c" "autostart: $c is held"; done < <(grep -oE 'omarchy-[a-z-]+' <<<"$start" | sort -u)
env10=$(bash -c '. "$1"; env' _ "$D/default/uwsm/env.d/10-omarchy" 2>&1)
lacks "$env10" "not found" "uwsm: the session's environment calls nothing that is missing"
lacks "$env10" "AQ_SPLASH_ADOPT" "uwsm: no boot splash to adopt"
assert_contains "$env10" "TERMINAL=xdg-terminal-exec" "uwsm: the defaults are read"
newhome; out=$(timeout 10 omarchy-launch-shell 2>&1); rc=$?
assert_eq "$rc" 0 "launch-shell: ends with a clean exit of the shell"
assert_contains "$(cat "$LOG")" "quickshell -n -p $D/shell/startup-cover.qml" "launch-shell: the first shell of a session has its cover"
lacks "$(code "$R/omarchy-launch-shell")" "setup" "launch-shell: no owner setup to take a picture from"

# Every module that the configuration requires is held: a missing one stops Hyprland's config.
while read -r m; do assert_file "$D/${m//.//}.lua" "hyprland: $m is held"; done \
  < <(grep -rhvE '^[[:space:]]*--' "$D/default/hypr" --include='*.lua' | grep -oE 'require\("default\.hypr\.[a-z0-9.-]+[a-z0-9]"\)' | cut -d'"' -f2 | sort -u)
while read -r m; do assert_file "$D/default/hypr/apps/$m.lua" "hyprland: the rules for $m are held"; done < <(sed -nE 's/^  "([a-z0-9-]+)",$/\1/p' "$D/default/hypr/apps.lua")
assert_eq "$(sed -nE 's/^  "([a-z0-9-]+)",$/\1/p' "$D/default/hypr/apps.lua" | sort | paste -sd' ')" "$(cd "$D/default/hypr/apps" && printf '%s\n' *.lua | sed 's/\.lua$//' | sort | paste -sd' ')" "hyprland: and every held one is used"
hypr=$(code "$D"/default/hypr/*.lua "$D"/default/hypr/apps/*.lua "$D"/default/hypr/toggles/*.lua)
for w in webapp hyprbars titlebar minimize shift_caps_compose floating_apps floating-workspace mode-floated omarchy-dock omarchy-network-qr aarch64; do lacks "$hypr" "$w" "hyprland: no $w"; done

# --- windows and workspaces
printf '#!/bin/bash\n[[ $* == *"-p"* ]] && echo 7; exit 0\n' > "$d/bin/omarchy-notification-send"; chmod +x "$d/bin/omarchy-notification-send"
newhome; omarchy-hyprland-workspace-layout-toggle >/dev/null 2>&1
assert_contains "$(cat "$LOG")" 'mode = "scrolling"' "layout: next after tiling is scrolling"
newhome; LAYOUT=scrolling omarchy-hyprland-workspace-layout-toggle >/dev/null 2>&1
assert_contains "$(cat "$LOG")" 'mode = "dwindle"' "layout: next after scrolling is tiling"
newhome; omarchy-hyprland-workspace-layout-toggle back >/dev/null 2>&1
assert_contains "$(cat "$LOG")" 'mode = "scrolling"' "layout: back goes to the other one too"
for c in toggle default; do
  newhome; omarchy-hyprland-workspace-layout-$c floating >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 1 "layout $c: floating is refused"; assert_eq "$(cat "$LOG")" "" "layout $c: and changes nothing"
done
cp "$d/bin/hyprctl" "$d/hyprctl"; saved=.local/state/omarchy/workspace-layouts
newhome; mkdir -p "$HOME/$saved"; echo two > "$HOME/$saved/2.lua"; echo five > "$HOME/$saved/5.lua"
stub hyprctl 'case "$*" in *workspaces*) echo "[{\"id\":2,\"windows\":1,\"tiledLayout\":\"dwindle\"},{\"id\":5,\"windows\":0}]" ;; esac'
omarchy-hyprland-workspace-layout-default scrolling >/dev/null 2>&1
assert_eq "$(cd "$HOME/$saved" && echo *)" "2.lua default.lua" "layout default: a busy workspace keeps its own layout, an empty one follows the default"
newhome; mkdir -p "$HOME/$saved"; echo two > "$HOME/$saved/2.lua"; stub hyprctl 'exit 1'
omarchy-hyprland-workspace-layout-default scrolling >/dev/null 2>&1; rc=$?
assert_eq "$rc:$(cd "$HOME/$saved" && echo *)" "1:2.lua" "layout default: without Hyprland's answer nothing changes"
mv "$d/hyprctl" "$d/bin/hyprctl"; rm "$d/bin/omarchy-notification-send"
assert_eq "$(grep -rliE 'special:minimized|window-minimize|Minimize window|shift_caps_compose' "$D" --exclude-dir=shell | paste -sd' ')" "" "nothing names the minimize command, its workspace or upstream's own XKB option"
assert_contains "$(code "$D/default/hypr/input.lua")" 'local kb_options = "compose:rctrl"' "input: Right Ctrl is the compose key, which stock XKB knows"
assert_contains "$(cat "$D/config/hypr/input.lua")" 'kb_options = "compose:rctrl,grp:alts_toggle"' "input: and in the example that a person edits"
assert_eq "$(grep -rliE 'compose:caps|compose:.*caps|caps ?lock.*compose|compose.*caps ?lock' "$D" --exclude-dir=shell | paste -sd' ')" "" "input: nothing makes Caps Lock the compose key or says that it is"

# --- locking, time, keys, files, portal
newhome; printf '#!/bin/bash\necho lock >> "$LOG"\n' > "$d/bin/omarchy-system-lock"; printf '#!/bin/bash\nexit 0\n' > "$d/bin/omarchy-hw-laptop-closed"; printf '#!/bin/bash\nexit 1\n' > "$d/bin/omarchy-hw-external-monitors"
chmod +x "$d/bin"/omarchy-*; out=$(omarchy-system-lid-close 2>&1)
assert_contains "$(cat "$LOG")" lock "lid close: locks"; lacks "$out" "not found" "lid close: calls nothing that is missing"
printf '#!/bin/bash\nexit 0\n' > "$d/bin/omarchy-hw-external-monitors"; stub omarchy-hyprland-monitor-clamshell
newhome; omarchy-system-lid-close; assert_eq "$(cat "$LOG")" "omarchy-hyprland-monitor-clamshell " "lid close: docked, it only arranges the displays"
rm "$d/bin"/omarchy-*
printf '#!/bin/bash\necho "shell $*" >> "$LOG"; [[ $2 == status ]] && echo "{\\"secure\\":true}"; exit 0\n' > "$d/bin/omarchy-shell"; chmod +x "$d/bin/omarchy-shell"
newhome; out=$(omarchy-system-sleep-lock 2000 2>&1); rc=$?
assert_eq "$rc:$out" "0:" "sleep lock: succeeds once the shell is secure"; assert_contains "$(cat "$LOG")" "shell lock lock" "sleep lock: asks for the lock"
stub omarchy-notification-send; stub omarchy-shell '[[ $2 == status ]] && echo "{\"secure\":false,\"requested\":true}"; exit 0'
newhome; out=$(omarchy-system-sleep-lock 300 2>&1); rc=$?
assert_eq "$rc" 1 "sleep lock: fails when the shell never becomes secure"; assert_contains "$out" "did not secure the session within 300ms" "sleep lock: and says so"
assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "sleep lock: and notifies"
stub omarchy-shell '[[ $2 == lock ]] && echo missing-pam; exit 0'
newhome; out=$(omarchy-system-sleep-lock 2000 2>&1); rc=$?
assert_eq "$rc" 1 "sleep lock: fails when the lock has no PAM file"; assert_contains "$out" "no lock screen is configured" "sleep lock: and says so"
rm "$d/bin/omarchy-notification-send"
rm "$d/bin/omarchy-shell"
printf '#!/bin/bash\nprintf "%%s\\n" "$@" > "$HOME/note"\n' > "$d/bin/omarchy-notification-send"; chmod +x "$d/bin/omarchy-notification-send"
newhome; out=$(LC_ALL=C omarchy-notification-time 2>&1); assert_eq "$out" "" "notification time: calls nothing that is missing"
assert_contains "$(cat "$HOME/note" 2>/dev/null)" "$(LC_ALL=C date +%A)" "notification time: names the day"
rm "$d/bin/omarchy-notification-send"
newhome; out=$(omarchy-menu-keybindings --print 2>&1); lacks "$out" "not found" "keybindings menu: calls nothing that is missing"
newhome; omarchy-launch-files >/dev/null 2>&1; omarchy-launch-files-cwd >/dev/null 2>&1
assert_eq "$(grep -c '^uwsm-app -- nautilus --new-window' "$LOG")" 2 "files: GNOME Files, in a new window"
printf '#!/bin/bash\necho "browser $*" >> "$LOG"; touch "$HOME/browsed"; exit "${BROWSER_RC:-0}"\n' > "$d/bin/omarchy-launch-browser"; chmod +x "$d/bin/omarchy-launch-browser"
newhome; timeout 20 omarchy-network-captive-portal http://portal.test/ >/dev/null 2>&1; rc=$?
assert_eq "$rc" 0 "captive portal: ends once online"; assert_contains "$(cat "$LOG")" "browser http://portal.test/" "captive portal: opens in the default browser"
newhome; BROWSER_RC=1 timeout 20 omarchy-network-captive-portal http://portal.test/ >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "captive portal: without a browser it stops"
rm "$d/bin/omarchy-launch-browser"
for f in "$R"/omarchy-brightness-display "$D"/default/hypr/wide-gamut.lua; do [[ ! -f $f ]] || lacks "$(code "$f")" "apple" "no Apple hardware in ${f##*/}"; done
# --- capture and transcode: what cannot be done is said on the screen, for no terminal is open
stub omarchy-notification-send; stub hyprpicker; stub slurp 'echo "1,1 5x5"'; stub wl-copy 'cat > "$HOME/copied"'; stub omarchy-shell; stub omarchy-capture-region 'echo "1,1 5x5"'; stub grim
newhome; omarchy-capture-text >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "capture text, no tesseract: fails"
assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "capture text, no tesseract: notifies"
assert_contains "$(cat "$LOG")" "tesseract" "capture text, no tesseract: names it"
lacks "$(cat "$LOG")" "slurp" "capture text, no tesseract: before a region is picked"
stub tesseract 'exit 1'; newhome; omarchy-capture-text >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "capture text, tesseract fails: fails"; assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "capture text, tesseract fails: notifies"
stub tesseract; newhome; omarchy-capture-text >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "No text found" "capture text: says that there is no text"
stub tesseract 'echo hello'; newhome; omarchy-capture-text >/dev/null 2>&1; rc=$?
assert_eq "$rc:$(cat "$HOME/copied" 2>/dev/null)" "0:hello" "capture text: copies the text"
newhome; mkdir -p "$HOME/Videos"; omarchy-capture-screenrecording >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "screen recording, no recorder: fails"
assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "screen recording, no recorder: notifies"
assert_contains "$(cat "$LOG")" "gpu-screen-recorder" "screen recording, no recorder: names it"
lacks "$(cat "$LOG")" "omarchy-capture-region" "screen recording, no recorder: before a region is picked"
stub gpu-screen-recorder 'exit 1'; newhome; mkdir -p "$HOME/Videos"; omarchy-capture-screenrecording >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "screen recording, the recorder ends at once: notifies"
# the portal's picker is the only question: a monitor by name or a region is the helper's, which asks for a password
record() { newhome; mkdir -p "$HOME/Videos"; omarchy-capture-screenrecording "$@" >/dev/null 2>&1; }
for a in "" --fullscreen --with-desktop-audio; do
  record ${a:+"$a"}; assert_contains "$(grep '^gpu-screen-recorder' "$LOG")" "gpu-screen-recorder -w portal " "screen recording ${a:-alone}: through the portal"
  lacks "$(cat "$LOG")" "omarchy-capture-region" "screen recording ${a:-alone}: no region is asked for first"
done
stub gpu-screen-recorder 'exit 60'; record
assert_contains "$(cat "$LOG")" "gpu-screen-recorder -w portal" "screen recording, the picker is closed: it was asked"
lacks "$(cat "$LOG")" "omarchy-notification-send" "screen recording, the picker is closed: says nothing"
# the portal cannot record, as on AMD under Hyprland: the direct way is named and offered, with what was asked for
stub gpu-screen-recorder 'exit 50'; record --with-desktop-audio --webcam-size=small
said=$(grep '^omarchy-notification-send' "$LOG")
assert_contains "$said" "asks for an administrator's password" "screen recording, the portal fails: says what the direct way asks for"
assert_contains "$said" "--action Record directly omarchy-capture-screenrecording --direct --with --with-desktop-audio --webcam-size=small" "screen recording, the portal fails: and offers it, with the same options"
assert_eq "$(grep -c '^omarchy-notification-send' "$LOG")" 1 "screen recording, the portal fails: in one notification"
record --direct; lacks "$(cat "$LOG")" "Record directly" "screen recording, the direct way fails: it is not offered again"
assert_contains "$(cat "$LOG")" "gpu-screen-recorder -w 5x5+1+1 " "screen recording --direct: does without the portal"
# wf-recorder, which nothing requires, needs no password: with it the region picker follows a failed portal, and no closed one
stub wf-recorder 'for f; do :; done; : > "$f"; exec sleep 5'; record
assert_contains "$(cat "$LOG")" "wf-recorder -g 1,1 5x5" "screen recording, the portal fails: wf-recorder records a region where it is installed"
lacks "$(cat "$LOG")" "omarchy-notification-send" "screen recording, wf-recorder: nothing has failed"
kill "$(cat "$d/run/omarchy-screenrecord-pid")"; rm -f "$d/run"/omarchy-screenrecord-*
stub omarchy-capture-region 'exit 1'; record; lacks "$(cat "$LOG")" "wf-recorder" "screen recording, the portal fails and no region is picked: stops"
lacks "$(cat "$LOG")" "omarchy-notification-send" "screen recording, the portal fails and no region is picked: says nothing"
stub omarchy-capture-region 'echo "1,1 5x5"'; stub gpu-screen-recorder 'exit 60'; record; lacks "$(cat "$LOG")" "wf-recorder" "screen recording, the picker is closed: wf-recorder does not start either"
rm "$d/bin/wf-recorder"
# the password prompt of the direct way does not count as time to start in; a recorder that hangs without one is ended
nap=$(type -P sleep); stub sleep "exec $nap 0.01"; export nap
stub pgrep '[[ $* == "-P "*" -x pkexec" ]] || exit 1; echo >> "$HOME/asked"; (($(wc -l < "$HOME/asked") <= 120)) || { touch "$HOME/typed"; exit 1; }'
stub gpu-screen-recorder 'until [[ -e $HOME/typed ]]; do "$nap" 0.02; done; while [[ $1 != -o ]]; do shift; done; : > "$2"; exec "$nap" 20'
OMARCHY_SCREENRECORD_USE_PORTAL=false record; lacks "$(cat "$LOG")" "omarchy-notification-send" "screen recording, a slow password: the recorder is waited for"
assert_file "$d/run/omarchy-screenrecord-pid" "screen recording, a slow password: and records"
kill "$(cat "$d/run/omarchy-screenrecord-pid" 2>/dev/null)" 2>/dev/null; rm -f "$d/run"/omarchy-screenrecord-*
stub pgrep 'exit 1'; stub gpu-screen-recorder 'exec "$nap" 20'; OMARCHY_SCREENRECORD_USE_PORTAL=false record
assert_contains "$(cat "$LOG")" "The recording did not start" "screen recording, a recorder that hangs without a prompt: is given up"
# pkexec becomes the helper once the password is given (execv, the same pid), so from then on the time counts
stub pgrep '[[ $* == "-P "*" -x pkexec" ]] || exit 1; echo >> "$HOME/asked"; (($(wc -l < "$HOME/asked") <= 10))'
OMARCHY_SCREENRECORD_USE_PORTAL=false record
assert_contains "$(cat "$LOG")" "The recording did not start" "screen recording, a recorder that hangs after the password: is given up"
assert_eq "$(wc -l < "$HOME/asked")" 86 "screen recording: the limit counts from the end of the prompt, 10 looks and then 76"
stub pgrep 'exit 1'
rm "$d/bin/sleep"
# what the portal leaves out is said: --fullscreen, and where the webcam is
stub gpu-screen-recorder 'exit 60'; newhome; mkdir -p "$HOME/Videos"
out=$(omarchy-capture-screenrecording --fullscreen 2>&1 >/dev/null); assert_eq "$(grep -c -- --fullscreen <<<"$out"):$(wc -l <<<"$out")" "1:1" "screen recording --fullscreen: one line says that the portal's picker decides"
out=$(omarchy-capture-screenrecording 2>&1 >/dev/null); assert_eq "$out" "" "screen recording alone: says nothing of it"
stub ffplay; stub v4l2-ctl; stub omarchy-capture-webcam-resize; CLIENTS='[{"title":"WebcamOverlay"}]' record --with-webcam --webcam-device=/dev/video9
assert_contains "$(grep '^omarchy-notification-send' "$LOG")" "corner of the screen" "screen recording with the webcam: says where it is before the picker opens"
rm "$d/bin/"{ffplay,v4l2-ctl}
stub gpu-screen-recorder 'exit 1'; OMARCHY_SCREENRECORD_USE_PORTAL=false record
assert_contains "$(grep '^gpu-screen-recorder' "$LOG")" "gpu-screen-recorder -w 5x5+1+1 " "screen recording without the portal, for who sets it: a region"
stub omarchy-capture-region 'exit 1'; OMARCHY_SCREENRECORD_USE_PORTAL=false record
assert_contains "$(cat "$LOG")" "omarchy-capture-region" "screen recording without the portal, no region picked: it was asked"
lacks "$(cat "$LOG")" "omarchy-notification-send" "screen recording without the portal, no region picked: says nothing"
# Fedora's ffmpeg-free has no x264 or x265
stub file 'case $* in *.png) echo image/png ;; *) echo video/mp4 ;; esac'
stub ffmpeg '[[ $* == *-encoders* ]] && printf " V....D %s  x\n" $ENCODERS; exit "${FFMPEG_RC:-0}"'
transcode() { newhome; : > "$HOME/a.mov"; : > "$HOME/a.png"; omarchy-transcode "$@" >/dev/null 2>&1; rc=$?; }
export ENCODERS="libopenh264 aac"; newhome
for r in 4k 1080p 720p; do
  transcode "$d/home/a.mov" mp4 $r
  assert_eq "$rc" 0 "transcode $r: succeeds"; assert_contains "$(grep ' -i ' "$LOG")" "-c:v libopenh264" "transcode $r: H.264 from Fedora's encoder"
done
export ENCODERS="libopenh264 libx264 libx265"
transcode "$d/home/a.mov" mp4 4k; assert_contains "$(cat "$LOG")" "-c:v libx265" "transcode 4k: x265 where ffmpeg has it"
transcode "$d/home/a.mov" mp4 1080p; assert_contains "$(cat "$LOG")" "-c:v libx264" "transcode 1080p: x264 where ffmpeg has it"
export FFMPEG_RC=1; transcode "$d/home/a.mov" mp4 720p; unset FFMPEG_RC
if [[ $rc != 0 ]]; then ok "transcode: fails when ffmpeg does"; else not_ok "transcode: fails when ffmpeg does"; fi
assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "transcode, ffmpeg fails: notifies"
lacks "$(cat "$LOG")" "Saved and copied" "transcode, ffmpeg fails: does not say that it is saved"
stub magick 'exit 1'; transcode "$d/home/a.png" jpg low; assert_contains "$(cat "$LOG")" "omarchy-notification-send -u critical" "transcode, magick fails: notifies"
unset ENCODERS; stub magick; rm "$d/bin"/{omarchy-*,hyprpicker,slurp,wl-copy,grim,tesseract,gpu-screen-recorder,file,ffmpeg}
# what a key says when there is nothing to work on (found in the VM, docs/research/tinkero-45-stage-2-vm-check.md)
stub omarchy-notification-send; stub file 'echo image/png'
newhome; mkdir -p "$HOME/Pictures" "$HOME/Videos"; omarchy-transcode >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "transcode, no pictures or videos: fails"
assert_contains "$(cat "$LOG")" "No pictures or videos" "transcode, no pictures or videos: says so"
newhome; omarchy-transcode >/dev/null 2>&1; assert_contains "$(cat "$LOG")" "No pictures or videos" "transcode, no such folders: says so"
stub omarchy-menu-select 'cat >/dev/null; exit 1'; newhome; mkdir -p "$HOME/Pictures" "$HOME/Videos"; : > "$HOME/Pictures/a.png"; omarchy-transcode >/dev/null 2>&1
lacks "$(cat "$LOG")" "omarchy-notification-send" "transcode, nothing picked: says nothing"
stub omarchy-menu-select 'cat > "$HOME/offered"; exit 1'
for folder in Pictures Videos; do
  newhome; mkdir -p "$HOME/$folder"; : > "$HOME/$folder/a.png"; omarchy-transcode >/dev/null 2>&1
  assert_eq "$(cat "$HOME/offered" 2>/dev/null)" "$HOME/$folder/a.png" "transcode, only $folder exists: offers what is in it"
done
# find ends with 1 for a folder it may not read; a stub does so for root as well, who may read all
stub find '"$(PATH=/usr/bin:/bin command -v find)" "$@"; echo "find: Permission denied" >&2; exit 1'
newhome; mkdir -p "$HOME/Pictures" "$HOME/Videos"; : > "$HOME/Pictures/a.png"; omarchy-transcode >/dev/null 2>&1
assert_eq "$(cat "$HOME/offered" 2>/dev/null)" "$HOME/Pictures/a.png" "transcode, a folder that cannot be read: offers the rest"
newhome; mkdir -p "$HOME/Pictures" "$HOME/Videos"; omarchy-transcode >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "No pictures or videos" "transcode, a folder that cannot be read and nothing else: says so"
rm "$d/bin/find"
stub upower; newhome; omarchy-notification-battery >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "No battery found" "battery key, no battery: says so"
rm "$d/bin"/{omarchy-*,file,upower}
assert_contains "$(code "$D/default/hypr/toggles/window-opaque.lua")" 'o.window({ tag = "transparent" }, { opacity = "0.985 0.96" })' "opaque windows: one made transparent by its key stays so"
# --- Qt: its own portal theme, which every Qt has, with the icons that GTK uses
compose() { lua -e 'hl={env=function(k,v) if k=="XCOMPOSEFILE" then print(v) end end,config=function() end}; package.preload["default.hypr.nvidia"]=function() end; package.path=os.getenv("OMARCHY_PATH").."/?.lua;"..package.path; dofile(os.getenv("OMARCHY_PATH").."/default/hypr/envs.lua")' 2>&1; }
if type -P lua >/dev/null || PATH=$PATH:/usr/bin:/bin type -P lua >/dev/null; then lua() { command -p lua "$@"; }
  newhome; assert_eq "$(compose)" "$HOME/.config/omarchy/XCompose" "compose: the sequences are in a file only the session reads"
  : > "$HOME/.XCompose"; assert_eq "$(compose)" "$HOME/.XCompose" "compose: but the user's own are used where there are any"
fi
env_lua=$(code "$D/default/hypr/envs.lua")
assert_contains "$env_lua" 'hl.env("QT_QPA_PLATFORMTHEME", "xdgdesktopportal")' "Qt follows the portal's light or dark"
assert_contains "$env_lua" 'hl.env("QT_QPA_SYSTEM_ICON_THEME", "Adwaita")' "Qt uses Adwaita's icons"
assert_eq "$(grep -rlE 'qtengine|omarchy-theme-set-qt' "$D" | paste -sd' ')" "" "nothing names the Qt theme that Fedora does not have"
assert_no_path "$D/etc/mise" "mise: no settings for the whole computer, which other sessions would follow"

newhome; bash "$D/install/user/mise-work.sh"; assert_eq "$([[ -d $HOME/Work/tries ]] && echo yes)" yes "work: the folder is made"
newhome; echo mine > "$HOME/Work"; bash "$D/install/user/mise-work.sh" 2>/dev/null; assert_eq "$?:$(cat "$HOME/Work")" "0:mine" "work: a file of that name stays, and setting up goes on"
rm -rf "$d"; finish
