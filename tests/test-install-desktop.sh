#!/bin/bash
# build/install-desktop on a fixture root, and the facts about the real desktop/ it relies on.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); r=$("$ROOT/tests/fixtures/make-root.sh" "$d/root")
run() { TINKERO_ROOT=$r "$ROOT/build/install-desktop" "$@" 2>&1; }
out=$(run "$d/dest") && rc=0 || rc=$?
p=$d/dest; o=$p/usr/share/omarchy; s=$p/usr/share/tinkero
assert_eq "$rc" 0 "installs the fixture"

# commands: one copy, in /usr/bin
assert_eq "$(cd "$p/usr/bin" 2>/dev/null && printf '%s ' *)" "omarchy omarchy-keep-me tinkero-pam-sync tinkero-session-end " "every command lands in /usr/bin"
for c in omarchy omarchy-keep-me tinkero-pam-sync tinkero-session-end; do
  if [[ -f $p/usr/bin/$c && -x $p/usr/bin/$c && ! -L $p/usr/bin/$c ]]; then ok "/usr/bin/$c is an executable file"; else not_ok "/usr/bin/$c is an executable file"; fi
done
assert_symlink "$o/bin/omarchy-keep-me" /usr/bin/omarchy-keep-me "the tree's bin/ points to it"
assert_eq "$(find "$o/bin" -mindepth 1 ! -type l 2>&1)" "" "the tree's bin/ has only symlinks"

# what does not ship
assert_no_path "$o/origin.tsv" "origin.tsv does not ship"
assert_eq "$(find "$p" -name 'origin.tsv*' 2>&1)" "" "nowhere in the payload"
assert_no_path "$o/etc" "the tree has no etc/"
assert_eq "$(cd "$p" 2>/dev/null && find etc -type f | sort | paste -sd' ')" "etc/dconf/profile/tinkero" \
  "/etc gets the dconf profile, nothing else"

# the rest of the tree, and where each system file lands
same() { if cmp -s "$r/$1" "$p/$2"; then ok "$2 is $1"; else not_ok "$2 is $1"; fi; }
same desktop/config/hypr/bindings.lua usr/share/omarchy/config/hypr/bindings.lua
same desktop/LICENSE usr/share/licenses/tinkero/LICENSE.omarchy
same desktop/etc/fastfetch/config.jsonc usr/share/tinkero/fastfetch/config.jsonc
same desktop/default/gtk/glass.css usr/share/tinkero/session/glass.css
same session/fonts.conf usr/share/tinkero/session/fonts.conf
same desktop/default/uwsm/env.d/10-omarchy usr/share/uwsm/env.d/10-omarchy
same session/uwsm-env.d/20-tinkero usr/share/uwsm/env.d/20-tinkero
same session/tinkero.desktop usr/share/wayland-sessions/tinkero.desktop
same desktop/default/fonts/omarchy/omarchy.ttf usr/share/fonts/omarchy/omarchy.ttf
same desktop/default/fontconfig/conf.avail/50-omarchy.conf usr/share/fontconfig/conf.avail/50-omarchy.conf
same desktop/default/systemd/user/omarchy-keep.service usr/lib/systemd/user/omarchy-keep.service
same systemd/tinkero-keyring.service usr/lib/systemd/user/tinkero-keyring.service
same systemd/omarchy-keep.service.d/tinkero.conf usr/lib/systemd/user/omarchy-keep.service.d/tinkero.conf
same versions.lock usr/share/tinkero/versions.lock
same distro/fedora/lib/pkg.sh usr/share/tinkero/pkg.sh
same distro/fedora/pkgmap.tsv usr/share/tinkero/pkgmap.tsv
same distro/fedora/pam/omarchy-lock-password.wrapped usr/share/tinkero/pam/omarchy-lock-password.wrapped
same distro/fedora/pam/omarchy-lock-password.plain usr/share/tinkero/pam/omarchy-lock-password.plain
same distro/fedora/dconf/profile/tinkero etc/dconf/profile/tinkero
same distro/fedora/skills/host.md usr/share/omarchy/default/agents/skills/omarchy/host.md
same config/hypr/bindings.lua usr/share/tinkero/config/hypr/bindings.lua
same provision/skip.list usr/share/tinkero/provision/skip.list
same provision/session-units.list usr/share/tinkero/provision/session-units.list
same config-notes/0.0.md usr/share/tinkero/config-notes/0.0.md
# the launchers and the terminal that only the session sees, through its XDG_DATA_DIRS
same distro/fedora/xdg-terminal-exec/gnome-xdg-terminals.list usr/share/xdg-terminal-exec/gnome-xdg-terminals.list
same desktop/default/xdg-terminal-exec/hyprland-xdg-terminals.list usr/share/tinkero/session/xdg-terminal-exec/hyprland-xdg-terminals.list
assert_eq "$(cd "$s/session" 2>&1 && printf "%s\n" * | paste -sd' ')" "applications fonts.conf glass.css xdg-terminal-exec" "session folder: launchers, the terminal list and the two files, nothing else"
assert_eq "$(cd "$s/session/applications" 2>&1 && find . -type f -name '*.desktop' | LC_ALL=C sort | paste -sd' ')" "./Two Words.desktop ./omarchy-launch-editor.desktop" "session folder: every launcher, as a file"
same "desktop/applications/Two Words.desktop" "usr/share/tinkero/session/applications/Two Words.desktop"
assert_contains "$(cat "$s/session/applications/mimeinfo.cache" 2>&1)" "text/plain=omarchy-launch-editor.desktop" "session folder: and what they open"
assert_no_path "$p/usr/share/applications" "no launcher where GNOME looks"
assert_eq "$(stat -c %a "$s/pam/omarchy-lock-password.wrapped" 2>&1)" 644 "a PAM variant is mode 0644"
assert_contains "$out" "4 commands" "the log counts the commands"

# refusals
out=$(run "$d/dest") && rc=0 || rc=$?
assert_eq "$rc" 1 "a DEST that is not empty is refused"; assert_contains "$out" "DEST must be empty" "and says so"
run >/dev/null && rc=0 || rc=$?; assert_eq "$rc" 1 "no DEST is refused"
ln -s omarchy "$r/desktop/bin/omarchy-alias"
out=$(run "$d/dest2") && rc=0 || rc=$?
assert_eq "$rc" 1 "a symlink in desktop/bin is refused"; assert_contains "$out" "omarchy-alias" "and named"
rm "$r/desktop/bin/omarchy-alias"
for f in default/agents/skills/omarchy etc/fastfetch/config.jsonc LICENSE; do
  mv "$r/desktop/$f" "$d/aside"
  run "$d/dest-missing" >/dev/null && rc=0 || rc=$?
  assert_eq "$rc" 1 "a desktop/ without $f is refused"
  mv "$d/aside" "$r/desktop/$f"; rm -rf "$d/dest-missing"
done

mv "$r/config" "$d/aside"; run "$d/dest-noconfig" >/dev/null && rc=0 || rc=$?
assert_eq "$rc" 0 "a repository without config/, which git does not keep when it is empty, installs"; mv "$d/aside" "$r/config"
mkdir "$d/few"; for t in bash dirname basename cat grep cut sed awk find ls; do ln -s "$(type -P "$t")" "$d/few/$t"; done
out=$(PATH=$d/few run "$d/dest3") && rc=0 || rc=$?
assert_eq "$rc" 1 "without update-desktop-database nothing is installed"; assert_contains "$out" "desktop-file-utils" "and the package it is in is named"
assert_no_path "$d/dest3" "before the first byte is written"

# the real desktop/
D=$ROOT/desktop
assert_eq "$(grep -vE '^(#|$)' "$D/default/xdg-terminal-exec/hyprland-xdg-terminals.list")" foot.desktop "the session's terminal is foot"
assert_eq "$(grep -vE '^(#|$)' "$ROOT/distro/fedora/xdg-terminal-exec/gnome-xdg-terminals.list" 2>&1)" $'-foot.desktop\n-footclient.desktop\n-foot-server.desktop\norg.gnome.Ptyxis.desktop' "and not GNOME's, which stays Ptyxis, also when another one is installed"
for f in "$D"/default/applications/omarchy-agent-*.desktop; do
  assert_eq "$(grep '^OnlyShowIn=' "$f")" "OnlyShowIn=Hyprland;" "$(basename "$f"), which goes to the home folder, stays out of GNOME"
done
assert_eq "$(grep -rl '\[Install\]' "$D/default/systemd/user" "$ROOT/systemd")" "" "no unit has an [Install] section"
for c in pkg-add pkg-drop pkg-present pkg-missing setup-security-fingerprint remove-security-fingerprint install-ai-cli version; do
  if [[ -x $D/bin/omarchy-$c ]]; then ok "omarchy-$c is in desktop/bin"; else not_ok "omarchy-$c is in desktop/bin"; fi
  assert_eq "$(grep -c "^bin/omarchy-$c"$'\t' "$D/origin.tsv")" 0 "omarchy-$c is Tinkero's own: no origin row"
done
# no picture comes from desktop/: each needs a row in branding/images.tsv, or is rendered
assert_eq "$(find "$D/themes" -type f ! -name '*.toml' ! -name '*.lua' ! -name '*.json' ! -name '*.theme')" "" "desktop/themes holds no picture"
# the theme picker then shows a theme by its first wallpaper
h=$d/home; mkdir -p "$h/themes/a/backgrounds" "$d/stub"
for f in 2-b.jpg 1-a.webp 3-c.png; do echo x > "$h/themes/a/backgrounds/$f"; done
printf '#!/bin/bash\necho a\n' > "$d/stub/omarchy-theme-list"; printf '#!/bin/bash\necho "$@"\n' > "$d/stub/omarchy-menu-images"; chmod +x "$d"/stub/*
out=$(env -i HOME="$h" OMARCHY_PATH="$h" PATH="$d/stub:/usr/bin:/bin" "$D/bin/omarchy-theme-switcher" 2>&1)
assert_contains "$out" "theme-selector/previews" "the theme picker opens on its previews"
assert_symlink "$h/.cache/omarchy/theme-selector/previews/a.webp" "$h/themes/a/backgrounds/1-a.webp" "a theme's preview is its first wallpaper"
# every script under install/ that tinkero-provision names is there
# shellcheck disable=SC2016  # $OMARCHY_PATH is the text searched for
mapfile -t leaves < <(grep -oE '\$OMARCHY_PATH/install/[a-z0-9/-]+\.sh' "$ROOT/bin/tinkero-provision" | sort -u | sed 's|^[^/]*/||')
for f in "${leaves[@]}"; do assert_file "$D/$f" "tinkero-provision finds $f"; done
# the keyring (stage 0 findings, item 1)
# the login screen's entry starts Hyprland itself: the package "hyprland", whose entry uwsm could
# start instead, would put a bare Hyprland beside Tinkero
k=$(cat "$ROOT/session/tinkero.desktop")
assert_eq "$(sed -n 's/^Exec=//p' <<<"$k")" "uwsm start -g -1 -e -D Hyprland -N Tinkero -- /usr/bin/start-hyprland" "session: uwsm starts the compositor's command"
assert_eq "$(grep -c 'hyprland\.desktop' <<<"$k")" 0 "session: and needs no other entry"
assert_eq "$(cd "$ROOT" && grep -rnE 'wayland-wm(-env)?@[^.*]' bin session systemd provision desktop | wc -l)" 0 "session: nothing names the compositor's unit, whose name follows that command"
k=$(cat "$ROOT/systemd/tinkero-keyring.service" 2>/dev/null)
assert_eq "$(grep -cxF "Type=oneshot" <<<"$k")" 1 "keyring: a oneshot"
assert_eq "$(grep -cxF "PartOf=graphical-session.target" <<<"$k")" 1 "keyring: bound to the session"
assert_eq "$(grep -cxF "ExecStart=/usr/bin/systemctl --user start oo7-daemon.service" <<<"$k")" 1 "keyring: starts oo7"
assert_eq "$(grep -cx tinkero-keyring.service "$ROOT/provision/session-units.list")" 1 "keyring: the session starts it"
# the power profile: polkit lets only the active session set it, so it goes back before the session is over
k=$(cat "$ROOT/systemd/tinkero-power-profile.service" 2>/dev/null)
assert_eq "$(grep -cxF "PartOf=graphical-session.target" <<<"$k")" 1 "power profile: bound to the session"
assert_eq "$(grep -cxF "ExecStart=/usr/bin/omarchy-powerprofiles-init" <<<"$k")" 1 "power profile: the choice made in Tinkero is applied at the start"
assert_eq "$(grep -cxF "ExecStop=/usr/bin/omarchy-powerprofiles-set restore" <<<"$k")" 1 "power profile: and the one from before comes back at the end"
assert_eq "$(grep -cx tinkero-power-profile.service "$ROOT/provision/session-units.list")" 1 "power profile: the session starts it"
assert_eq "$(grep -c powerprofiles "$D/default/hypr/autostart.lua")" 0 "power profile: and nothing else does"
rm -rf "$d"; finish
