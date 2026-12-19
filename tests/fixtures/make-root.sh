#!/bin/bash
# make-root.sh OUTDIR: a tiny stand-in for this repository, with a desktop/ of a few files and
# Tinkero's own ones beside it, for the build/install-desktop tests. It has no branding/, so the
# branding step is skipped unless a test adds it. Prints OUTDIR.
set -euo pipefail
r=$1; t=$r/desktop
mkdir -p "$t"/{bin,config/hypr,etc/fastfetch,etc/sudoers.d,themes,applications,default/xdg-terminal-exec} \
  "$t"/default/{uwsm/env.d,systemd/user,fonts/omarchy,fontconfig/conf.avail,gtk,agents/skills/omarchy} \
  "$r"/{bin,session/uwsm-env.d,config/hypr,provision,config-notes} \
  "$r"/distro/fedora/{bin,lib,skills,pam,dconf/profile,xdg-terminal-exec} "$r"/systemd/omarchy-keep.service.d
# the desktop
for c in omarchy omarchy-keep-me; do printf '#!/bin/bash\necho %s\n' "$c" > "$t/bin/$c"; chmod 755 "$t/bin/$c"; done
printf '# path\tupstream path\ttag\tsha256\nbin/omarchy\tbin/omarchy\tv0\t00\n' > "$t/origin.tsv"
echo 'MIT fixture' > "$t/LICENSE"
echo '-- packaged default' > "$t/config/hypr/bindings.lua"
echo '{"text":"About"}' > "$t/etc/fastfetch/config.jsonc"
echo '%wheel ALL=(root) NOPASSWD: ALL' > "$t/etc/sudoers.d/omarchy-dns"
echo 'export OMARCHY_PATH=/usr/share/omarchy' > "$t/default/uwsm/env.d/10-omarchy"
printf '[Service]\nExecStart=/usr/bin/omarchy-keep-me\n' > "$t/default/systemd/user/omarchy-keep.service"
echo font > "$t/default/fonts/omarchy/omarchy.ttf"
echo '<fontconfig/>' > "$t/default/fontconfig/conf.avail/50-omarchy.conf"
echo "window { }" > "$t/default/gtk/glass.css"
printf '[Desktop Entry]\nType=Application\nName=Two Words\nExec=foot\n' > "$t/applications/Two Words.desktop"
printf '[Desktop Entry]\nType=Application\nName=Editor\nExec=omarchy-launch-editor %%f\nMimeType=text/plain;\n' > "$t/applications/omarchy-launch-editor.desktop"
echo foot.desktop > "$t/default/xdg-terminal-exec/hyprland-xdg-terminals.list"
echo '# fixture skill' > "$t/default/agents/skills/omarchy/SKILL.md"
# Tinkero's own files
printf 'version=0.0\nrelease=1\n' > "$r/versions.lock"
printf '#!/bin/bash\necho end\n' > "$r/bin/tinkero-session-end"
echo '[Desktop Entry]' > "$r/session/tinkero.desktop"
echo "<fontconfig>session</fontconfig>" > "$r/session/fonts.conf"
echo 'export DCONF_PROFILE=tinkero' > "$r/session/uwsm-env.d/20-tinkero"
echo '-- fixture bindings' > "$r/config/hypr/bindings.lua"
echo 'chromium/' > "$r/provision/skip.list"
echo 'omarchy-keep.service' > "$r/provision/session-units.list"
echo 'note' > "$r/config-notes/0.0.md"
echo '# lib' > "$r/distro/fedora/lib/pkg.sh"; printf 'foot\tdnf\tfoot\n' > "$r/distro/fedora/pkgmap.tsv"
echo '# fixture host guide' > "$r/distro/fedora/skills/host.md"
echo 'fixture wrapped' > "$r/distro/fedora/pam/omarchy-lock-password.wrapped"
echo 'fixture plain' > "$r/distro/fedora/pam/omarchy-lock-password.plain"
printf '#!/bin/bash\necho sync\n' > "$r/distro/fedora/bin/tinkero-pam-sync"
echo '-foot.desktop' > "$r/distro/fedora/xdg-terminal-exec/gnome-xdg-terminals.list"
echo 'user-db:tinkero' > "$r/distro/fedora/dconf/profile/tinkero"
printf '[Unit]\nDescription=fixture\n' > "$r/systemd/tinkero-keyring.service"
printf '[Unit]\nPartOf=graphical-session.target\n' > "$r/systemd/omarchy-keep.service.d/tinkero.conf"
echo "$r"
