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

if ! command -v node >/dev/null; then ok "skipped: node is not installed"; rm -rf "$d"; finish; exit; fi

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
# every row and section the panel names is one the model gives
rows=$(node -p 'require(process.argv[1]).cursorRows(true, true, true, true, 1).map(r => r.replace(/^band.*/, "band")).join("\n")' "$S/plugins/panels/network/Model.js" | sort -u)
assert_eq "$(grep -ohE 'focusSection ===? "[a-z]+"' "$S/plugins/panels/network/Panel.qml" | grep -oE '"[a-z]+"' | tr -d '"' | sort -u | paste -sd' ')" "$(paste -sd' ' <<<"$rows")" "network: the panel's sections are the model's"
rm -rf "$d"; finish
