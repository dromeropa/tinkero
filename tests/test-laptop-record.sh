#!/bin/bash
# shellcheck disable=SC2016  # the stubs are written with their variables unexpanded
# tests/laptop/gnome-record and gnome-compare against stubs and a fake home. The tools read only
# $HOME, and every program they ask is a stub here; nothing outside the fake home is written.
source "$(dirname "$0")/lib.sh"
REC=$ROOT/tests/laptop/gnome-record CMP=$ROOT/tests/laptop/gnome-compare
d=$(mktmp); h=$d/home stub=$d/stub data=$d/data
mkdir -p "$h/.local/state" "$stub" "$data"

# --- stubs ------------------------------------------------------------------------------------
mkstub() { printf '#!/bin/bash\n%s\n' "$2" > "$stub/$1"; chmod +x "$stub/$1"; }
mkstub dconf 'cat "$STUB_DATA/dconf"'
mkstub gsettings 'echo "org.gnome.desktop.interface color-scheme '"'default'"'"'
mkstub gio 'echo "Default application for $2: org.gnome.Nautilus.desktop"'
mkstub xdg-mime 'echo firefox.desktop'
mkstub xdg-settings 'echo firefox.desktop'
mkstub xdg-user-dir 'echo "$HOME/$1"'
mkstub xdg-terminal-exec 'echo org.gnome.Ptyxis.desktop'
mkstub systemctl 'case "$*" in
  *show-environment*) printf "PATH=/usr/bin\nXDG_CURRENT_DESKTOP=GNOME\nAPI_KEY=SECRET-CANARY-2\n" ;;
  *list-unit-files*) echo "gdm.service enabled enabled" ;;
  *list-units*) echo "gnome-shell.service loaded active running GNOME Shell" ;;
esac'
mkstub ps 'printf "  4242 /usr/bin/gnome-shell\n  4243 /usr/bin/python3 /opt/x --token SECRET-CANARY-3\n"'
mkstub pgrep '[[ " $* " == *" Hyprland "* && -n ${STUB_HYPR:-} ]] && { echo 99; exit 0; }; exit 1'
for c in pactl wpctl busctl nmcli loginctl getenforce rfkill hostnamectl brightnessctl; do mkstub "$c" "echo $c-stub"; done
mkdir -p "$d/xdg/applications/sub"
printf '[Desktop Entry]\nName=Foo\nNoDisplay=true\nOnlyShowIn=GNOME;\n[Desktop Action x]\nName=Other\n' > "$d/xdg/applications/sub/foo.desktop"
echo "[org/gnome/desktop/interface]
color-scheme='default'" > "$data/dconf"

# run [VAR=VALUE...] -- ARGS: the recorder in a clean GNOME environment, plus VAR=VALUE
run() {
  local -a extra=(); while [[ $1 != -- ]]; do extra+=("$1"); shift; done; shift
  out=$(env -i HOME="$h" USER=tester PATH="$stub:/usr/bin:/bin" XDG_CURRENT_DESKTOP=GNOME \
        STUB_DATA="$data" XDG_DATA_DIRS="$d/xdg" MY_TOKEN=SECRET-CANARY-4 "${extra[@]}" "$REC" "$@" 2>&1) && rc=0 || rc=$?
}
cmp_() { out=$(env -i HOME="$h" PATH="/usr/bin:/bin" "$CMP" "$@" 2>&1) && rc=0 || rc=$?; }
state=$h/.local/state/tinkero-check

# --- refuses outside a fresh GNOME session ------------------------------------------------------
for e in XDG_CURRENT_DESKTOP=Hyprland DCONF_PROFILE=tinkero STUB_HYPR=1; do
  run "$e" -- a
  assert_eq "$rc" 2 "refuses with $e"
  assert_eq "$(wc -l <<<"$out")" 1 "one line with $e"
  assert_no_path "$state" "nothing written with $e"
done

# --- the fake home ------------------------------------------------------------------------------
mkdir -p "$h/.local/share/odd" "$h/Work/inner" "$h/proj/node_modules" "$h/.config/app" \
  "$h/.config/x/.git" "$h/.local/share/p/node_modules" "$h/.claude/projects" "$h/.claude/skills/s1" \
  "$h/.codex" "$h/.local/share/applications"
touch "$h/.local/share/odd/with space" "$h/.local/share/odd/new"$'\n'"line" "$h/Work/inner/file" \
  "$h/proj/node_modules/nm-a" "$h/.config/x/.git/git-a" "$h/.local/share/p/node_modules/nm-b" \
  "$h/.claude/projects/proj-a" "$h/.claude/.credentials.json" "$h/.claude/skills/s1/SKILL.md" \
  "$h/.codex/auth.json" "$h/.local/share/applications/my.desktop"
echo '{}' > "$h/.claude/settings.json"; echo 'model = "x"' > "$h/.codex/config.toml"
ln -s "$h/nowhere" "$h/.local/share/odd/dangling"
echo SECRET-CANARY-1 > "$h/.config/app/token"; echo SECRET-CANARY-1 > "$h/.netrc"
echo 'ls SECRET-CANARY-1' > "$h/.bash_history"
echo secret > "$h/.config/app/locked"; chmod 000 "$h/.config/app/locked"
skips=(.cache .ssh .gnupg .pki .secrets .cert .mozilla .thunderbird .var .docker .npm .nvm .bun .ollama
  .local/share/keyrings .local/share/containers .local/share/libvirt .local/share/Trash
  .local/share/flatpak .config/google-chrome .config/chromium .config/BraveSoftware .config/microsoft-edge)
for s in "${skips[@]}"; do mkdir -p "$h/$s"; echo SECRET-CANARY-1 > "$h/$s/skipped-file"; done
echo keyring > "$h/.local/share/keyrings/login.keyring"
before=$(find "$h" | sort)

# --- one record ---------------------------------------------------------------------------------
run -- a
assert_eq "$rc" 0 "records with status 0 ($out)"
assert_eq "$(stat -c %a "$state/a" 2>/dev/null)" 700 "the record folder is mode 0700"
assert_eq "$(find "$h" -path "$state" -prune -o -print | sort)" "$before" "nothing else under HOME"
f=$state/a/files
assert_eq "$(grep -c 'odd/with space' "$f")" 1 "a name with a space, once"
assert_eq "$(grep -c 'odd/new\\nline' "$f")" 1 "a name with a newline, once and escaped"
assert_eq "$(grep -c '^line' "$f")" 0 "the newline does not split the entry"
assert_eq "$(grep -c 'odd/dangling -> ' "$f")" 1 "a dangling link"
if ((EUID)); then
  assert_eq "$(grep -c 'app/locked UNREADABLE' "$f")" 1 "an unreadable file is marked"
  assert_eq "$(grep -c 'UNREADABLE ./.config/app/locked' "$state/a/config")" 1 "and is not hashed"
else
  ok "# skip unreadable files: root reads everything"; ok "# skip unreadable files: root"
fi
assert_eq "$(grep -c 'skipped-file' "$f")" 0 "nothing inside a skipped folder is listed"
assert_eq "$(grep -cE 'nm-a|nm-b|git-a|proj-a|credentials|auth\.json' "$f")" 0 "node_modules, .git and agents' own files are not listed"
assert_eq "$(grep -cE '\./\.claude/settings\.json$|\./\.codex/config\.toml$|skills/s1/SKILL\.md$' "$f")" 3 "agents' settings and skill names are listed"
assert_eq "$(grep -c '\./Work' "$f")" 1 "a visible folder is listed by name only"
c=$state/a/config
assert_contains "$(cat "$c")" "./.config/app/token" "a .config file is hashed"
assert_eq "$(grep -c skipped-file "$c")" 0 "nothing inside a skipped folder is hashed"
assert_contains "$(cat "$c")" "./.netrc" "a top-level dotfile is hashed"
assert_contains "$(cat "$c")" "./.claude/settings.json" "an agent's settings file is hashed"
assert_contains "$(cat "$c")" "name-only ./.bash_history" "a history file by name only"
assert_eq "$(grep -cE '^[0-9a-f]{64} +\./\.bash_history' "$c")" 0 "a history file is not hashed"
assert_eq "$(grep -rl SECRET-CANARY "$state/a" | wc -l)" 0 "no secret in the record"
assert_contains "$(cat "$state/a/manager")" "API_KEY" "manager keeps the names of other variables"
assert_contains "$(cat "$state/a/manager")" "XDG_CURRENT_DESKTOP=GNOME" "and the values of listed ones"
assert_contains "$(cat "$state/a/procs")" "python3" "procs keeps program names"
assert_contains "$(cat "$state/a/apps")" "sub-foo.desktop | Foo | NoDisplay=true Hidden= OnlyShowIn=GNOME; NotShowIn=" "apps: the keys of [Desktop Entry] only"
lack=; for r in files config dconf gsettings defaults apps units sys-enabled manager env-names procs traces audio keyring machine sessions; do
  [[ -f $state/a/$r ]] || lack+=" $r"
done
assert_eq "$lack" "" "every record is written"

# --- compare ------------------------------------------------------------------------------------
run -- b
cmp_ a b
assert_eq "$rc:$out" "0:" "two records with nothing changed: no output, status 0"
echo "color-scheme='prefer-dark'" >> "$data/dconf"; touch "$h/.config/app/newfile"
run -- c
cmp_ a c
assert_eq "$rc" 1 "a difference: status 1"
assert_contains "$out" "prefer-dark" "names the dconf change"
assert_contains "$out" "app/newfile" "names the new file"
cmp_ --settings a c
assert_eq "$rc" 1 "--settings: status 1"
assert_contains "$out" "prefer-dark" "--settings names the dconf change"
assert_eq "$(grep -c newfile <<<"$out")" 0 "--settings leaves the file out"
cmp_ a missing
assert_eq "$rc" 2 "a missing record: status 2"
for i in 1 2 3 4 5 6 7; do touch "$h/.config/app/many-$i"; done
run -- e
cmp_ c e
assert_contains "$out" "2 more in ./.config/app" "at most five names per folder, then a count"

# --- 20 000 files -------------------------------------------------------------------------------
chmod 600 "$h/.config/app/locked"; rm -rf "$state"
for i in $(seq 1 20); do mkdir -p "$h/.config/many/$i" "$h/.local/share/many/$i"; done
(cd "$h/.config/many" && for i in $(seq 1 20); do (cd "$i" && seq 1 500 | xargs touch); done)
(cd "$h/.local/share/many" && for i in $(seq 1 20); do (cd "$i" && seq 1 500 | xargs touch); done)
t0=$(date +%s)
run -- big
t=$(( $(date +%s) - t0 ))
echo "# 20000 files recorded in ${t}s"
assert_eq "$rc" 0 "20 000 files: status 0"
if ((t < 60)); then ok "20 000 files in under 60 s (${t}s)"; else not_ok "20 000 files in under 60 s" "${t}s"; fi
assert_eq "$(grep -c '/many/' "$state/big/files")" 20040 "every one of them listed"

chmod -R u+rwX "$d"; rm -rf "$d"; finish
