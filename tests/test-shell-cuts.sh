#!/bin/bash
# The shell as Tinkero cut it: what its files import and name exists, nothing that was left out is
# still called, and the logic the cuts changed still answers. The JavaScript parts run in node (CI
# installs nodejs; without it they are skipped). Nothing here starts the shell.
# shellcheck disable=SC2016  # whole file: searched texts hold variables of their own
source "$(dirname "$0")/lib.sh"
d=$(mktmp); D=$ROOT/desktop; S=$D/shell; J=$D/config/omarchy/shell.json
lacks() { if grep -qE -- "$2" <<<"$1"; then not_ok "$3" "found: $(grep -E -- "$2" <<<"$1" | head -3)"; else ok "$3"; fi; }

# --- every import, and every file a manifest or a literal names, is there
python3 -I - "$S" > "$d/refs" <<'PY'
import glob, json, os, re, sys

shell = sys.argv[1]
count = 0

def need(owner, path, what):
    global count
    count += 1
    if not os.path.exists(path):
        print(f"missing {os.path.relpath(owner, shell)}: {what}")

for folder, _, names in os.walk(shell):
    types = {n[:-4] for n in names if n.endswith(".qml")}
    for name in names:
        path = os.path.join(folder, name)
        if name.endswith((".qml", ".js")):
            text = open(path, encoding="utf-8").read()
            for ref in re.findall(r'^\s*\.?import\s+"([^"]+)"', text, re.M):
                need(path, os.path.join(folder, ref), ref)
            for ref in re.findall(r'^\s*import\s+qs\.([A-Za-z.]+)', text, re.M):
                need(path, os.path.join(shell, ref.replace(".", "/")), "qs." + ref)
            for ref in re.findall(r'(?:resolvedUrl\(|\bsource:\s*)"([^":$]+\.(?:qml|js|svg|png|sh|py))"', text):
                need(path, os.path.join(folder, ref), ref)
            for ref in re.findall(r'shellDir\s*\+\s*"/([^"]+\.[a-z]+)"', text):
                need(path, os.path.join(shell, ref), ref)
        elif name == "qmldir":
            for line in open(path, encoding="utf-8"):
                words = line.split()
                if words and words[-1].endswith((".qml", ".js")):
                    need(path, os.path.join(folder, words[-1]), words[-1])
        elif name.endswith("manifest.json"):
            data = json.load(open(path, encoding="utf-8"))
            for ref in data.get("entryPoints", {}).values():
                need(path, os.path.join(folder, ref), ref)
            for clone in data.get("omarchy", {}).get("clonePaths", []):
                need(path, os.path.join(folder, clone["source"]), clone["source"])
print(f"checked {count}")
PY
refs=$(cat "$d/refs")
lacks "$refs" '^missing' "every import and every file a manifest names exists"
n=$(sed -n 's/^checked //p' <<<"$refs")
if [[ ${n:-0} -gt 100 ]]; then ok "and they were found to be checked ($n)"; else not_ok "and they were found to be checked" "only '$n'"; fi

# --- the bar's default configuration
ids=$(find "$S/plugins" -name '*manifest.json' -exec jq -r .id {} + | sort)
used=$(jq -r '[.bar.layout[][], .plugins[]] | .[] | if type == "object" then .id else . end' "$J" | sort -u)
assert_contains "$used" "omarchy.network" "shell.json: its widgets are read"
assert_eq "$(comm -23 <(echo "$used") <(echo "$ids"))" "" "shell.json: every plugin it names has a folder"
for p in dock elsewhen weather system-update camera mv7plus; do
  lacks "$(cat "$J")" "\"(omarchy\\.)?$p\"" "shell.json: no $p"
done
assert_eq "$(jq -r '.bar.layout.centerEnd | length' "$J")" 0 "shell.json: nothing after the clock"
lacks "$(jq -r '.barWidget.schema[] | select(.key == "items") | .options[].value' "$S/plugins/bar/widgets/Indicators.manifest.json"; grep -h defaultIndicatorEntries: "$S/plugins/bar/widgets/Indicators.qml")" "Passwordless" "indicators: no passwordless warnings"
while IFS= read -r i; do assert_file "$S/plugins/bar/indicators/$i.qml" "indicators: $i has its file"
done < <({ jq -r '.barWidget.schema[] | select(.key == "items") | .options[].value' "$S/plugins/bar/widgets/Indicators.manifest.json"
  sed -nE 's/.*defaultIndicatorEntries: \[(.*)\].*/\1/p' "$S/plugins/bar/widgets/Indicators.qml" | tr -d '" ' | tr ',' '\n'; } | sort -u)

# --- nothing that was left out is still named
lacks "$(grep -rn OmarchyLoadPatch "$S")" . "no pragma of the patched Quickshell"
lacks "$(grep -rnE 'omarchy-dns|omarchy-region|[sS]peed[tT]est|wifiqr' "$S/plugins/panels/network")" . "network: no DNS switcher, region check, speed test or QR card"
lacks "$(grep -rnE 'omarchy\.(speedtest|wifiqr|dock|weather|elsewhen|tailscale|camera|mv7plus|system-update|local-models)\b' "$S" --include='*.qml' --include='*.js' --include='*.json')" . "no plugin that was left out is summoned"
lacks "$(grep -rnE 'omarchy-(theme-bg-boot-intro|launch-versions|menu-timezone|language|drive-unlock|models)\b' "$S")" . "no command that was left out is run"
for gate in missing-refs arch-leak; do
  lacks "$(cat "$ROOT/ci/allow/$gate.allow")" '^usr/share/omarchy/(shell|config)/' "$gate.allow: nothing allowed in the shell or its configuration"
done

# --- agents panel: what it offers is what the commands take
P=$S/plugins/agents/Panel.qml; R=$D/bin
tiles=$(grep -E '^ *\{ providerId: "' "$P")
# the sign-in commands and the installer call Cursor by two names
harness() { if [[ $1 == cursor ]]; then echo cursor-agent; else echo "$1"; fi; }
roster=$(sed -nE 's/^agy \| (.*)\) tool=.*/agy \1/p; s/^(amp \| qwen|omp)\) tool=.*/\1/p' "$R/omarchy-install-ai-cli" | tr -d '|' | xargs -n1 | sort | paste -sd' ')
offered=$(sed -nE 's/.*providerId: "([a-z-]+)".*/\1/p' <<<"$tiles" | while read -r p; do harness "$p"; done | sort | paste -sd' ')
assert_eq "$(wc -w <<<"$roster")" 13 "agents: the installer's agents are read"
assert_eq "$offered" "$roster" "agents: the panel offers the agents that can be installed, and no other"
signin=$(grep -v terminalLogin <<<"$tiles" | sed -nE 's/.*providerId: "([a-z-]+)".*/\1/p' | sort | paste -sd' ')
assert_eq "$signin" "$(sed -nE 's/.*\[--reauth <account>\] \[([a-z|]+)\].*/\1/p' "$R/omarchy-agent-account-add" | head -1 | tr '|' '\n' | sort | paste -sd' ')" "agents: the panel signs in to those omarchy-agent-account-add knows; the rest open in a terminal"
assert_eq "$(sed -nE 's/.*property var signOutProviders: \[(.*)\].*/\1/p' "$P" | tr -d '",' | xargs -n1 | sort | paste -sd' ')" "$signin" "agents: and signs the same ones out"
map=$(sed -n '/property var harnesses: ({/,/})/p' "$P" | sed -nE 's/^ *([a-z]+): "([a-z-]+)".*/\1 \2/p')
assert_eq "$(cut -d' ' -f1 <<<"$map" | sort | paste -sd' ')" "$(cd "$R" && printf '%s\n' omarchy-agent-usage-* | sed 's/omarchy-agent-usage-//' | grep -v '^update$' | sort | paste -sd' ')" "agents: a terminal button for each agent whose usage is read"
while read -r p h; do if [[ " $roster " == *" $h "* ]]; then ok "agents: $p opens $h, which can be installed"; else not_ok "agents: $p opens $h, which can be installed"; fi; done <<<"$map"
assert_eq "$(jq -r '.barWidget.defaults.providers | keys | join(" ")' "$S/plugins/agents/manifest.json")" "$(cut -d' ' -f1 <<<"$map" | sort | paste -sd' ')" "agents: the settings name those agents"
lacks "$(cat "$P" "$S/plugins/agents/Main.qml")" '[lL]ocalModel|[tT]ailscale|--provider|/etc/omarchy/region' "agents: no local models, Tailscale or region"
kinds=$(sed -nE 's/.*label: .*kind: "([a-z]+)".*/\1/p' "$P"); assert_contains "$kinds" theme "agents: the starters are read"
for k in $kinds; do if grep -qE "^$k\) prompt=" "$R/omarchy-agent-make"; then ok "agents: omarchy-agent-make knows '$k'"; else not_ok "agents: omarchy-agent-make knows '$k'"; fi; done
# the mark that says why numbers are old stands after the last word of its line, and before the buttons
assert_contains "$(grep -A1 'id: sectionNote' "$P")" 'sectionPlan.visible && sectionPlan.width > 0 ? sectionPlan.right : sectionAccount.visible ? sectionAccount.right : sectionName.right' "agents: the mark follows the plan, else the account's name, else the agent's"
assert_contains "$(grep 'property real textEnd:' "$P")" '(sectionNote.visible ? sectionNote.implicitWidth + Style.space(8) : 0)' "agents: the line's text leaves the mark its place before the buttons"

# --- a session's first shell, and the ones after it
# the launcher covers the startup until the shell has marked the session; both name one file
assert_eq "$(grep -ohE 'omarchy/background-intro\.session-id' "$D/bin/omarchy-launch-shell" "$S/services/BackgroundIntro.qml" | sort | uniq -c | xargs)" \
  "2 omarchy/background-intro.session-id" "startup: launcher and shell use the same marker"
mkdir -p "$d/bin" "$d/home/.local/state/omarchy"; export LOG=$d/log
for s in systemd-cat hyprctl logger; do printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "$s" > "$d/bin/$s"; chmod +x "$d/bin/$s"; done
covers() { : > "$LOG"; env -u OMARCHY_SESSION_ID "$@" HOME="$d/home" OMARCHY_PATH="$D" PATH="$d/bin:$PATH" bash "$D/bin/omarchy-launch-shell" >/dev/null 2>&1; sleep 0.1; grep -c startup-cover.qml "$LOG"; }
assert_eq "$(covers HYPRLAND_INSTANCE_SIGNATURE=one)" 1 "startup: a session's first shell is covered"
echo one > "$d/home/.local/state/omarchy/background-intro.session-id"
assert_eq "$(covers HYPRLAND_INSTANCE_SIGNATURE=one)" 0 "startup: a restart in the marked session is not"
assert_eq "$(covers HYPRLAND_INSTANCE_SIGNATURE=two)" 1 "startup: the next session is covered again"

# without the mark every restart would be covered again: the startup's end writes it, and nothing else
assert_contains "$(sed -n '/^  function endStartup() {/,/^  }/p' "$S/services/BackgroundIntro.qml")" 'sessionMarker.setText(sessionId + "\n")' "startup: its end marks the session"
assert_eq "$(grep -rnE 'sessionMarker\.(setText|setData)|>.*session_marker' "$S" "$D/bin" | wc -l)" 1 "startup: and nothing else writes the marker"

lacks "$(cat "$S/startup-cover.qml" "$S/services/BackgroundIntro.qml" "$S/shell.qml")" 'omarchy-splash|default/splash|STARTUP_COVER_IMAGE|[tT]hemeIntro|"owe"' "startup: no boot splash, setup picture, theme intro or video renderer"
lacks "$(cat "$S/plugins/polkit/PolkitAgent.qml")" '[dD]rive|udisksctl' "polkit: no card for encrypted drives"

# --- backgrounds: a command moves the link and tells the shell
export HOME=$d/home; mkdir -p "$HOME/.local/state/omarchy/current/theme/backgrounds"
touch "$HOME/.local/state/omarchy/current/theme/backgrounds/"{a.png,a2.mp4,b.png}; echo t > "$HOME/.local/state/omarchy/current/theme.name"
printf '#!/bin/bash\necho "omarchy-shell $*" >> "$LOG"\n' > "$d/bin/omarchy-shell"; chmod +x "$d/bin/omarchy-shell"
for n in a b a; do
  : > "$LOG"; PATH=$d/bin:$D/bin:$PATH omarchy-theme-bg-next >/dev/null 2>&1
  b=$HOME/.local/state/omarchy/current/theme/backgrounds/$n.png
  assert_eq "$(readlink "$HOME/.local/state/omarchy/current/background")" "$b" "background: next moves the link to $n"
  assert_eq "$(cat "$LOG")" "omarchy-shell -q background set $b" "background: and has the shell show $n"
done
# pictures only: no video background, and none of the program that drew them
lacks "$(grep -rniE 'isVideo|videoPoster|videoBackground|is_video|pending_video|\.?(mp4|webm)\b|\bowe\b[^ ]*(-| owns|.s |manages| draws)' "$S/Commons" "$S/Ui" "$S/services" "$S/plugins/background" "$S/plugins/lock" "$S/plugins/image-picker" \
  "$D"/bin/omarchy-{theme-*,menu-images,bar-text-color} "$D/default/hypr")" . "backgrounds: no video, its stills or its renderer"
lacks "$(grep -rnE '[sS]uspended' "$S/plugins/background" "$S/services/BackgroundIntro.qml")" . "backgrounds: the layer is never handed over"
lacks "$(find "$S/plugins/lock" -name 'poster*'; grep poster "$D/origin.tsv")" . "lock: no still taken from a video"
# every function a command calls on the shell itself is one it has
functions=$(awk '/target: "shell"$/ {on=1} on' "$S/shell.qml" | sed -nE 's/^    function ([A-Za-z]+)\(.*/\1/p')
called=$(grep -rhoE '(omarchy-shell|shell_ipc)( -q)? shell [a-z][A-Za-z]+' "$D/bin" "$D/default" | awk '{print $NF}' | sort -u)
assert_contains "$called" applyTheme "shell IPC: the calls are read"
assert_eq "$(comm -23 <(echo "$called") <(sort -u <<<"$functions"))" "" "shell IPC: every function a command calls exists"

# --- the app list: entries that stay out of it
apps=$HOME/.local/share/applications; mkdir -p "$apps"
printf '[Desktop Entry]\nName=A\n' > "$apps/shown.desktop"; printf '[Desktop Entry]\nNoDisplay=true\n' > "$apps/hidden one.desktop"
printf '[Desktop Entry]\nOnlyShowIn=KDE;\n' > "$apps/kde.desktop"; printf '[Desktop Entry]\nOnlyShowIn=KDE;Hyprland;\nX-Omarchy-Dock-Click=new\n' > "$apps/both.desktop"
printf '[Desktop Entry]\nNotShowIn=Hyprland;\n[Desktop Action x]\nNoDisplay=true\n' > "$apps/not.desktop"
printf '[Desktop Entry]\nTryExec=not-installed-here\n' > "$apps/gone.desktop"; printf '[Desktop Entry]\nTryExec=bash\n' > "$apps/tried.desktop"
assert_eq "$(XDG_DATA_DIRS=$d/none "$S/services/desktop-entries.sh" Hyprland:omarchy | sort | paste -sd,)" "gone,hidden one,kde,not" "apps: the hidden entries, by id and nothing else"
lacks "$(cat "$S/services/AppLibrary.qml" "$S/services/desktop-entries.sh")" '[dD]ock|[vV]ersion' "apps: no dock clicks or package versions"

if ! command -v node >/dev/null; then ok "skipped: node is not installed"; rm -rf "$d"; finish; exit; fi
# the icons Tinkero's launchers name are in AdwaitaLegacy, in a folder of its own
i=$d/icons-data/icons; mkdir -p "$i"/AdwaitaLegacy/{16x16,48x48}/legacy "$i/hicolor/48x48/actions"
touch "$i"/AdwaitaLegacy/{16x16,48x48}/legacy/web-browser.png "$i/hicolor/48x48/actions/zoom.png"
scan=$(node -e 'const f=require("fs").readFileSync(process.argv[1],"utf8").match(/  function iconIndexScanCommand\(\) \{[^]*?\n  \}\n/)[0]; console.log(eval("("+f+")")())' "$S/services/AppLibrary.qml")
found=$(XDG_DATA_DIRS=$d/icons-data bash -c "$scan")
assert_contains "$found" "AdwaitaLegacy/48x48/legacy/web-browser.png" "icons: the largest of Adwaita's older icons is found"
lacks "$found" "zoom" "icons: and an action icon is still not"

# --- lock: a dictation ends with it, and the lock does not wait for that
# what is asked for over IPC is all there is: the key, the menu, idling and the lid go through
# omarchy-system-lock, the monitor before sleep asks by itself
assert_eq "$(grep -c 'beginLock()' "$S/plugins/lock/Service.qml")" 3 "lock: one function locks, for IPC and for a stranded lock"
turn=0; l=$d/lock; mkdir -p "$l/bin" "$l/home/.config/omarchy/defaults"; echo voxtype > "$l/home/.config/omarchy/defaults/dictation"
# locks WANT NAME STEP...: each run logs to a file of its own, for its commands outlive it
locks() { local want=$1 name=$2; shift 2; turn=$((turn + 1))
  assert_eq "$(env HOME="$l/home" XDG_RUNTIME_DIR="$l" LOG="$l/log$turn" PATH="$l/bin:$D/bin:$PATH" node "$ROOT/tests/fixtures/lock-begin.js" "$S/plugins/lock/Service.qml" "$@" 2>&1)" "$want" "$name"; }
# calls COUNT: the voxtype calls of the last run, once they are all in
calls() { local i; for ((i = 0; i < 40; i++)); do (($(cat "$l/log$turn" 2>/dev/null | wc -l) >= $1)) && break; sleep 0.05; done; sleep 0.2; sort "$l/log$turn" | uniq -c | xargs; }
voxtype() { printf '#!/bin/bash\necho "voxtype $*" >> "$LOG"\n%s\n' "$1" > "$l/bin/voxtype"; chmod +x "$l/bin/voxtype"; }
cancel="run:timeout -k 1 3 omarchy-dictation cancel"
once="lock-requested lock-pending $cancel"
voxtype ""
covered="secure=true $cancel"
locks "$once ok coming" "lock: the lock is on its way before the dictation is cancelled" lock
assert_eq "$(calls 1)" "1 voxtype record cancel" "lock: voxtype is told to drop it"
# one that starts after the request and before the lock shows is not dropped by the first cancel
locks "$once ok $covered locked" "lock: cancels again once the screen is covered" lock secure
assert_eq "$(calls 2)" "2 voxtype record cancel" "lock: and voxtype is told both times"
locks "$once ok $covered ok locked" "lock: asked for again while locked, as before sleep, cancels no more" lock secure lock
locks "$once ok $covered unlocked secure=false $once ok $covered locked" "lock: the next lock cancels again, the unlocking does not" lock secure unlock lock secure
assert_eq "$(calls 4)" "4 voxtype record cancel" "lock: twice for each"
locks "lock-stranded $once $covered locked" "lock: a lock taken over cancels too" stranded secure
locks "missing-pam open" "lock: one that is refused leaves the dictation alone" no-pam lock
locks "lock-requested lock-pending warned ok secure=true warned locked" "lock: comes when no command can be started at all" no-spawn lock secure
voxtype "exit 1"; locks "$once ok $covered locked" "lock: comes when voxtype fails" lock secure
voxtype "trap '' TERM; sleep 60"; locks "$once ok $covered locked" "lock: and does not wait for one that hangs" lock secure
rm "$l/bin/voxtype"; locks "$once ok $covered locked" "lock: comes without voxtype" lock secure

# --- idle: the lock comes on time whatever the screensaver does
cycle() { node "$ROOT/tests/fixtures/idle-cycle.js" "$S/plugins/services/idle/Service.qml" "$@"; }
on_time="screensaver@150 lock@300"
assert_eq "$(cycle idle +200)" "$on_time" "idle: a screensaver that never ends is followed by the lock"
assert_eq "$(cycle idle exit:127 +200)" "$on_time" "idle: so is a missing one"
assert_eq "$(cycle idle exit:1 +200)" "$on_time" "idle: so is one that is turned off"
assert_eq "$(cycle idle +10 resume exit:139 +200)" "$on_time" "idle: so is one that crashes, though Hyprland reports activity when its layer goes"
assert_eq "$(cycle idle +10 exit:139 resume +200)" "$on_time" "idle: in either order"
assert_eq "$(cycle idle +1 resume exit:139 +200)" "$on_time" "idle: and just after it started"
assert_eq "$(cycle idle +10 resume +200)" "$on_time" "idle: activity that no input made does not end the screensaver"
assert_eq "$(cycle idle +10 refocus exit:139 +1 pause +200)" "$on_time" "idle: nor is fcitx5 greeting the window under a crashed screensaver taken for a user"
assert_eq "$(cycle idle +1 refocus +1 pause +200)" "$on_time" "idle: nor when a window opens as the screensaver starts"
assert_eq "$(cycle idle +10 refocus +3 +200)" "screensaver@150 screensaverStop@161.5 wake@161.5" "idle: input that goes on after that is the user"
assert_eq "$(cycle idle +10 refocus +1 pause +20 input +200)" "screensaver@150 screensaverStop@181 wake@181" "idle: and so is input later"
assert_eq "$(cycle idle +10 input refocus exit:0 +200)" "screensaver@150 screensaverStop@160 wake@160" "idle: a key that closes the screensaver comes before the focus"
for gap in 0.7 0.9; do
  assert_eq "$(cycle idle +10 refocus +$gap refocus +1 pause +200)" "$on_time" "idle: two windows $gap s apart, a splash and its program, are no user either"
done
assert_eq "$(cycle idle +10 refocus +1 refocus +1 refocus +1 refocus +1 pause +200)" "$on_time" "idle: nor are four in a row"
read -ra switching <<<"$(printf 'refocus +1 %.0s' {1..10})"
assert_eq "$(cycle idle +10 "${switching[@]}" +200)" "screensaver@150 screensaverStop@165.5 wake@165.5" "idle: who keeps switching windows is back after a few seconds, not once they stop"
# the accepted limit: one key or click that moves the focus, with nothing after it, looks like fcitx5
assert_eq "$(cycle idle +10 focus +0.1 input +1 pause +200)" "$on_time" "idle: a single input as the focus settles, then nothing, does not count as coming back"
assert_eq "$(cycle idle +10 focus +0.1 input +3 +200)" "screensaver@150 screensaverStop@161.5 wake@161.5" "idle: the same input that goes on does"
# and so do two or three windows switched by key, each before the one before it has settled (1.5 seconds)
key=(focus +0.1 input +1 pause)
assert_eq "$(cycle idle +10 "${key[@]}" +0.3 "${key[@]}" +200)" "$on_time" "idle: two windows switched by key, 1.4 s apart, then nothing, do not count as coming back"
assert_eq "$(cycle idle +10 "${key[@]}" +0.3 "${key[@]}" +0.3 "${key[@]}" +200)" "$on_time" "idle: nor do three"
assert_eq "$(cycle idle +10 "${key[@]}" +0.3 "${key[@]}" +1 input +200)" "screensaver@150 screensaverStop@163.5 wake@163.5" "idle: input after them does, once they have settled"
assert_eq "$(cycle idle +10 input exit:0 +200)" "screensaver@150 screensaverStop@160 wake@160" "idle: a key ends the cycle, and nothing locks"
assert_eq "$(cycle idle +10 input +200)" "screensaver@150 screensaverStop@160 wake@160" "idle: input the screensaver does not see stops it"
assert_eq "$(cycle idle +1 input exit:0 +200)" "screensaver@150 wake@151" "idle: a key in the first seconds does too"
assert_eq "$(cycle idle +1 input +200)" "screensaver@150 screensaverStop@153 wake@153" "idle: and so does input it does not see"
assert_eq "$(cycle idle +1 input +1 pause +200)" "screensaver@150 screensaverStop@153 wake@153" "idle: even a single touch"
assert_eq "$(cycle idle +20 unlock +200)" "screensaver@150 screensaverStop@170 wake@170 rearm@170" "idle: unlocking with a finger ends the cycle, and idling is counted anew"
assert_eq "$(cycle idle +150 unlock)" "screensaver@150 lock@300 rearm@300" "idle: also when the lock ended the cycle, so that it locks again if nobody stays"
assert_eq "$(cycle unlock)" "" "idle: unlocking while the user is there changes nothing"
assert_eq "$(cycle lock:2 idle +1 input +5)" "screensaver@150 screensaverStop@152 wake@152" "idle: a lock due just after the screensaver started spares a user who is back"
assert_eq "$(cycle lock:2 idle +1 resume +5)" "screensaver@150 lock@152" "idle: and comes on time when no input was made"
assert_eq "$(cycle idle +10 inhibit +200)" "screensaver@150 screensaverStop@160 wake@160" "idle: an app that asks not to idle ends the cycle and the screensaver"
assert_eq "$(cycle idle +10 awake +200)" "screensaver@150 wake@160" "idle: stay-awake ends the cycle, and does not pass for input"
assert_eq "$(cycle idle +10 resume exit:139 +20 input +200)" "screensaver@150 screensaverStop@180 wake@180" "idle: after a crash, the user coming back still ends the cycle"

# --- backgrounds: what the desktop shows for the link, run as the panel runs it
# resolve TARGET [BACKGROUND...]: the answer for a link at TARGET and a theme with these
resolve() {
  rm -rf "$d/bg"; mkdir -p "$d/bg/theme"; ln -s "$d/bg/$1" "$d/bg/link"; touch "$d/bg/"{pic.PNG,clip.mp4,"two words.jpg"}; shift
  for b in "$@"; do touch "$d/bg/theme/$b"; done
  node -e '
    const list = require("fs").readFileSync(process.argv[1], "utf8").match(/resolveCommand: (\[[^]*?\n  \])/)
    const currentBackgroundLink = process.argv[2] + "/link", currentThemeBackgrounds = process.argv[2] + "/theme"
    const [command, ...args] = eval(list[1])
    process.stdout.write(require("child_process").execFileSync(command, args, { encoding: "utf8" }).trim())
  ' "$S/plugins/background/Background.qml" "$d/bg" 2>/dev/null | sed "s|^$d/bg/||"
}
assert_eq "$(resolve pic.PNG a.png)|$(resolve 'two words.jpg' a.png)" "pic.PNG|two words.jpg" "background: a link at a picture shows it"
assert_eq "$(resolve gone.png b.gif c.png)" "theme/b.gif" "background: a link at a missing file shows the theme's first"
assert_eq "$(resolve clip.mp4 a.webm b.png)" "theme/b.png" "background: a link at a video too, and no video is the first"
assert_eq "$(resolve clip.mp4 a.webm)" "" "background: with no picture at all there is none"
assert_eq "$(grep -c 'command: root.resolveCommand' "$S/plugins/background/Background.qml")" 2 "background: at the start and when a picture fails to load"

# --- agents panel: what counts as set up
# setup JSON: the panel's own two expressions, with these facts
setup() {
  node -e '
    const text = require("fs").readFileSync(process.argv[1], "utf8")
    const take = name => text.match(new RegExp("readonly property bool " + name + ": ([^]*?)\\n  (?=[a-z])"))[1]
    const f = JSON.parse(process.argv[2]), providers = f.providers || [], anySignedIn = !!f.signedIn
    const usage = { enabledProviders: providers, defaultAgent: f.agent || "" }
    const harnessFor = p => p.harness || "", signedOut = p => !!p.out
    console.log([take("blankSlate"), take("starterAgentReady")].map(e => eval(e)).join(" "))' "$P" "$1"
}
assert_eq "$(setup '{}')" "true false" "agents: nothing set up: the setup screen, no starters"
for a in amp crush omp pi; do assert_eq "$(setup "{\"agent\":\"$a\"}")" "false true" "agents: $a alone, chosen in a terminal, is set up"; done
assert_eq "$(setup '{"signedIn":true}')" "false false" "agents: a sign-in ends the setup"
assert_eq "$(setup '{"providers":[{"harness":"claude"}]}') $(setup '{"providers":[{"harness":"claude","out":true}]}')" "false true false false" "agents: one that is signed in gets the starters, one signed out does not"
# the panel reads the chosen agent from the file alone, which is empty until one is chosen
assert_eq "$(grep -nE 'defaultAgent( =|:)' "$S/plugins/agents/Main.qml" | sed -E 's/^[0-9]+: *//' | LC_ALL=C sort | paste -sd'|')" 'onLoadFailed: root.defaultAgent = ""|onLoaded: root.defaultAgent = text().trim()|property string defaultAgent: ""' "agents: the panel has no default of its own"
assert_eq "$(omarchy_default=$(HOME=$d/none PATH=$d/bin:$D/bin:$PATH omarchy-default-agent); echo "[$omarchy_default]")" "[]" "agents: nor has the command"

# --- agents panel: dragging a line
reorder() { node -p "const r = require(process.argv[1]); $1" "$S/plugins/agents/Reorder.js"; }
assert_eq "$(reorder '[r.dragTargetFor(1, 0, 10, 1, 4), r.dragTargetFor(1, 5, 10, 1, 4), r.dragTargetFor(1, 11, 10, 1, 4), r.dragTargetFor(1, 99, 10, 1, 4), r.dragTargetFor(1, -99, 10, 1, 4)].join(" ")')" "1 1 2 3 0" "agents: a drag moves its line once it has passed most of the next, and stops at the ends"
assert_eq "$(reorder '[r.dragTargetFor(0, 25, 10, 0, 3, [10, 30, 10]), r.dragTargetFor(0, 12, 10, 0, 3, [10, 30, 10]), r.dropOffset(0, 2, 10, [10, 30, 10]), r.dropOffset(2, 0, 10, [10, 30, 10])].join(" ")')" "1 0 40 -40" "agents: lines of different heights are measured by their own"
assert_eq "$(reorder '[0, 1, 2, 3].map(i => r.rowShift(i, 1, 3, 7, 10)).join(" ") + "|" + [0, 1, 2].map(i => r.rowShift(i, 2, 0, -7, 10)).join(" ") + "|" + r.rowShift(1, -1, 2, 7, 10)')" "0 7 -10 -10|10 10 -7|0" "agents: the lines passed step aside"

# --- network panel: the keyboard walk
# walk ROWS... -- START KEYS: the rows visited, U and D being Up and Down
walk() {
  node -e '
    const m = require(process.argv[1]); const [a, b, c, d, e] = process.argv[2]
    const rows = m.cursorRows(a === "1", b === "1", c === "1", d === "1", Number(e))
    let row = process.argv[3] || m.restingRow(rows); const seen = [row]
    for (const key of process.argv[4]) { row = m.stepRow(rows, row, key === "D" ? 1 : -1); seen.push(row) }
    console.log(seen.join(" "))' "$S/plugins/panels/network/Model.js" "$@"
}
# the five digits: Wi-Fi switch, portal, band, band pills, networks
assert_eq "$(walk 11113 header DDDDD)" "header portal bandAuto bandPills wifi wifi" "network: Down visits every row once and stops at the networks"
assert_eq "$(walk 11113 wifi UUUUU)" "wifi bandPills bandAuto portal header header" "network: Up visits them back and stops at the switch"
assert_eq "$(walk 10003 header DU)" "header wifi header" "network: one band, no portal: from the switch to the networks and back, with nothing between"
assert_eq "$(walk 10103 header DDUU)" "header bandAuto wifi bandAuto header" "network: automatic band: the hidden pills are no stop"
assert_eq "$(walk 10000 "" DU)" "header header header" "network: radio off: the cursor stays on the switch"
assert_eq "$(walk 00000 "" DDUU)" "    " "network: wired only: keys move nothing"
assert_eq "$(walk 01000 "" DU)" "portal portal portal" "network: wired behind a portal: the sign-in button"
assert_eq "$(walk 11113 "" "") $(walk 10113 "" "") $(walk 10110 "" "") $(walk 10100 "" "")" "portal wifi bandPills bandAuto" "network: where the cursor rests when the panel opens"
near() { node -e 'const m = require(process.argv[1]); console.log(m.nearestRow(process.argv[2].split(",").filter(Boolean), process.argv[3]))' "$S/plugins/panels/network/Model.js" "$@"; }
assert_eq "$(near header,wifi wifi)" wifi "network: a row that is still there keeps the cursor"
assert_eq "$(near header,bandAuto,wifi bandPills)" bandAuto "network: when the pills fold, the cursor goes to their switch"
assert_eq "$(near header bandAuto)|$(near header wifi)|$(near header,wifi portal)|$(near "" wifi)" "header|header|wifi|" "network: when its row goes, the cursor rests on one that is there"
# the list itself: key ROW INDEX KEYS, on four rows and three networks
list() {
  node -e '
    const m = require(process.argv[1]); let at = { row: process.argv[3], index: Number(process.argv[4]) }; const seen = []
    for (const key of process.argv[5]) { at = m.stepCursor(process.argv[2].split(","), at.row, at.index, 3, key === "D" ? 1 : -1); seen.push(at.row + at.index) }
    console.log(seen.join(" "))' "$S/plugins/panels/network/Model.js" "$@"
}
assert_eq "$(list header,bandAuto,wifi wifi 0 DDDD)" "wifi1 wifi2 wifi2 wifi2" "network: Down steps through the networks and stops at the last"
assert_eq "$(list header,bandAuto,wifi wifi 2 UUUUU)" "wifi1 wifi0 bandAuto0 header0 header0" "network: Up leaves the list from its first network, for the row above"
assert_eq "$(list header,wifi header 2 DU)" "wifi2 wifi1" "network: back in the list, the cursor is where it was"
assert_eq "$(list wifi wifi 0 UD)" "wifi0 wifi1" "network: with nothing above the list, Up stays on the first network"
assert_eq "$(list header,wifi wifi -1 D)" "wifi0" "network: with no network chosen yet, Down takes the first"
# rows that come and go: at ROWS ROW ACTIVE
at() { node -e 'const m = require(process.argv[1]); console.log(m.rowAfterChange(process.argv[2].split(",").filter(Boolean), process.argv[3], process.argv[4] === "shown"))' "$S/plugins/panels/network/Model.js" "$@"; }
assert_eq "$(at header,wifi header hidden)" wifi "network: opened before any network is listed, the cursor waits on the first one, not on the switch"
assert_eq "$(at header,portal,wifi wifi hidden)|$(at header header hidden)|$(at "" header hidden)" "portal|header|" "network: until it shows, it waits where the panel would open it"
assert_eq "$(at header,wifi header shown)|$(at header,wifi portal shown)|$(at header,bandAuto,wifi bandPills shown)" "header|wifi|bandAuto" "network: once it shows, only losing its row moves it"
assert_contains "$(cat "$S/plugins/panels/network/Panel.qml")" "Model.rowAfterChange(cursorRows, cursorRow, cursorActive)" "network: the panel asks at every change of the rows"
# every row and section the panel names is one the model gives
rows=$(node -p 'require(process.argv[1]).cursorRows(true, true, true, true, 1).map(r => r.replace(/^band.*/, "band")).join("\n")' "$S/plugins/panels/network/Model.js" | sort -u)
assert_eq "$(grep -ohE 'focusSection ===? "[a-z]+"' "$S/plugins/panels/network/Panel.qml" | grep -oE '"[a-z]+"' | tr -d '"' | sort -u | paste -sd' ')" "$(paste -sd' ' <<<"$rows")" "network: the panel's sections are the model's"
rm -rf "$d"; finish
