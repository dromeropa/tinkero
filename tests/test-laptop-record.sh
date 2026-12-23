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
mkstub dconf 'echo dconf >> "$STUB_DATA/log"; cat "$STUB_DATA/dconf"'
mkstub gsettings 'cat "$STUB_DATA/gsettings"'
mkstub sudo 'echo "sudo $1" >> "$STUB_DATA/log"
[[ $1 == "${STUB_SUDO_FAIL:-}" ]] && exit 1
[[ $1 == -v ]] && exit 0
exec "$@"'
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
mkstub pgrep 'if [[ " $* " == *" Hyprland "* ]]; then [[ -n ${STUB_HYPR:-} ]] && { echo 99; exit 0; }; exit 1; fi
echo 4242; echo 4243'
for c in pactl wpctl busctl nmcli loginctl getenforce rfkill hostnamectl brightnessctl; do mkstub "$c" "echo $c-stub"; done
mkdir -p "$d/xdg/applications/sub"
printf '[Desktop Entry]\nName=Foo\nNoDisplay=true\nOnlyShowIn=GNOME;\n[Desktop Action x]\nName=Other\n' > "$d/xdg/applications/sub/foo.desktop"
echo "[org/gnome/desktop/interface]
color-scheme='default'
last-save-directory='/home/x/SECRET-CANARY-5'
[system/proxy/http]
authentication-password='SECRET-CANARY-6'" > "$data/dconf"
echo "org.gnome.desktop.interface color-scheme 'default'
org.gnome.system.proxy.http authentication-password 'SECRET-CANARY-7'
org.gnome.desktop.background picture-uri 'file:///home/x/SECRET-CANARY-8.png'" > "$data/gsettings"
# a fake /proc for traces: a value over two lines, and the names it holds
mkdir -p "$d/proc/4242" "$d/proc/4243"; echo gnome-shell > "$d/proc/4242/comm"; echo ptyxis > "$d/proc/4243/comm"
printf 'HYPRLAND_INSTANCE=1\0BASH_FUNC_f%%%%=() {  echo SECRET-CANARY-9\nhypr x=y\n}\0PATH=/usr/bin\0' > "$d/proc/4242/environ"
printf 'PATH=/usr/bin\0' > "$d/proc/4243/environ"
# a fake /etc for --etc
e=$d/etc; mkdir -p "$e/ssh" "$e/NetworkManager/system-connections"
echo SECRET-CANARY-10 > "$e/shadow"; echo SECRET-CANARY-10 > "$e/gshadow-"
echo SECRET-CANARY-10 > "$e/ssh/ssh_host_ed25519_key"; echo SECRET-CANARY-10 > "$e/NetworkManager/system-connections/w.nmconnection"
echo '127.0.0.1 localhost' > "$e/hosts"; ln -s hosts "$e/hosts-link"

# run [VAR=VALUE...] -- ARGS: the recorder in a clean GNOME environment, plus VAR=VALUE
run() {
  local -a extra=(); while [[ $1 != -- ]]; do extra+=("$1"); shift; done; shift
  out=$(env -i HOME="$h" USER=tester PATH="$stub:/usr/bin:/bin" XDG_CURRENT_DESKTOP=GNOME \
        STUB_DATA="$data" XDG_DATA_DIRS="$d/xdg" TINKERO_RECORD_PROC="$d/proc" TINKERO_RECORD_ETC="$e" MY_TOKEN=SECRET-CANARY-4 "${extra[@]}" "$REC" "$@" 2>&1) && rc=0 || rc=$?
}
cmp_() { out=$(env -i HOME="$h" PATH="/usr/bin:/bin" "$CMP" "$@" 2>&1) && rc=0 || rc=$?; }
# as_user CMD...: CMD as a user who is not root (root reads everything), as itself when not root
as_user() {
  if ((EUID)); then "$@"; else
    python3 -c 'import os, sys; os.setgroups([]); os.setgid(65534); os.setuid(65534); os.execvp(sys.argv[1], sys.argv[1:])' "$@"
  fi
}
state=$h/.local/state/tinkero-check

# --- refuses outside a fresh GNOME session ------------------------------------------------------
for v in XDG_CURRENT_DESKTOP=Hyprland DCONF_PROFILE=tinkero STUB_HYPR=1; do
  run "$v" -- a
  assert_eq "$rc" 2 "refuses with $v"
  assert_eq "$(wc -l <<<"$out")" 1 "one line with $v"
  assert_no_path "$state" "nothing written with $v"
done
run STUB_SUDO_FAIL=-v -- a --etc
assert_eq "$((rc != 0))" 1 "--etc: refuses when sudo does"
assert_no_path "$state/a" "and writes no record"

# --- the fake home ------------------------------------------------------------------------------
mkdir -p "$h/.local/share/odd" "$h/Work/inner" "$h/proj/node_modules" "$h/.config/app" \
  "$h/.config/x/.git" "$h/.local/share/p/node_modules" "$h/.claude/projects" "$h/.claude/skills/s1" \
  "$h/.codex" "$h/.local/share/applications" "$h/.config/omarchy" "$h/.config/Electron/Cache" \
  "$h/.config/Electron/Code Cache" "$h/.config/Electron/GPUCache" "$h/.pi/agent/skills/s2" "$h/.pi/agent/sessions" \
  "$h/.qwen/projects/proj-q" "$h/.gemini/config" "$h/.gemini/tmp" "$h/.copilot/session-state" "$h/.cursor/projects" \
  "$h/.config/Code/User" "$h/.grok" "$h/.omp/agent/sessions/--home-u-consulting-acme--" "$h/.minimax/projects/mm-p" \
  "$h/.kimi-code/sessions/km-s" "$h/.cursor/extensions/omarchy-theme/themes" "$h/.cursor/extensions/ms-python.python-1.0"
touch "$h/.local/share/odd/with space" "$h/.local/share/odd/new"$'\n'"line" "$h/Work/inner/file" \
  "$h/proj/node_modules/nm-a" "$h/.config/x/.git/git-a" "$h/.local/share/p/node_modules/nm-b" \
  "$h/.claude/projects/proj-a" "$h/.claude/.credentials.json" "$h/.claude/skills/s1/SKILL.md" \
  "$h/.codex/auth.json" "$h/.local/share/applications/my.desktop" "$h/.config/Electron/Cache/c1" \
  "$h/.config/Electron/Code Cache/c2" "$h/.config/Electron/GPUCache/c3" "$h/.config/Electron/prefs"
echo '{}' > "$h/.claude/settings.json"; echo 'model = "x"' > "$h/.codex/config.toml"
echo '{}' > "$h/.pi/agent/settings.json"; touch "$h/.pi/agent/skills/s2/SKILL.md" "$h/.pi/agent/sessions/sess-p" \
  "$h/.qwen/projects/proj-q/chat-q" "$h/.qwen/AGENTS.md" "$h/.gemini/config/AGENTS.md" "$h/.gemini/tmp/tmp-g" \
  "$h/.copilot/copilot-instructions.md" "$h/.copilot/session-state/st-c" "$h/.cursor/projects/cur-p" "$h/.claude/CLAUDE.md"
echo '{"workbench.colorTheme": "A"}' > "$h/.config/Code/User/settings.json"
touch "$h/.minimax/AGENTS.md" "$h/.omp/agent/AGENTS.md" "$h/.cursor/extensions/ms-python.python-1.0/package.json"
echo '[]' > "$h/.cursor/extensions/extensions.json"; echo '{}' > "$h/.cursor/extensions/omarchy-theme/package.json"
echo '{}' > "$h/.cursor/extensions/omarchy-theme/themes/omarchy-color-theme.json"
ln -s "$h/nowhere" "$h/.local/share/odd/dangling"
echo SECRET-CANARY-1 > "$h/.config/app/token"; echo SECRET-CANARY-1 > "$h/.netrc"
echo 'ls SECRET-CANARY-1' > "$h/.bash_history"
skips=(.cache .ssh .gnupg .pki .secrets .cert .mozilla .thunderbird .var .docker .npm .nvm .bun .ollama
  .local/share/keyrings .local/share/containers .local/share/libvirt .local/share/Trash
  .local/share/flatpak .config/google-chrome .config/chromium .config/BraveSoftware .config/microsoft-edge
  .password-store .kube .aws .azure .config/gcloud .m2 .local/share/remmina)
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
assert_eq "$(grep -c 'skipped-file' "$f")" 0 "nothing inside a skipped folder is listed"
assert_eq "$(grep -cE 'nm-a|nm-b|git-a|proj-a|credentials|auth\.json' "$f")" 0 "node_modules, .git and agents' own files are not listed"
assert_eq "$(grep -cE '\./\.claude/settings\.json$|\./\.codex/config\.toml$|skills/s1/SKILL\.md$' "$f")" 3 "agents' settings and skill names are listed"
assert_eq "$(grep -c '\./Work' "$f")" 1 "a visible folder is listed by name only"
assert_eq "$(grep -cE 'sess-p|proj-q|chat-q|tmp-g|st-c|cur-p|projects|consulting|mm-p|km-s|sessions|ms-python' "$f")" 0 "the other agents' folders keep their own names out"
for n in .minimax/AGENTS.md .omp/agent/AGENTS.md .cursor/extensions/omarchy-theme/themes/omarchy-color-theme.json .pi/agent/settings.json .pi/agent/skills/s2/SKILL.md .qwen/AGENTS.md .gemini/config/AGENTS.md .copilot/copilot-instructions.md .claude/CLAUDE.md; do
  assert_eq "$(grep -c " \./$n$" "$f")" 1 "agents: $n is listed"
done
for n in .cursor/extensions/extensions.json .cursor/extensions/omarchy-theme/package.json .cursor/extensions/omarchy-theme/themes/omarchy-color-theme.json .pi/agent/settings.json .gemini/config/AGENTS.md .claude/CLAUDE.md .copilot/copilot-instructions.md; do
  assert_eq "$(grep -cE "^[0-9a-f]{64} \./$n$" "$state/a/config")" 1 "agents: $n is hashed"
done
c=$state/a/config
assert_contains "$(cat "$c")" "./.config/app/token" "a .config file is hashed"
assert_eq "$(grep -c skipped-file "$c")" 0 "nothing inside a skipped folder is hashed"
assert_eq "$(grep -cE 'Electron/(Cache|Code Cache|GPUCache)/' "$c"):$(grep -cE 'Electron/(Cache|Code Cache|GPUCache)/' "$f")" 0:3 "Electron caches: listed, not hashed"
assert_contains "$(cat "$c")" "./.config/Electron/prefs" "the rest of an Electron folder is hashed"
assert_contains "$(cat "$c")" "./.netrc" "a top-level dotfile is hashed"
assert_contains "$(cat "$c")" "./.claude/settings.json" "an agent's settings file is hashed"
assert_contains "$(cat "$c")" "name-only ./.bash_history" "a history file by name only"
assert_eq "$(grep -cE '^[0-9a-f]{64} +\./\.bash_history' "$c")" 0 "a history file is not hashed"
assert_eq "$(grep -rl SECRET-CANARY "$state/a" | wc -l)" 0 "no secret in the record"
assert_contains "$(cat "$state/a/manager")" "API_KEY" "manager keeps the names of other variables"
assert_contains "$(cat "$state/a/manager")" "XDG_CURRENT_DESKTOP=GNOME" "and the values of listed ones"
assert_contains "$(cat "$state/a/procs")" "python3" "procs keeps program names"
assert_eq "$(grep -cE "^last-save-directory=sha256:[0-9a-f]{64}$|^authentication-password=sha256:[0-9a-f]{64}$" "$state/a/dconf")" 2 "dconf: the values of path and password keys are hashed"
assert_contains "$(cat "$state/a/dconf")" "color-scheme='default'" "dconf: other values are kept"
assert_eq "$(grep -cE " (authentication-password|picture-uri) sha256:[0-9a-f]{64}$" "$state/a/gsettings")" 2 "gsettings: the values of password and uri keys are hashed"
assert_eq "$(cat "$state/a/traces")" "gnome-shell: BASH_FUNC_f%%
gnome-shell: HYPRLAND_INSTANCE" "traces: program and variable names only, a value over lines included"
assert_contains "$(cat "$state/a/apps")" "sub-foo.desktop | Foo | NoDisplay=true Hidden= OnlyShowIn=GNOME; NotShowIn=" "apps: the keys of [Desktop Entry] only"
lack=; for r in files config dconf gsettings defaults apps units sys-enabled manager env-names procs traces audio keyring machine sessions; do
  [[ -f $state/a/$r ]] || lack+=" $r"
done
assert_eq "$lack" "" "every record is written"
sum=$(find "$state/a" -type f -exec sha256sum {} + | sort)
run -- a
assert_eq "$rc" 2 "an existing record is refused"
assert_eq "$(wc -l <<<"$out")" 1 "with one line"
assert_eq "$(find "$state/a" -type f -exec sha256sum {} + | sort)" "$sum" "and left as it was"

# --- compare ------------------------------------------------------------------------------------
run -- b
cmp_ a b
assert_eq "$rc:$out" "0:" "two records with nothing changed: no output, status 0"
echo "color-scheme='prefer-dark'" >> "$data/dconf"; touch "$h/.config/omarchy/newfile" "$h/.config/app/newfile"
# what Tinkero's own commands write outside its folders: a theme in VS Code, an agent's
# instructions, an icon
echo '{"workbench.colorTheme": "B"}' > "$h/.config/Code/User/settings.json"; echo x > "$h/.grok/AGENTS.md"
mkdir -p "$h/.local/share/icons/hicolor/48x48/apps"; touch "$h/.local/share/icons/hicolor/48x48/apps/tui.png"
mkdir "$h/AcmeClient-contract"; echo x > "$h/.kimi-code/AGENTS.md"
run -- c
cmp_ a c
assert_eq "$rc" 1 "a difference: status 1"
assert_contains "$out" "prefer-dark" "names the dconf change"
assert_contains "$out" "omarchy/newfile" "names a new file of Tinkero's"
assert_eq "$(grep -c app/newfile <<<"$out")" 0 "but not another new file"
assert_contains "$out" "./.config/app: 1 changed name, not Tinkero's" "which it counts by its program's folder"
assert_contains "$(sed -n '/^## config/,/^## /p' <<<"$out")" ".config/Code/User/settings.json" "names VS Code's settings"
assert_contains "$out" "./.grok/AGENTS.md" "names an agent's instructions"
assert_contains "$out" "icons/hicolor/48x48/apps/tui.png" "names a new icon"
assert_contains "$out" "./.kimi-code/AGENTS.md" "names kimi-code's instructions"
assert_eq "$(grep -c AcmeClient <<<"$out")" 0 "never names a visible entry of the home"
assert_contains "$out" "./(visible): 1 changed name, not Tinkero's" "but counts it"
cmp_ --settings a c
assert_eq "$rc" 1 "--settings: status 1"
assert_contains "$out" "prefer-dark" "--settings names the dconf change"
assert_eq "$(grep -c newfile <<<"$out")" 0 "--settings leaves the file out"
cmp_ a missing
assert_eq "$rc" 2 "a missing record: status 2"
for i in 1 2 3 4 5 6 7; do echo x > "$h/.config/omarchy/many-$i"; done
run -- e
for i in 1 2 3 4 5 6 7; do echo y > "$h/.config/omarchy/many-$i"; done
run -- f
cmp_ e f
blk=$(sed -n '/^## config/,/^## /p' <<<"$out")
assert_eq "$(grep -c '^< .*many-' <<<"$blk"):$(grep -c '^> .*many-' <<<"$blk")" 5:5 "five changed names per folder, each with both lines"
assert_contains "$blk" "2 more in ./.config/omarchy" "then a count"

# --- --etc --------------------------------------------------------------------------------------
: > "$data/log"
run -- g --etc
assert_eq "$rc" 0 "--etc: status 0 ($out)"
x=$state/g/etc
for n in shadow gshadow- ssh/ssh_host_ed25519_key NetworkManager/system-connections/w.nmconnection; do
  assert_eq "$(grep -c "^name-only $e/$n$" "$x")" 1 "--etc: $n by name only"
done
assert_eq "$(grep -cE "^[0-9a-f]{64} $e/hosts$" "$x")" 1 "--etc: other files hashed"
assert_contains "$(cat "$x")" "l $e/hosts-link -> hosts" "--etc: links with their target"
assert_eq "$(grep -rl SECRET-CANARY "$state/g" | wc -l)" 0 "--etc: no secret in the record"
assert_file "$state/g/sys-units" "--etc: sys-units"
assert_eq "$(head -1 "$data/log")" "sudo -v" "--etc: sudo is asked first"
lx=$(grep -n 'sudo xargs' "$data/log" | cut -d: -f1); ld=$(grep -n '^dconf' "$data/log" | cut -d: -f1)
assert_eq "$(( ${lx:-99} < ${ld:-0} ))" 1 "and /etc is read before the home"
run STUB_SUDO_FAIL=xargs -- g2 --etc
assert_eq "$((rc != 0))" 1 "--etc: a failed hashing fails the run"
assert_eq "$(wc -l <<<"$out")" 1 "with one line"
assert_no_path "$state/g2" "and keeps no record"
assert_eq "$(find "$state" -maxdepth 1 -name '.*' | wc -l)" 0 "and no half-written one"

# --- unreadable entries, as a user who is not root ------------------------------------------------
u=$d/uhome; mkdir -p "$d/tools" "$u/.config/app" "$u/.local/state" "$u/locked" "$u/.hidden-locked" "$u/.claude/locked-proj"
cp "$REC" "$CMP" "$ROOT/tests/laptop/noise" "$d/tools/"
echo secret > "$u/.config/app/locked"; chmod 000 "$u/.config/app/locked" "$u/locked" "$u/.hidden-locked" "$u/.claude/locked-proj"
((EUID)) || { chown -R 65534:65534 "$u"; chmod 755 "$d"; }
urun() { out=$(as_user env -i HOME="$u" USER=tester PATH="$stub:/usr/bin:/bin" XDG_CURRENT_DESKTOP=GNOME \
        STUB_DATA="$data" XDG_DATA_DIRS="$d/xdg" TINKERO_RECORD_PROC="$d/proc" "$@" 2>&1) && rc=0 || rc=$?; }
: > "$data/log"; chmod 666 "$data/log"
urun "$d/tools/gnome-record" u1
us=$u/.local/state/tinkero-check
assert_eq "$rc" 0 "unreadable folders and files: status 0 ($out)"
assert_eq "$(grep -c '^f 0 ./.config/app/locked UNREADABLE$' "$us/u1/files" 2>/dev/null)" 1 "an unreadable file is marked"
assert_eq "$(grep -c '^d 0 ./locked UNREADABLE$' "$us/u1/files" 2>/dev/null)" 1 "an unreadable visible folder is marked"
assert_eq "$(grep -c '^d 0 ./.hidden-locked UNREADABLE$' "$us/u1/files" 2>/dev/null)" 1 "an unreadable hidden folder is marked"
assert_eq "$(grep -c 'locked-proj' "$us/u1/files" 2>/dev/null)" 0 "an unreadable folder of an agent's is not listed"
assert_eq "$(grep -c '^UNREADABLE ./.config/app/locked$' "$us/u1/config" 2>/dev/null)" 1 "an unreadable file is not hashed"
lack=; for r in files config dconf gsettings defaults apps units sys-enabled manager env-names procs traces audio keyring machine sessions; do
  [[ -f $us/u1/$r ]] || lack+=" $r"
done
assert_eq "$lack" "" "every record is written"
urun "$d/tools/gnome-record" u2
chmod 000 "$us/u2/dconf"
urun "$d/tools/gnome-compare" u1 u2
assert_eq "$rc" 2 "a record that cannot be read: status 2"

# --- 20 000 files -------------------------------------------------------------------------------
rm -rf "$state"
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
