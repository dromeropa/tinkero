#!/usr/bin/env bash
# omarchy-agent-look-plugin on Fedora, whose Qt drops console.log unless a rule turns it on: what
# the preview says of itself must still be read, or the command waits its full 25 seconds and an
# agent is not told what is wrong with its widget.
source "$(dirname "$0")/lib.sh"
T=$(mktmp); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home" "$T/plugin"
echo '{"entryPoints": {"barWidget": "BarWidget.qml"}}' > "$T/plugin/manifest.json"
touch "$T/plugin/BarWidget.qml"

# Hyprland: starts what exec_cmd names. DISPLAY_OFF=1 takes the offscreen way.
cat > "$T/bin/hyprctl" <<'E2'
#!/usr/bin/env bash
if [[ $1 == monitors ]]; then [[ -n ${DISPLAY_OFF:-} ]] && echo '[{"dpmsStatus":false}]' || echo '[{"dpmsStatus":true}]'; exit; fi
command=$(python3 -c 'import json,sys; s=sys.argv[1]; print(json.JSONDecoder().raw_decode(s[s.index("(")+1:])[0])' "$2")
eval "$command" &
E2
# Quickshell as Fedora's Qt has it: a console.log line only with the rule.
cat > "$T/bin/quickshell" <<'E2'
#!/usr/bin/env bash
if [[ ${QT_LOGGING_RULES:-} == *qml.debug=true* ]]; then echo " DEBUG qml: $SAYS"; fi
[[ $SAYS == PREVIEW_SAVED* ]] && echo picture > "$(dirname "$2")/shot.png"
exit 0
E2
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\ncp "$1" "${@: -1}"\n' > "$T/bin/magick"
# The command's waits: counted, not slept.
printf '#!/usr/bin/env bash\necho x >> "%s/sleeps"\nexec /usr/bin/sleep 0.02\n' "$T" > "$T/bin/sleep"
chmod +x "$T"/bin/*

look() { # WHAT THE PREVIEW SAYS, [DISPLAY_OFF]
    : > "$T/sleeps"
    out=$(SAYS=$1 DISPLAY_OFF=${2:-} HOME=$T/home OMARCHY_PATH=$ROOT/desktop PATH=$T/bin:$PATH TMPDIR=$T \
        bash "$ROOT/desktop/bin/omarchy-agent-look-plugin" "$T/plugin" --out "$T/out.png" 2>&1)
    rc=$?
}
soon() { if [[ $(wc -l < "$T/sleeps") -lt 40 ]]; then ok "$1"; else not_ok "$1" "it waited the whole time"; fi; }

for off in "" 1; do
    where=${off:+, display off}
    look "PREVIEW_SAVED 24x26 24x26" "$off"
    assert_eq "$rc" 0 "a widget that draws: exit 0$where"
    assert_contains "$out" "widget: 24x26," "its size is told$where"
    soon "without waiting the time out$where"
    look "PREVIEW_ERROR --set cuont: the widget has no property cuont" "$off"
    assert_eq "$rc" 1 "a widget that does not: exit 1$where"
    assert_contains "$out" "the widget has no property cuont" "what is wrong is told$where"
    assert_eq "$(grep -c cuont <<<"$out")" 1 "and only once$where"
    soon "at once$where"
done
look "PREVIEW_ERROR file://$T/plugin/BarWidget.qml:7:11: Expected token"
assert_eq "$(grep -c 'Expected token' <<<"$out")" 1 "a QML error in the plugin is told once"
look "PREVIEW_SAVED 0x26 0x26"
assert_contains "$out" "implicit size is 0x26" "a widget without a width is a problem"
finish
