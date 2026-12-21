#!/bin/bash
# make-payload.sh OUTDIR: a stand-in for the installed tinkero payload (usr/share/omarchy,
# usr/share/tinkero, etc/dconf, usr/lib/systemd/user) for the tinkero-provision tests.
# The install/user leaves are one-line scripts that append to $LOG. Prints OUTDIR.
# Re-running over the same OUTDIR restores every fixture file (tests mutate them).
set -euo pipefail
out=$1; o=$out/usr/share/omarchy; t=$out/usr/share/tinkero
mkdir -p "$o"/{config/hypr,config/lazygit,"config/some app",config/chromium/Default,default/hypr/toggles} \
         "$o"/default/agents/skills/{omarchy,diagnose-crash} "$o"/applications \
         "$o"/install/user/{hardware/asus,first-run} \
         "$t"/{config/hypr,provision,config-notes} "$out/etc/dconf/profile" "$out/usr/lib/systemd/user"
echo 'require("default.hypr.omarchy")' > "$o/config/hypr/hyprland.lua"
echo '-- upstream bindings template' > "$o/config/hypr/bindings.lua"
echo '-- looknfeel v1' > "$o/config/hypr/looknfeel.lua"
printf '[alias]\n\tst = status\n' > "$o/config/lazygit/config.yml"
echo '{"chromium":true}' > "$o/config/chromium/Default/Preferences"
echo '--flag' > "$o/config/chromium-flags.conf"
echo 'ASCII mark' > "$o/icon.txt"
echo 'ASCII logo' > "$o/logo.txt"
echo '-- flags' > "$o/default/hypr/toggles/flags.lua"
echo '# fixture skill' > "$o/default/agents/skills/omarchy/SKILL.md"
echo '# fixture skill' > "$o/default/agents/skills/diagnose-crash/SKILL.md"
printf '[Desktop Entry]\nName=Foot\nExec=foot\n' > "$o/applications/foot.desktop"
echo 'space=yes' > "$o/config/some app/Disk Usage.conf"
# leaf NAME FILE [EXTRA]: a stand-in for an install/user leaf; it logs its name and the two
# variables the real leaves care about, then runs EXTRA (used to make one leaf fail on demand).
leaf() {
  # shellcheck disable=SC2016  # the leaf expands these variables when it is sourced, not here
  printf 'echo "leaf %s headless=${OMARCHY_THEME_HEADLESS:-} name=${OMARCHY_USER_NAME:-}" >> "$LOG"\n%s\n' "$1" "${3:-}" > "$o/install/user/$2"
}
# shellcheck disable=SC2016  # the leaf reads FAIL_THEME when it is sourced
leaf theme theme.sh 'if [[ ${FAIL_THEME:-} == 1 ]]; then exit 1; fi
# HOLD_THEME=FILE: the step leaves a program running that writes its number to FILE and waits until
# FILE is removed (for at most a minute), as a theme that starts a program of its own does
if [[ -n ${HOLD_THEME:-} ]]; then bash -c '"'"'echo $$ > "$1.tmp"; mv "$1.tmp" "$1"; for _ in $(seq 600); do [[ -e $1 ]] || exit 0; sleep 0.1; done'"'"' hold "$HOLD_THEME" & fi
# WAIT_THEME=FILE: the step itself waits the same way
if [[ -n ${WAIT_THEME:-} ]]; then echo $$ > "$WAIT_THEME.tmp"; mv "$WAIT_THEME.tmp" "$WAIT_THEME"; for _ in $(seq 600); do [[ -e $WAIT_THEME ]] || break; sleep 0.1; done; fi'
# shellcheck disable=SC2016  # the leaf reads FAIL_MISE_WORK when it is sourced
leaf mise-work mise-work.sh 'if [[ ${FAIL_MISE_WORK:-} == 1 ]]; then exit 1; fi'
leaf hardware-asus hardware/asus/fix-mic.sh
leaf hardware-nouveau hardware/fix-nouveau-cursor.sh
leaf audio-tuning first-run/audio-tuning.sh
# upstream's xcompose.sh shape: a heredoc into ~/.config/omarchy/XCompose with the user's name from the environment
# shellcheck disable=SC2016
printf 'mkdir -p ~/.config/omarchy; tee ~/.config/omarchy/XCompose >/dev/null <<EOF\ninclude "/usr/share/omarchy/default/xcompose"\n<Multi_key> <space> <n> : "$OMARCHY_USER_NAME"\nEOF\n' > "$o/install/user/xcompose.sh"
echo '-- tinkero bindings: tmux and herdr' > "$t/config/hypr/bindings.lua"
printf 'chromium/\nchromium-flags.conf\n' > "$t/provision/skip.list"
printf '# fixture units\nomarchy-keep.service\nmissing.service\n' > "$t/provision/session-units.list"
printf 'version=45.0\nrelease=1\n' > "$t/versions.lock"
echo 'Note for 45.0: nothing moved.' > "$t/config-notes/45.0.md"
printf 'user-db:tinkero\nsystem-db:local\n' > "$out/etc/dconf/profile/tinkero"
printf '[Service]\nExecStart=/bin/true\n' > "$out/usr/lib/systemd/user/omarchy-keep.service"
echo "$out"
