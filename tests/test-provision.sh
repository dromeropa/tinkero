#!/bin/bash
# bin/tinkero-provision against a fixture payload under a temporary HOME, with stub dconf,
# systemctl, git and the notification commands on PATH. No real home directory is touched.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); pay=$("$ROOT/tests/fixtures/make-payload.sh" "$d/payload"); mkdir -p "$d/bin"; export LOG=$d/log
T=$ROOT/bin/tinkero-provision
for s in systemctl omarchy-shell omarchy-notification-send omarchy-notification-wait omarchy-theme-set; do
  # shellcheck disable=SC2016  # the stubs log their own arguments at run time
  printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "$s" > "$d/bin/$s"
done
cat > "$d/bin/dconf" <<'S'
#!/bin/bash
# DCONF_PROFILE is either a literal profile name ("tinkero") or, for the isolated user-db dump,
# a path to a one-line profile file; log the file's content so tests can tell which was used.
p=${DCONF_PROFILE:-}; content=$p; [[ -f $p ]] && content=$(cat -- "$p")
echo "dconf $* profile=$content" >> "$LOG"
case $1 in
  dump)
    # DCONF_AUTHSELECT_LOCK simulates Fedora's authselect locks: a merged/"user"-profile dump
    # would carry org/gnome/login-screen, which the tinkero profile's load then refuses.
    if [[ ${DCONF_AUTHSELECT_LOCK:-} == 1 && $content != user-db:user ]]; then
      printf '[org/gnome]\nk=1\n\n[org/gnome/login-screen]\nlogo=true\n'
    else
      printf '[org/gnome]\nk=1\n'
    fi ;;
  load)
    data=$(cat)
    if [[ $data == *login-screen* ]]; then
      echo "error: The operation attempted to modify one or more non-writable keys" >&2
      exit 1
    fi
    printf '%s' "$data" > "$DCONF_IN" ;;
esac
S
printf '#!/bin/bash\nexit 1\n' > "$d/bin/git"     # no global identity configured
cat > "$d/bin/omarchy-default-agent" <<'S'
#!/bin/bash
printf '%s' "${AGENT:-}"
S
chmod +x "$d/bin"/*
install -m 755 "$ROOT/tests/fixtures/stub-power-bus.sh" "$d/bin/busctl"
# shellcheck disable=SC2016  # the stub reads its variables when it runs
printf '#!/bin/bash\necho "herdr $*" >> "$LOG"\n[[ $2 != uninstall || $3 != "${HERDR_HANGS:-}" ]] || exec sleep 60\n[[ $2 != uninstall || $3 != "${HERDR_FAILS:-}" ]]\n' > "$d/bin/herdr"; chmod +x "$d/bin/herdr"
export PATH=$d/bin:$PATH:$ROOT/desktop/bin DCONF_IN=$d/dconf.in POWER=$d/power XDG_RUNTIME_DIR=$d/run; mkdir -p "$d/run"; echo balanced > "$POWER"
export OMARCHY_PATH=$pay/usr/share/omarchy TINKERO_SHARE=$pay/usr/share/tinkero
export TINKERO_DCONF_PROFILE=$pay/etc/dconf/profile/tinkero TINKERO_UNIT_DIR=$pay/usr/lib/systemd/user
export TINKERO_EUID=1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent
unset HYPRLAND_INSTANCE_SIGNATURE XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME
newhome() { export HOME=$d/home$1; rm -rf "$HOME"; mkdir -p "$HOME"; : > "$LOG"; }
tsv() { grep -v '^#' "$HOME/.local/state/tinkero/seeded.tsv"; }
row() { tsv | awk -F'\t' -v p="$1" '$1 == p { print $2 "\t" $3 "\t" $4 }'; }
sha() { sha256sum "$1" | cut -d' ' -f1; }

# 1. The decision table (design 2E, section 2.3), one row per case; "link" is a symlinked target.
while read -r name src tgt row st want; do
  got=$(TINKERO_PROVISION_SOURCED=1 bash -c 'source "$1"; seed_decide "$2" "$3" "$4" "$5"' bash "$T" "$src" "$tgt" "$row" "$st")
  assert_eq "$got" "$want" "decide: $name"
done <<'TABLE'
new h - - - seed
have h x - - conflict
unchanged h h h seeded current
upstream-changed h2 h h seeded update
user-changed h u h seeded keep-user
both-changed h2 u h seeded moved
user-deleted h - h seeded mark-removed
user-deleted-earlier h - h removed-by-user skip-removed
user-recreated-same h h h removed-by-user current
user-recreated-other h u h removed-by-user keep-user
upstream-removed-unchanged - h h seeded delete
upstream-removed-changed - u h seeded orphan
gone-both - - h seeded drop-row
orphan-readded h u h orphaned keep-user
symlink-new h link - - conflict
symlink-tracked h link h seeded keep-user
symlink-upstream-gone - link h seeded orphan
TABLE

# 2. --plan on an empty home writes nothing and names every file
newhome 1
out=$("$T" --plan)
assert_eq "$(grep -c $'^seed\t' <<<"$out")" 10 "plan: ten files to seed on an empty home"
assert_contains "$out" $'seed\t.config/hypr/bindings.lua' "plan: config files"
if grep -qE '\.local/share/applications|xdg-terminals\.list' <<<"$out"; then not_ok "plan: no launcher and no terminal list, which GNOME would see too"; else ok "plan: no launcher and no terminal list, which GNOME would see too"; fi
assert_contains "$out" $'seed\t.config/some app/Disk Usage.conf' "plan: a file with a space in its name"
assert_contains "$out" $'seed\t.config/omarchy/XCompose' "plan: the compose sequences, in a file only the session reads"
assert_contains "$out" $'seed\t.config/fontconfig/conf.d/60-tinkero.conf' "plan: the pointer to the session's font"
if grep -q chromium <<<"$out"; then not_ok "plan: skip list honoured"; else ok "plan: skip list honoured"; fi
if grep -q -i 'youtube\|hey' <<<"$out"; then not_ok "plan: web-app launchers are not seeded"; else ok "plan: web-app launchers are not seeded"; fi
assert_contains "$out" $'step\tdconf:' "plan: lists the steps"
if grep -qE 'tensaku|mise\.sh' <<<"$out"; then not_ok "plan: no tensaku file and no step for the tools mise installs"; else ok "plan: no tensaku file and no step for the tools mise installs"; fi
assert_eq "$(find "$HOME" -mindepth 1 | wc -l)" 0 "plan: the home is still empty"

# 3. A full run seeds, records, and is idempotent
echo 'echo mine' > "$HOME/.bashrc"
out=$("$T" --yes 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "provision: exit 0"
assert_eq "$(cat "$HOME/.config/hypr/bindings.lua")" "-- tinkero bindings: tmux and herdr" "provision: Tinkero's override wins over upstream's file"
assert_file "$HOME/.config/omarchy/branding/about.txt" "provision: branding seeded"
assert_file "$HOME/.config/some app/Disk Usage.conf" "provision: the file with a space in its name seeded"
assert_no_path "$HOME/.config/chromium" "provision: skip list honoured"
assert_eq "$(sed -n 2p "$HOME/.config/omarchy/XCompose")" '<Multi_key> <space> <n> : ""' "provision: XCompose from upstream's leaf, no identity"
assert_eq "$(tsv | wc -l)" 10 "provision: ten rows recorded"
assert_eq "$(row .config/hypr/hyprland.lua)" "$(sha "$HOME/.config/hypr/hyprland.lua")"$'\t45.0-1\tseeded' "provision: a row is sha256, release, state"
assert_eq "$(row '.config/some app/Disk Usage.conf' | cut -f3)" seeded "provision: the row with a space in its path"
assert_eq "$(grep -c 'tinkero-provision' "$HOME/.bashrc")" 1 "provision: the guarded bashrc line, once"
assert_eq "$(head -n1 "$HOME/.bashrc")" "echo mine" "provision: the user's bashrc content is kept"
assert_eq "$(cat "$HOME/.local/state/tinkero/release")" "45.0-1" "provision: release recorded"
assert_contains "$out" "Note for 45.0" "provision: config notes shown"
assert_eq "$(stat -c %a "$HOME/.config/hypr/hyprland.lua")" 644 "provision: seeded files are 0644"
: > "$LOG"; out2=$("$T" --yes 2>&1)
assert_eq "$(grep -c $'^current\t' <<<"$("$T" --plan)")" 10 "re-run: everything is current"
assert_eq "$(grep -c 'tinkero-provision' "$HOME/.bashrc")" 1 "re-run: the bashrc line is not duplicated"
if grep -q "Note for" <<<"$out2"; then not_ok "re-run: notes are shown once"; else ok "re-run: notes are shown once"; fi

# 4. Never overwrite: a file the user already has is a conflict
newhome 2
mkdir -p "$HOME/.config/hypr"; echo 'mine' > "$HOME/.config/hypr/hyprland.lua"
mkdir -p "$HOME/.config/lazygit"; ln -s /dev/null "$HOME/.config/lazygit/config.yml"
out=$("$T" --yes 2>&1)
assert_eq "$(cat "$HOME/.config/hypr/hyprland.lua")" "mine" "conflict: the user's file is untouched"
assert_contains "$out" "conflict: .config/hypr/hyprland.lua" "conflict: reported"
assert_contains "$out" "diff $OMARCHY_PATH/config/hypr/hyprland.lua $HOME/.config/hypr/hyprland.lua" "conflict: with a diff command"
assert_symlink "$HOME/.config/lazygit/config.yml" /dev/null "conflict: a symlinked target is never written through"
assert_eq "$(tsv | wc -l)" 8 "conflict: neither file is recorded"
assert_contains "$("$T" --plan)" $'conflict\t.config/lazygit/config.yml' "conflict: still reported by --plan"

# 4b. Hyprland writes a stock file of its own where it finds none, and then nothing of Tinkero starts.
# That file is nobody's choice: Tinkero's takes its place, and a copy stays.
stock=$d/stock.lua; printf -- '-- an example\nhl.bind("SUPER + Q")\n' > "$stock"; export TINKERO_HYPR_EXAMPLE=$stock
# The heading is told from the checksum of AUTOGENERATED_PREFIX_LUA in Hyprland 0.57.2's own program, not
# from a text typed here too. Another Hyprland in versions.lock: compare it again.
heading=$(TINKERO_PROVISION_SOURCED=1 bash -c 'source "$1"; printf "%sx" "$hypr_heading"' bash "$T"); heading=${heading%x}
assert_eq "$(sed -n 's/^hyprland=//p' "$ROOT/versions.lock"):$(printf '%s' "$heading" | sha256sum | cut -d' ' -f1)" 0.57.2:5a79731814ee3ebbfc822ce6be719e7fd9eac94e67b8bed1540411f550ac099d "generated: the heading is the one Hyprland writes, byte for byte"
generated() {
  mkdir -p "$HOME/.config/hypr"
  { printf '%s' "$heading"; cat "$stock"; } > "$HOME/.config/hypr/hyprland.lua"
}
newhome 2g; generated; cp "$HOME/.config/hypr/hyprland.lua" "$d/generated"
assert_contains "$("$T" --plan)" $'replace\t.config/hypr/hyprland.lua' "generated: the plan says it is replaced"
out=$("$T" --yes 2>&1)
assert_eq "$(cat "$HOME/.config/hypr/hyprland.lua")" 'require("default.hypr.omarchy")' "generated: Tinkero's file takes its place"
assert_eq "$(cat "$HOME"/.config/hypr/hyprland.lua.bak.[0-9]*)" "$(cat "$d/generated")" "generated: a copy stays"
assert_contains "$out" "replaced: .config/hypr/hyprland.lua" "generated: and it is said"
assert_eq "$(row .config/hypr/hyprland.lua | cut -f3)" seeded "generated: from now on it is Tinkero's file"
rm "$HOME/.config/hypr/hyprland.lua"; "$T" --yes >/dev/null 2>&1; generated; "$T" --yes >/dev/null 2>&1
assert_eq "$(cat "$HOME/.config/hypr/hyprland.lua")" 'require("default.hypr.omarchy")' "generated: also where ours was deleted before"
newhome 2h; generated; echo 'hl.bind("SUPER + X")' >> "$HOME/.config/hypr/hyprland.lua"; cp "$HOME/.config/hypr/hyprland.lua" "$d/edited"; out=$("$T" --yes 2>&1)
assert_eq "$(cat "$HOME/.config/hypr/hyprland.lua")" "$(cat "$d/edited")" "generated, then edited: it is the user's and stays"
assert_contains "$out" "conflict: .config/hypr/hyprland.lua" "generated, then edited: a conflict"
# Also when only the heading was touched, as it asks for.
while IFS='|' read -r what edit; do
  newhome 2l; generated; sed -i "$edit" "$HOME/.config/hypr/hyprland.lua"; cp "$HOME/.config/hypr/hyprland.lua" "$d/edited2"; "$T" --login </dev/null >/dev/null 2>&1
  if cmp -s "$HOME/.config/hypr/hyprland.lua" "$d/edited2"; then ok "generated, then $what: stays"; else not_ok "generated, then $what: stays"; fi
done <<'EDITS'
the line of the warning taken out|/autogenerated = true/d
a comment added in the heading|3a -- my notes
code added on the line of the warning|s/autogenerated = true }) .*/autogenerated = true }) hl.bind("SUPER + X")/
only a space more in the heading|3s/$/ /
EDITS
assert_contains "$out" "does not load Tinkero" "own hyprland.lua: the report says what it means for the session"
assert_contains "$out" "tinkero-provision --reset .config/hypr/hyprland.lua" "own hyprland.lua: and how to get Tinkero's"
newhome 2i; mkdir -p "$HOME/.config/hypr"; printf 'require("default.hypr.omarchy")\n-- mine\n' > "$HOME/.config/hypr/hyprland.lua"; out=$("$T" --yes 2>&1)
if grep -q "does not load Tinkero" <<<"$out"; then not_ok "own hyprland.lua that loads Tinkero: no warning"; else ok "own hyprland.lua that loads Tinkero: no warning"; fi

# 4c. --login, before the compositor: somebody who was never set up is, and everybody else waits for nothing.
newhome 2j; out=$("$T" --login </dev/null 2>&1); rc=$?
assert_eq "$rc:$(cat "$HOME/.config/hypr/hyprland.lua")" '0:require("default.hypr.omarchy")' "login: the first one sets up a new user"
assert_eq "$(cat "$HOME/.local/state/tinkero/release")" "45.0-1" "login: and records the release"
assert_no_path "$HOME/.bashrc" "login: ~/.bashrc is not touched without a yes"
if grep -q "systemctl\|notification" "$LOG"; then not_ok "login: starts no unit and no notice, for there is no session yet"; else ok "login: starts no unit and no notice, for there is no session yet"; fi
: > "$LOG"; out=$("$T" --login </dev/null 2>&1); assert_eq "$?:$out:$(cat "$LOG")" "0::" "login: the next one does nothing"
echo 45.0-0 > "$HOME/.local/state/tinkero/release"; "$T" --login </dev/null >/dev/null 2>&1; assert_eq "$(cat "$HOME/.local/state/tinkero/release")" "45.0-0" "login: an update waits for the session, as before"
generated; "$T" --login </dev/null >/dev/null 2>&1; assert_eq "$(cat "$HOME/.config/hypr/hyprland.lua")" 'require("default.hypr.omarchy")' "login: a generated file is replaced, whatever was set up before"
newhome 2k; "$T" --yes >/dev/null 2>&1; "$T" --remove >/dev/null 2>&1; "$T" --login </dev/null >/dev/null 2>&1; assert_file "$HOME/.config/hypr/hyprland.lua" "login: after --remove it sets up again"
unset TINKERO_HYPR_EXAMPLE

# 4d. Killed halfway, by a power cut or the time limit of --login: what was written is known to be Tinkero's.
mkdir -p "$d/killer"; cat > "$d/killer/mv" <<'S'
#!/bin/bash
/usr/bin/mv "$@" || exit 1
[[ ${*: -1} != "$HOME"/.config/* ]] || { echo x >> "$KILLS"; [[ $(wc -l < "$KILLS") -lt "${KILL_AT:-5}" ]] || kill -9 "$PPID"; }
S
chmod +x "$d/killer/mv"; export KILLS=$d/kills
newhome 2m; : > "$KILLS"; PATH=$d/killer:$PATH "$T" --login </dev/null >/dev/null 2>&1; rc=$?
assert_eq "$rc:$(find "$HOME/.config" -type f | wc -l)" "137:5" "killed: after the fifth file"
if grep -q '^conflict' <<<"$("$T" --plan)"; then not_ok "killed: no file of Tinkero's is taken for the user's" "$("$T" --plan)"; else ok "killed: no file of Tinkero's is taken for the user's"; fi
one=$(find "$HOME/.config" -type f ! -name hyprland.lua | sort | head -1); echo mine >> "$one"
out=$("$T" --login </dev/null 2>&1)
assert_contains "$out" " 1 conflicts, 0 moved defaults, 0 orphaned, 0 removed by you" "killed: the next login goes on, and a file changed meanwhile is the user's"
assert_eq "$(tsv | wc -l)" 9 "killed: and each of Tinkero's has its record"
assert_eq "$(find "$HOME/.local/state/tinkero" -maxdepth 1 -name 'pending*' | wc -l)" 0 "killed: nothing is left pending"
newhome 2n; "$T" --yes >/dev/null 2>&1; echo mine > "$HOME/.config/hypr/bindings.lua"; echo mine > "$HOME/.config/omarchy/XCompose"; printf '4\n4\n4\n4\n' > "$KILLS"
PATH=$d/killer:$PATH "$T" --reset-all >/dev/null 2>&1; assert_eq "$(grep -c '^moved\|^keep-user' <<<"$("$T" --plan)")" 2 "killed in a reset: what was not reset yet is still the user's"
newhome 2o; "$T" --yes >/dev/null 2>&1; echo mine > "$HOME/.config/hypr/bindings.lua"; awk -F'\t' -v OFS='\t' '/bindings.lua/ { $2 = "0ld" } 1' "$HOME/.local/state/tinkero/seeded.tsv" > "$d/t" && cp "$d/t" "$HOME/.local/state/tinkero/seeded.tsv"; printf '4\n4\n4\n4\n' > "$KILLS"
PATH=$d/killer:$PATH "$T" --reset .config/hypr/bindings.lua >/dev/null 2>&1; assert_contains "$("$T" --plan)" $'current\t.config/hypr/bindings.lua' "killed in a reset: the restored file is Tinkero's"

# Killed again before it could save: the files of every run before it are still known, and a file the user
# put where one of them was about to write stays theirs, also in --remove. KILL_AT says after which file.
killed() { : > "$KILLS"; KILL_AT=$1 PATH=$d/killer:$PATH "$T" "${@:2}" </dev/null >/dev/null 2>&1; assert_eq "$?" 137 "killed again: $2 after file $1"; }
conflicts() { "$T" --plan | grep '^conflict' | cut -f2 | paste -sd' '; }
untouched() { find "$HOME/.config" -type f ! -path '*/dconf/*' | wc -l; }
for second in --session '--reset .config/hypr/bindings.lua'; do
  newhome 2p; killed 5 --login; n=$(untouched)
  # shellcheck disable=SC2086  # an option and its path
  killed 1 $second
  assert_eq "$n:$(conflicts)" "5:" "killed again (${second%% *}): no file of the first run is taken for the user's"
  one=$(cd "$HOME" && find .config -type f ! -name hyprland.lua ! -name bindings.lua | sort | head -1); echo mine > "$HOME/$one"
  assert_eq "$(conflicts)" "$one" "killed again (${second%% *}): the user's own file in such a place is"
  "$T" --login </dev/null >/dev/null 2>&1; assert_eq "$(tsv | wc -l):$(conflicts)" "9:$one" "killed again (${second%% *}): the next login records the rest"
  assert_eq "$(find "$HOME/.local/state/tinkero" -maxdepth 1 -name 'pending*' | wc -l)" 0 "killed again (${second%% *}): nothing is left pending"
  "$T" --remove >/dev/null 2>&1; assert_eq "$(untouched):$(cat "$HOME/$one")" "1:mine" "killed again (${second%% *}): --remove takes Tinkero's files and leaves the user's"
done
newhome 2q; killed 5 --login; killed 1 --session; killed 1 --session; "$T" --remove >/dev/null 2>&1; assert_eq "$(untouched)" 0 "killed three times: --remove right after leaves no file"
# Two runs at once: one that saves leaves the note of one that is still going, and clears up after a dead one.
newhome 2s; st=$HOME/.local/state/tinkero; mkdir -p "$st"; sleep 600 & live=$!; sleep 0 & dead=$!; wait "$dead"
for p in $live $dead; do printf '.config/hypr/bindings.lua\tnone\t45.0-1\n' > "$st/pending.$p.aaaaaa.tsv"; done
"$T" --login </dev/null >/dev/null 2>&1; assert_eq "$(basename -a "$st"/pending*)" "pending.$live.aaaaaa.tsv" "two runs: the note of the one that is still going stays, a dead one's goes"
kill "$live"; wait "$live" 2>/dev/null || true
# The record cannot be saved, twice: the first run wrote every file, the second one a default that came since.
cat > "$d/killer/mv" <<'S'
#!/bin/bash
[[ ${*: -1} != */seeded.tsv ]] || exit 1
exec /usr/bin/mv "$@"
S
newhome 2r; PATH=$d/killer:$PATH "$T" --login </dev/null >/dev/null 2>&1; rc=$?
mkdir -p "$OMARCHY_PATH/config/new"; echo new > "$OMARCHY_PATH/config/new/one.conf"
PATH=$d/killer:$PATH "$T" --login </dev/null >/dev/null 2>&1; assert_eq "$rc:$?:$(conflicts)" "1:1:" "the record not saved, twice: no file is taken for the user's"
"$T" --login </dev/null >/dev/null 2>&1; assert_eq "$(tsv | wc -l):$(conflicts)" "11:" "the record not saved, twice: the next run records them all"
rm -r "$OMARCHY_PATH/config/new"

# 4f. One run at a time. Two that overlapped (one by hand during a login) could lose records, and
# leave a seeded.tsv that stopped every later run. A run in its theme step waits there while the file
# WAIT_THEME names is there; HOLD_THEME leaves a program of the step's running in the same way.
# Every wait has a deadline, and a process nobody reaps (PID 1 of a container) counts as gone.
gone() { for _ in {1..100}; do [[ $(ps -o stat= -p "$1" 2>/dev/null) == [^Z]* ]] || return 0; sleep 0.1; done; return 1; }
appear() { for _ in {1..100}; do [[ -s $1 ]] && return 0; sleep 0.1; done; return 1; }
ms() { echo $(((${EPOCHREALTIME/[.,]/} - ${1/[.,]/}) / 1000)); }
w=$d/wait h=$d/hold
newhome 2t; WAIT_THEME=$w "$T" --yes </dev/null >"$d/first" 2>&1 & first=$!
appear "$w"; "$T" --yes </dev/null >"$d/second" 2>&1 & second=$!
sleep 1; assert_eq "$(grep -c '^leaf theme' "$LOG")" 1 "one at a time: a second run waits for the first"
assert_contains "$(cat "$d/second")" "waiting for another tinkero-provision" "one at a time: and says so"
rm -f "$w"; gone "$first"; gone "$second"; wait "$first"; r1=$?; wait "$second"; r2=$?
assert_eq "$r1:$r2:$(grep -o '^leaf [a-z-]*' "$LOG" | paste -sd' ')" "0:0:leaf theme leaf mise-work leaf theme leaf mise-work" "one at a time: and goes on when it is done"
assert_eq "$(tsv | wc -l):$(conflicts)" "10:" "one at a time: no record is lost"
# at login, no longer than the login's own limit, and never for good
limit=$(sed -n 's/.*timeout -k [0-9]* \([0-9]*\) tinkero-provision --login.*/\1/p' "$ROOT/session/uwsm-env.d/20-tinkero")
waits=$(TINKERO_PROVISION_SOURCED=1 bash -c 'source "$1"; echo "$login_wait"' bash "$T")
if [[ -n $limit && -n $waits ]] && ((waits > 0 && waits + 20 <= limit)); then ok "one at a time: a login waits $waits s of its $limit, and has time left to provision"; else not_ok "one at a time: a login waits less than its own limit" "waits '$waits', limit '$limit'"; fi
newhome 2u; WAIT_THEME=$w "$T" --yes </dev/null >/dev/null 2>&1 & first=$!; appear "$w"
began=$EPOCHREALTIME; out=$(TINKERO_PROVISION_WAIT=1 "$T" --login </dev/null 2>&1); rc=$?; took=$(ms "$began")
assert_eq "$rc:$((took < 4000))" "1:1" "one at a time: a login gives up when its time is over"
assert_contains "$out" "gave up waiting for another tinkero-provision" "one at a time: and says so"
rm -f "$w"; gone "$first"; wait "$first"
# a session start that gives up still starts the session's units
newhome 2x; "$T" --yes >/dev/null 2>&1; sed -i 's/^release=1/release=2/' "$TINKERO_SHARE/versions.lock"
WAIT_THEME=$w "$T" --yes </dev/null >/dev/null 2>&1 & first=$!; appear "$w"; : > "$LOG"
out=$(TINKERO_PROVISION_WAIT=1 "$T" --session </dev/null 2>&1); rc=$?
assert_eq "$rc:$(grep -c '^leaf' "$LOG")" "1:0" "one at a time: a session start that gives up provisions nothing"
assert_contains "$(cat "$LOG")" "systemctl --user start omarchy-keep.service" "one at a time: and still starts the session's units"
rm -f "$w"; gone "$first"; wait "$first"; sed -i 's/^release=2/release=1/' "$TINKERO_SHARE/versions.lock"
# the lock of a killed run does not count, nor does a program that a step left running
newhome 2v; WAIT_THEME=$w "$T" --yes </dev/null >/dev/null 2>&1 & first=$!; appear "$w"
kill -9 "$first"; gone "$first"; wait "$first" 2>/dev/null
began=$EPOCHREALTIME; TINKERO_PROVISION_WAIT=5 "$T" --yes </dev/null >/dev/null 2>&1; rc=$?; took=$(ms "$began")
assert_eq "$rc:$((took < 4000))" "0:1" "one at a time: the lock of a killed run does not count, though its step still runs"
rm -f "$w"
newhome 2w; HOLD_THEME=$h "$T" --yes </dev/null >/dev/null 2>&1; appear "$h"
began=$EPOCHREALTIME; TINKERO_PROVISION_WAIT=5 "$T" --yes </dev/null >/dev/null 2>&1; rc=$?; took=$(ms "$began")
assert_eq "$rc:$((took < 4000))" "0:1" "one at a time: a program that a step left running holds no lock"
rm -f "$h"
# what a killed run was writing: --remove takes it too
newhome 2y; "$T" --yes >/dev/null 2>&1; echo half > "$HOME/.config/hypr/bindings.lua.tinkero-tmp"; mkdir -p "$HOME/.config/new"; echo half > "$HOME/.config/new/one.conf.tinkero-tmp"
"$T" --remove >/dev/null 2>&1; rc=$?
assert_eq "$rc:$(find "$HOME" -name '*.tinkero-tmp' | wc -l)" "0:0" "--remove: also takes what a killed run was writing"

# 4e. The help names every mode.
for m in --yes --plan --login --session '--reset PATH' '--reset dconf' --reset-all --remove; do assert_contains "$("$T" --help)" "$m" "help: $m"; done
if grep -q 'Per file\|never overwrite' <<<"$("$T" --help)"; then not_ok "help: and nothing of the notes below"; else ok "help: and nothing of the notes below"; fi

# 5. What GNOME would use too is not offered: the real tree, and no user name in what is
newhome 3
out=$(OMARCHY_PATH=$ROOT/desktop "$T" --plan)
assert_contains "$out" $'seed\t.config/tmux/tmux.conf' "real tree: planned"
for p in .config/git/ .config/wireplumber/ .XCompose .config/fontconfig/fonts.conf .config/gtk-4.0/; do
  if grep -qF $'\t'"$p" <<<"$out"; then not_ok "real tree: nothing under $p"; else ok "real tree: nothing under $p"; fi
done
assert_eq "$(cd "$ROOT/desktop/install/user" && find hardware first-run -type f | sort | paste -sd' ')" "first-run/audio-tuning.sh hardware/fix-nouveau-cursor.sh hardware/vm-no-animations.sh" \
  "real tree: no step changes the sound card or the user's own terminal settings"

# 6. A bump: the three-way decisions on a provisioned home
newhome 4; "$T" --yes >/dev/null 2>&1
echo '-- looknfeel v2' > "$OMARCHY_PATH/config/hypr/looknfeel.lua"          # upstream changed, user did not
echo '-- tinkero bindings v2' > "$TINKERO_SHARE/config/hypr/bindings.lua"    # both changed
echo '-- my bindings' > "$HOME/.config/hypr/bindings.lua"
rm "$HOME/.config/hypr/hyprland.lua"                                        # user deleted
rm "$OMARCHY_PATH/config/lazygit/config.yml"                                        # upstream removed, user unchanged
rm "$OMARCHY_PATH/config/some app/Disk Usage.conf"                           # upstream removed, user changed
echo 'edited' >> "$HOME/.config/some app/Disk Usage.conf"
sed -i 's/^release=1/release=2/' "$TINKERO_SHARE/versions.lock"
plan=$("$T" --plan)
assert_contains "$plan" $'update\t.config/hypr/looknfeel.lua' "bump: unchanged by the user and changed upstream is updated"
assert_contains "$plan" $'moved\t.config/hypr/bindings.lua' "bump: changed by both is a moved default"
assert_contains "$plan" $'mark-removed\t.config/hypr/hyprland.lua' "bump: deleted by the user is marked"
assert_contains "$plan" $'delete\t.config/lazygit/config.yml' "bump: removed upstream and unchanged here is deleted"
assert_contains "$plan" $'orphan\t.config/some app/Disk Usage.conf' "bump: removed upstream and changed here is an orphan"
out=$("$T" --yes 2>&1)
assert_eq "$(cat "$HOME/.config/hypr/looknfeel.lua")" "-- looknfeel v2" "bump: updated"
assert_eq "$(row .config/hypr/looknfeel.lua | cut -f2)" "45.0-2" "bump: the row carries the new release"
assert_eq "$(cat "$HOME/.config/hypr/bindings.lua")" "-- my bindings" "bump: the user's edit is kept"
assert_contains "$out" "moved default: .config/hypr/bindings.lua" "bump: the moved default is reported"
assert_no_path "$HOME/.config/hypr/hyprland.lua" "bump: the deleted file is not reseeded"
assert_eq "$(row .config/hypr/hyprland.lua | cut -f3)" removed-by-user "bump: and its row says so"
assert_no_path "$HOME/.config/lazygit/config.yml" "bump: the upstream-removed file is deleted"
assert_eq "$(row .config/lazygit/config.yml)" "" "bump: and its row is dropped"
assert_eq "$(row '.config/some app/Disk Usage.conf' | cut -f3)" orphaned "bump: the orphan is kept and marked"
"$T" --yes >/dev/null 2>&1
assert_no_path "$HOME/.config/hypr/hyprland.lua" "bump: a further run still does not reseed a removed file"
assert_contains "$("$T" --plan)" $'skip-removed\t.config/hypr/hyprland.lua' "bump: --plan shows it as removed by the user"

# 6b. What an earlier build seeded in GNOME's sight goes, unless the user changed it
newhome 22; "$T" --yes >/dev/null 2>&1; apps=$HOME/.local/share/applications; mkdir -p "$apps"
for f in "$apps/foot.desktop" "$apps/omarchy-agent.desktop" "$HOME/.config/xdg-terminals.list"; do
  echo "seeded" > "$f"; printf '%s\t%s\t45.0-1\tseeded\n' "${f#"$HOME"/}" "$(sha "$f")" >> "$HOME/.local/state/tinkero/seeded.tsv"
done
echo mine >> "$apps/omarchy-agent.desktop"; "$T" --yes >/dev/null 2>&1
assert_no_path "$apps/foot.desktop" "earlier build: its launcher goes"; assert_no_path "$HOME/.config/xdg-terminals.list" "earlier build: and its terminal list"
assert_eq "$(cat "$apps/omarchy-agent.desktop")" $'seeded\nmine' "earlier build: a launcher that the user changed stays"

# 7. --reset and --reset-all
export HOME=$d/home4
"$ROOT/tests/fixtures/make-payload.sh" "$d/payload" >/dev/null   # restore the fixture sources
sed -i 's/^release=1/release=2/' "$TINKERO_SHARE/versions.lock"
"$T" --reset .config/hypr/hyprland.lua >/dev/null
assert_file "$HOME/.config/hypr/hyprland.lua" "reset: a removed file comes back"
assert_eq "$(row .config/hypr/hyprland.lua | cut -f3)" seeded "reset: and its mark is cleared"
out=$("$T" --reset .config/hypr/bindings.lua 2>&1)
assert_eq "$(cat "$HOME/.config/hypr/bindings.lua")" "-- tinkero bindings: tmux and herdr" "reset: the packaged default is restored"
bak=$(find "$HOME/.config/hypr" -name 'bindings.lua.bak.*' | head -n1)
assert_eq "$(cat "${bak:-/dev/null}")" "-- my bindings" "reset: the user's version is backed up with a timestamp"
assert_contains "$out" "backed up .config/hypr/bindings.lua" "reset: the backup is named"
"$T" --reset nope >/dev/null 2>&1 && rc=0 || rc=$?
assert_eq "$rc" 1 "reset: an unknown path fails"
echo x > "$HOME/.config/hypr/looknfeel.lua"; echo y > "$HOME/.config/omarchy/branding/about.txt"
"$T" --reset-all >/dev/null
assert_eq "$(cat "$HOME/.config/hypr/looknfeel.lua")$(cat "$HOME/.config/omarchy/branding/about.txt")" "-- looknfeel v1ASCII mark" "reset-all: every packaged default restored"
assert_eq "$(grep -c $'^current\t' <<<"$("$T" --plan)")" 10 "reset-all: everything current afterwards"
sed -i 's/^release=2/release=1/' "$TINKERO_SHARE/versions.lock"

# 8. Refusals
TINKERO_EUID=0 "$T" --plan >/dev/null 2>&1 && rc=0 || rc=$?
assert_eq "$rc" 1 "refuses to run as root"
newhome 5; "$T" --yes >/dev/null 2>&1
echo 'broken line' >> "$HOME/.local/state/tinkero/seeded.tsv"
out=$("$T" --plan 2>&1) && rc=0 || rc=$?
assert_eq "$rc:$(grep -c 'broken line' "$HOME/.local/state/tinkero/seeded.tsv")" "0:1" "an unreadable seeded.tsv: --plan goes on, and changes nothing"
assert_contains "$out" "seeded.tsv: line 12 is not" "an unreadable seeded.tsv: the line is named"
out=$("$T" --yes 2>&1) && rc=0 || rc=$?
bad=$(find "$HOME/.local/state/tinkero" -name 'seeded.tsv.unreadable.*')
assert_eq "$rc:$(grep -c 'broken line' "$bad" 2>/dev/null)" "0:1" "an unreadable seeded.tsv is set aside, and the run goes on"
assert_contains "$out" "set aside as $(basename "$bad")" "an unreadable seeded.tsv: the message says where it is"
assert_eq "$(tsv | wc -l):$(conflicts)" "10:" "an unreadable seeded.tsv: what could be read of it is kept"
printf '\0\0\1\2 half a\tline' > "$HOME/.local/state/tinkero/seeded.tsv"
out=$("$T" --yes 2>&1) && rc=0 || rc=$?
assert_eq "$rc:$(find "$HOME/.local/state/tinkero" -name 'seeded.tsv.unreadable.*' | wc -l)" "0:2" "a seeded.tsv of nothing readable: set aside too"
assert_eq "$("$T" --yes >/dev/null 2>&1; echo $?)" 0 "and every later run goes on"
# a line that cannot be read may have been a file the user deleted: absent, it is not brought back
newhome 5; "$T" --yes >/dev/null 2>&1
rm "$HOME/.config/hypr/looknfeel.lua"; "$T" --yes >/dev/null 2>&1
s=$HOME/.local/state/tinkero/seeded.tsv
sed -i 's|^\(\.config/hypr/looknfeel\.lua\)\t.*|\1\tcut short|' "$s"
rm "$HOME/.config/hypr/hyprland.lua"; sed -i 's|^\(\.config/hypr/hyprland\.lua\)\t\(.*\)\tseeded$|\1\t\2\tsee|' "$s"
printf '../escape\tx\n/etc/abs\tx\n' >> "$s"
"$T" --yes >/dev/null 2>&1
assert_no_path "$HOME/.config/hypr/looknfeel.lua" "an unreadable line naming a file the user deleted: it is not seeded again"
assert_no_path "$HOME/.config/hypr/hyprland.lua" "an unreadable line naming a seeded file now absent: not seeded either"
assert_eq "$(row .config/hypr/looknfeel.lua | cut -f3):$(row .config/hypr/hyprland.lua | cut -f3)" "removed-by-user:removed-by-user" "an unreadable line: its file is recorded as removed by the user"
assert_eq "$(tsv | grep -c 'escape\|/etc/abs')" 0 "an unreadable line: a path outside the home is not recorded"
"$T" --reset .config/hypr/looknfeel.lua >/dev/null 2>&1
assert_eq "$(cat "$HOME/.config/hypr/looknfeel.lua" 2>/dev/null)" "-- looknfeel v1" "an unreadable line: --reset brings the file back"

# 8b. Robustness (review of plan 2E, Task 3)
# (1) a write failure mid apply_plan does not abort the run or lose already-written rows
newhome 11
mkdir -p "$HOME/.config"; : > "$HOME/.config/some app"
out=$("$T" --yes 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "robustness: a write failure mid-apply exits 1"
assert_eq "$(tsv | wc -l)" 9 "robustness: only the file that could not be written is unrecorded"
assert_eq "$(row .config/hypr/hyprland.lua | cut -f3)" seeded "robustness: an unaffected file is still recorded"
assert_contains "$out" "not complete:" "robustness: reported as not complete"
assert_no_path "$HOME/.local/state/tinkero/release" "robustness: no release file when a file failed to write"
plan=$("$T" --plan)
assert_contains "$plan" $'current\t.config/hypr/hyprland.lua' "robustness: an unaffected file is current"
if grep -q $'conflict\t.config/hypr/hyprland.lua' <<<"$plan"; then not_ok "robustness: the unaffected file is not a conflict"; else ok "robustness: the unaffected file is not a conflict"; fi
rm "$HOME/.config/some app"
out=$("$T" --yes 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "robustness: a further run succeeds once the obstruction is gone"
assert_eq "$(tsv | wc -l)" 10 "robustness: all ten rows recorded once the obstruction is gone"

# (2) a directory at a target path is never written through or deleted
newhome 12
mkdir -p "$HOME/.config/hypr/looknfeel.lua"
"$T" --yes >/dev/null 2>&1 || true
if [[ -d "$HOME/.config/hypr/looknfeel.lua" ]]; then ok "robustness: the directory at a target path is untouched"; else not_ok "robustness: the directory at a target path is untouched"; fi
assert_eq "$(find "$HOME/.config/hypr/looknfeel.lua" -mindepth 1 | wc -l)" 0 "robustness: nothing was written into the directory"
assert_eq "$(tsv | wc -l)" 9 "robustness: the directory's row is not recorded"
plan=$("$T" --plan) && rc2=0 || rc2=$?
assert_eq "$rc2" 0 "robustness: --plan still succeeds with a directory at a target path"
assert_contains "$plan" $'conflict\t.config/hypr/looknfeel.lua' "robustness: the directory is reported as a conflict"
out2=$("$T" --reset .config/hypr/looknfeel.lua 2>&1)
assert_eq "$(find "$HOME/.config/hypr/looknfeel.lua" -mindepth 1 | wc -l)" 0 "robustness: --reset leaves the directory in place"
assert_contains "$out2" "not a regular file" "robustness: --reset explains why"

# (3) --reset-all does not die at the first symlinked target
newhome 13
"$T" --yes >/dev/null 2>&1
rm "$HOME/.config/hypr/hyprland.lua"; ln -s /dev/null "$HOME/.config/hypr/hyprland.lua"
echo x > "$HOME/.config/hypr/looknfeel.lua"
out=$("$T" --reset-all 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "robustness: --reset-all succeeds even with a symlinked target"
assert_symlink "$HOME/.config/hypr/hyprland.lua" /dev/null "robustness: the symlink is left alone by --reset-all"
assert_eq "$(cat "$HOME/.config/hypr/looknfeel.lua")" "-- looknfeel v1" "robustness: other defaults are still restored"
assert_contains "$out" "is a symlink; not touching it" "robustness: the skip is reported"

# (4) a missing .bashrc is created with only the guarded line, no leading blank line
newhome 14
"$T" --yes >/dev/null 2>&1
assert_eq "$(wc -l < "$HOME/.bashrc")" 1 "robustness: a missing .bashrc gets exactly one line"
assert_eq "$(head -c1 "$HOME/.bashrc")" "[" "robustness: no leading blank line in a fresh .bashrc"

# (5) %q quoting is transparent for plain paths (regression for the existing diff-command test)
newhome 15
mkdir -p "$HOME/.config/hypr"; echo mine > "$HOME/.config/hypr/hyprland.lua"
out=$("$T" --yes 2>&1)
assert_contains "$out" "diff $OMARCHY_PATH/config/hypr/hyprland.lua $HOME/.config/hypr/hyprland.lua" "robustness: %q leaves plain paths unquoted in the diff command"

# 9. The upstream leaves run in order, headless outside a session, and one failure does not stop the rest
newhome 6
out=$("$T" --yes 2>&1)
assert_eq "$(grep -o '^leaf [a-z-]*' "$LOG" | paste -sd' ')" "leaf theme leaf mise-work" "steps: skills, theme, mise-work; nothing in-session"
assert_contains "$(cat "$LOG")" "leaf theme headless=1" "steps: the first theme is headless outside a session"
assert_symlink "$HOME/.claude/skills/omarchy" "$OMARCHY_PATH/default/agents/skills/omarchy" "steps: skills linked (claude)"
assert_no_path "$HOME/.hermes" "steps: no folder for an agent Tinkero does not offer"
assert_contains "$(cat "$LOG")" "dconf dump / profile=user-db:user" "dconf: GNOME's user db alone is dumped, through a one-line profile file"
assert_contains "$(cat "$LOG")" "dconf load / profile=tinkero" "dconf: and loaded into the tinkero profile"
assert_eq "$(cat "$DCONF_IN")" $'[org/gnome]\nk=1' "dconf: the dump is what gets loaded"
assert_contains "$out" "step mise-work: ok" "steps: reported"
: > "$LOG"; "$T" --yes >/dev/null 2>&1
assert_eq "$(grep -c '^dconf' "$LOG")" 0 "dconf: seeded once"
assert_contains "$("$T" --plan)" $'step\tdconf: seed ~/.config/dconf/tinkero from the GNOME settings done' "plan: the dconf step shows done"
: > "$LOG"; "$T" --reset dconf >/dev/null 2>&1
assert_eq "$(grep -c '^dconf' "$LOG")" 2 "reset dconf: dumped and loaded again"
: > "$LOG"; out=$(TINKERO_DCONF_PROFILE=$d/no-such-profile "$T" --reset dconf 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 2 "reset dconf: a skipped reset (profile missing) does not exit 0"
assert_contains "$out" "is missing; skipped" "reset dconf: says why it skipped"
assert_eq "$(grep -c '^dconf' "$LOG")" 0 "reset dconf: nothing ran"
: > "$LOG"; out=$(DBUS_SESSION_BUS_ADDRESS='' "$T" --reset dconf 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 2 "reset dconf: a skipped reset (no session bus) does not exit 0 either"
assert_eq "$(grep -c '^dconf' "$LOG")" 0 "reset dconf: nothing ran, again"

# dconf: seeding must not fail on authselect's locked keys (issue #28). A merged/"user"-profile
# dump would carry org/gnome/login-screen, which the tinkero profile's load refuses (the stub
# simulates dconf's real refusal); the fix dumps the user db alone through a one-line profile
# file, so login-screen never appears in the dump and the load succeeds.
newhome 22
out=$(DCONF_AUTHSELECT_LOCK=1 "$T" --yes 2>&1)
assert_contains "$(cat "$LOG")" "dconf dump / profile=user-db:user" "dconf/authselect: the dump uses the isolated user db, not the merged view"
assert_contains "$out" "dconf: seeded the session's settings from GNOME's" "dconf/authselect: seeding succeeds despite the locked login-screen keys"
if grep -q "seeding failed" <<<"$out"; then not_ok "dconf/authselect: the load is not refused"; else ok "dconf/authselect: the load is not refused"; fi
assert_eq "$(cat "$DCONF_IN")" $'[org/gnome]\nk=1' "dconf/authselect: login-screen never reaches the load"

# calling seed_dconf on the left of "||" (as --reset dconf does) turns off errexit for its whole
# body, not just its final status, so a failed backup must stop it explicitly, not rely on set -e
newhome 20
mkdir -p "$HOME/.config/dconf"; : > "$HOME/.config/dconf/tinkero"
mkdir -p "$d/failcp"; printf '#!/bin/bash\nexit 9\n' > "$d/failcp/cp"; chmod +x "$d/failcp/cp"
: > "$LOG"
out=$(TINKERO_PROVISION_SOURCED=1 PATH="$d/failcp:$PATH" bash -c '
  source "$1"; FAILED=(); rc=0
  seed_dconf 1 || rc=$?
  echo "rc=$rc failed=${FAILED[*]:-}"
' bash "$T" 2>&1)
assert_contains "$out" "rc=1 failed=dconf" "reset dconf: a failed backup is reported as a failure, the way --reset dconf calls seed_dconf"
assert_contains "$out" "could not back up" "reset dconf: says why"
assert_eq "$(grep -c '^dconf' "$LOG")" 0 "reset dconf: a failed backup means dump/load never ran, so nothing was overwritten"
newhome 7
out=$(FAIL_THEME=1 "$T" --yes 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "a failing leaf makes the run fail"
assert_contains "$out" "not complete: theme failed" "and names it"
assert_eq "$(grep -o '^leaf [a-z-]*' "$LOG" | paste -sd' ')" "leaf theme leaf mise-work" "but the later leaf still ran"
assert_no_path "$HOME/.local/state/tinkero/release" "and the release is not recorded"
"$T" --yes >/dev/null 2>&1; assert_file "$HOME/.local/state/tinkero/release" "a later run completes and records it"
newhome 10
out=$(env -u DBUS_SESSION_BUS_ADDRESS "$T" --yes 2>&1)
assert_contains "$out" "dconf: no session bus" "dconf: no bus is a skip with the reason, not a failure"
assert_eq "$(grep -c '^dconf' "$LOG")" 0 "dconf: nothing ran without a bus"
assert_file "$HOME/.local/state/tinkero/release" "dconf: a skip does not stop provisioning"
: > "$LOG"; "$T" --session >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "dconf load / profile=tinkero" "dconf: the next session start seeds it"

# 10. --session: provision when stale, in-session steps once, units, notices once
newhome 8
out=$("$T" --session 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "session: a fresh home is provisioned"
assert_contains "$(cat "$LOG")" "leaf theme headless=0" "session: the first theme is applied for real inside the session"
assert_eq "$(grep -c '^leaf hardware' "$LOG")" 2 "session: the hardware fixes run"
assert_eq "$(grep -c '^leaf audio-tuning' "$LOG")" 1 "session: the speaker tuning runs"
assert_contains "$(cat "$LOG")" "systemctl --user start omarchy-keep.service" "session: listed units are started"
assert_contains "$out" "unit missing.service is not installed; skipped" "session: a missing unit is skipped and named"
assert_eq "$(grep -c '^omarchy-notification-send' "$LOG")" 2 "session: the welcome and the agent invitation"
assert_contains "$(cat "$LOG")" "--exec omarchy-shell omarchy.agents open" "session: the invitation opens the agents panel"
assert_eq "$(grep -c '^omarchy-notification-wait' "$LOG")" 1 "session: after waiting for the notification service"
assert_eq "$(grep -c '^omarchy-theme-set' "$LOG")" 0 "session: no second theme application when the first was in-session"
assert_contains "$out" "bashrc: the guarded line is not in" "session: the bashrc line is never appended at session start"
: > "$LOG"; out=$("$T" --session 2>&1)
assert_eq "$(grep -c '^leaf' "$LOG")" 0 "session: current release, no leaves"
assert_contains "$(cat "$LOG")" "systemctl --user start omarchy-keep.service" "session: units are started every time"
assert_eq "$(grep -c '^omarchy-notification-send' "$LOG")" 0 "session: notices are sent once"
: > "$LOG"; "$T" --session --force >/dev/null 2>&1
assert_eq "$(grep -o '^leaf [a-z-]*' "$LOG" | paste -sd' ')" "leaf theme leaf mise-work" "session --force: reprovisions, the once-only steps stay done"
newhome 9; AGENT=claude "$T" --session >/dev/null 2>&1
assert_eq "$(grep -c '^omarchy-notification-send' "$LOG")" 1 "session: no agent invitation when a default agent is set"
export HOME=$d/home6; : > "$LOG"   # provisioned outside a session above
mkdir -p "$HOME/.local/state/omarchy/current"; echo "Tokyo Night" > "$HOME/.local/state/omarchy/current/theme.name"
"$T" --session >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "omarchy-theme-set Tokyo Night" "session: a theme set headless at install is applied once inside the session"
: > "$LOG"; "$T" --session >/dev/null 2>&1
assert_eq "$(grep -c '^omarchy-theme-set' "$LOG")" 0 "session: and only once"
# herdr's opencode plugin, which 45.0 put in and opencode 2.6 cannot load: an upgraded home loses it at login
newhome 53; "$T" --session >/dev/null 2>&1; note=$HOME/.local/state/tinkero/herdr-integrations
printf 'opencode\t%s\nclaude\t%s\n' "$HOME/.config/opencode" "$HOME/.claude" > "$note"
: > "$LOG"; "$T" --session >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "herdr integration uninstall opencode" "session: herdr's opencode integration from 45.0 is taken out at login"
assert_eq "$(cut -f1 "$note")" "claude" "session: and only its note goes"
: > "$LOG"; "$T" --session >/dev/null 2>&1
assert_eq "$(grep -c '^herdr' "$LOG")" 0 "session: the next login does nothing more with herdr"
printf 'opencode\t%s\n' "$HOME/.config/opencode" > "$note"
: > "$LOG"; "$T" --session >/dev/null 2>&1 && rc0=0 || rc0=$?
assert_no_path "$note" "session: with opencode the only note, the notes file goes too"
printf 'opencode\t%s\n' "$HOME/.config/opencode" > "$note"
: > "$LOG"; out=$(HERDR_FAILS=opencode "$T" --session 2>&1) && rc=0 || rc=$?
assert_eq "$rc:$(cut -f1 "$note")" "$rc0:opencode" "session: an uninstall that fails does not change the login's outcome, and the note stays for the next"
assert_contains "$out" "Could not take the herdr integration out of opencode" "session: and it says so"
assert_contains "$(cat "$LOG")" "systemctl --user start omarchy-keep.service" "session: the units still start"
# an uninstall that waits (for herdr's server, for input) holds up neither the units nor the login
s0=$SECONDS; : > "$LOG"; HERDR_HANGS=opencode timeout 40 "$T" --session >/dev/null 2>&1; rc=$?
assert_eq "$(grep -oE 'systemctl --user start omarchy-keep.service|herdr integration uninstall opencode' "$LOG" | paste -sd,)" \
  "systemctl --user start omarchy-keep.service,herdr integration uninstall opencode" "session: the units start before herdr is asked"
if (( rc != 124 && SECONDS - s0 < 30 )); then ok "session: an uninstall that hangs is given up after 10 seconds"; else not_ok "session: an uninstall that hangs is given up after 10 seconds" "rc $rc after $((SECONDS - s0)) s"; fi
assert_eq "$(cut -f1 "$note")" opencode "session: and its note stays for the next login"

# 11. --remove undoes what was written and keeps what the user changed
export HOME=$d/home8; : > "$LOG"
echo 'edited' >> "$HOME/.config/hypr/hyprland.lua"
mkdir -p "$HOME/.config/dconf"; echo db > "$HOME/.config/dconf/tinkero"
mkdir -p "$HOME/.local/bin"; printf '#!/bin/bash\nexec mise x claude -- claude "$@"\n' > "$HOME/.local/bin/claude"
# shellcheck disable=SC2016  # the guarded line is written literally, as tinkero-provision writes it
printf 'echo mine\n%s\n' '[[ ${XDG_SESSION_DESKTOP:-} == Hyprland && -r /usr/share/omarchy/default/bash/rc ]] && source /usr/share/omarchy/default/bash/rc  # tinkero-provision' > "$HOME/.bashrc"
out=$("$T" --remove 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "remove: exit 0"
assert_no_path "$HOME/.config/hypr/bindings.lua" "remove: an unchanged seeded file is deleted"
assert_no_path "$HOME/.config/omarchy/XCompose" "remove: the XCompose file is deleted"
assert_file "$HOME/.config/hypr/hyprland.lua" "remove: a changed file is kept"
assert_contains "$out" "kept (you changed it): .config/hypr/hyprland.lua" "remove: and listed"
assert_no_path "$HOME/.claude/skills/omarchy" "remove: skill links are removed"
assert_eq "$(cat "$HOME/.bashrc")" "echo mine" "remove: only the tagged bashrc line goes"
assert_no_path "$HOME/.config/dconf/tinkero" "remove: the session's dconf database is deleted"
assert_file "$HOME/.local/bin/claude" "remove: mise stubs are kept"
assert_contains "$out" "kept (mise stub, remove by hand if unwanted): .local/bin/claude" "remove: and listed"
assert_contains "$(cat "$LOG")" "systemctl --user stop omarchy-keep.service" "remove: the session units are stopped"
assert_no_path "$HOME/.local/state/tinkero" "remove: the state directory is gone"
assert_contains "$out" "sudo dnf remove tinkero" "remove: says what comes next"

# the user's own data is kept, and said in words; the folders alone are not worth a line
newhome 50; "$T" --yes >/dev/null 2>&1; out=$("$T" --remove 2>&1)
if grep -q 'omarchy, with' <<<"$out"; then not_ok "remove: no data, no word of it" "$out"; else ok "remove: no data, no word of it"; fi
if grep -q mise <<<"$out"; then not_ok "remove: nor of mise without its tools" "$out"; else ok "remove: nor of mise without its tools"; fi
# the agents: where mise puts their commands, the list it keeps of them, and the account commands
newhome 52; "$T" --yes >/dev/null 2>&1; mkdir -p "$HOME/.local/share/mise/shims" "$HOME/.config/mise" "$HOME/.local/state/omarchy/agent-accounts/bin"
echo x > "$HOME/.local/share/mise/shims/claude"; printf '[tools]\nclaude = "latest"\n' > "$HOME/.config/mise/config.toml"; echo x > "$HOME/.local/state/omarchy/agent-accounts/bin/claude"
out=$("$T" --remove 2>&1)
assert_contains "$out" "kept (yours to delete): .local/share/mise, the agents and tools that mise installed, with their commands in its folder shims" "remove: the agents' commands are named where they are"
assert_contains "$out" "kept (yours to delete): .config/mise/config.toml, mise's list of them" "remove: and mise's list"
assert_contains "$(grep -F 'kept (yours to delete): .local/state/omarchy, with' <<<"$out")" "the commands that start an agent as its chosen account" "remove: and the account commands"
assert_file "$HOME/.local/share/mise/shims/claude" "remove: mise's tools stay"; assert_file "$HOME/.config/mise/config.toml" "remove: and its list"
newhome 51; "$T" --yes >/dev/null 2>&1
mkdir -p "$HOME"/.local/state/omarchy/{clipboard-images,notifications,agents/accounts/claude/two,agents/usage} "$HOME"/.config/omarchy/{plugins/alice.counter,backgrounds/nord,themes/mine,defaults}
echo '[]' > "$HOME/.local/state/omarchy/clipboard-history.json"; echo '[]' > "$HOME/.local/state/omarchy/notifications/history.json"; echo k > "$HOME/.local/state/omarchy/agents/accounts/claude/two/.credentials.json"
for f in plugins/alice.counter/a.qml backgrounds/nord/a.png themes/mine/colors.toml defaults/agent; do echo x > "$HOME/.config/omarchy/$f"; done
echo old > "$HOME/.config/hypr/hyprland.lua.bak.1797720566"
mkdir -p "$HOME/.local/state/omarchy/current/theme" "$HOME/.config/btop/themes"; echo x > "$HOME/.local/state/omarchy/current/theme/btop.theme"
echo "-- $HOME/.local/state/omarchy/current/theme" >> "$HOME/.config/hypr/hyprland.lua"; ln -sfn "$HOME/.local/state/omarchy/current/theme/btop.theme" "$HOME/.config/btop/themes/current.theme"
out=$("$T" --remove 2>&1)
said=$(grep -F 'kept (yours to delete): .local/state/omarchy, with' <<<"$out")
for w in "what you copied" "notifications" "sign-ins of the agent accounts you added"; do assert_contains "$said" "$w" "remove: the state folder: $w"; done
if grep -q "token counts" <<<"$said"; then not_ok "remove: what is not there is not named"; else ok "remove: what is not there is not named"; fi
said=$(grep -F 'kept (yours to delete): .config/omarchy, with' <<<"$out")
for w in plugins wallpapers themes "default agent"; do assert_contains "$said" "$w" "remove: the settings folder: $w"; done
assert_contains "$out" "not looked at: the copies Omasnap keeps of your last screenshots; 'Remove' in Tinkero's README says where" "remove: the screenshot program's copies are mentioned"
assert_no_path "$HOME/.config/btop/themes/current.theme" "remove: btop's link goes, also when a kept file names the theme"; assert_contains "$out" "the theme that a file above still names" "remove: which it does"
assert_contains "$out" "kept (a backup, yours to delete): .config/hypr/hyprland.lua.bak.1797720566" "remove: a backup from a reset is named"
assert_file "$HOME/.local/state/omarchy/clipboard-history.json" "remove: the data itself stays"; assert_file "$HOME/.config/omarchy/plugins/alice.counter/a.qml" "remove: and the plugins"

# 11b. Robustness (review of plan 2E, Task 4)
# (1) a theme staged headless before a full in-session provision is still applied for real
newhome 16
mkdir -p "$HOME/.local/state/omarchy/current"; echo "Tokyo Night" > "$HOME/.local/state/omarchy/current/theme.name"
FAIL_MISE_WORK=1 "$T" --yes >/dev/null 2>&1 || true
: > "$LOG"; out=$("$T" --session 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 0 "session: a home whose theme already exists provisions cleanly"
if grep -q 'step theme: failed' <<<"$out"; then not_ok "session: the theme step is not a failure when the theme exists"; else ok "session: the theme step is not a failure when the theme exists"; fi
assert_file "$HOME/.local/state/tinkero/release" "session: and the release is recorded"
assert_contains "$(cat "$LOG")" "omarchy-theme-set Tokyo Night" "in-session theme: staged headless, applied for real even though the session run was a full provision"
assert_file "$HOME/.local/state/tinkero/done/theme-in-session" "in-session theme: the marker is set"
: > "$LOG"; "$T" --session >/dev/null 2>&1
assert_eq "$(grep -c '^omarchy-theme-set' "$LOG")" 0 "in-session theme: and only once"

# (2) step_skills fails explicitly (errexit does not cross run_step's subshell on its own)
newhome 17
mkdir -p "$HOME/.claude"; : > "$HOME/.claude/skills"
out=$("$T" --yes 2>&1) && rc=0 || rc=$?
assert_eq "$rc" 1 "robustness: a step_skills failure fails the run"
assert_contains "$out" "not complete: skills failed" "robustness: and names it"
assert_no_path "$HOME/.local/state/tinkero/release" "robustness: no release recorded"
: > "$LOG"; "$T" --session >/dev/null 2>&1 && rc=0 || rc=$?
assert_eq "$rc" 1 "robustness: session start still fails when skills keeps failing"
assert_contains "$(cat "$LOG")" "systemctl --user start omarchy-keep.service" "robustness: but the units still start"

# (3) dconf is seeded before the in-session steps run
export HOME=$d/home10   # the no-bus home, provisioned then session-started in block 9
rm -f "$HOME/.local/state/tinkero/done/dconf" "$HOME/.local/state/tinkero/done/hardware"
: > "$LOG"; "$T" --session >/dev/null 2>&1
dconf_line=$(grep -n '^dconf load' "$LOG" | head -n1 | cut -d: -f1)
hw_line=$(grep -n '^leaf hardware' "$LOG" | head -n1 | cut -d: -f1)
if [[ -n $dconf_line && -n $hw_line && $dconf_line -lt $hw_line ]]; then
  ok "robustness: dconf is seeded before the in-session steps run"
else
  not_ok "robustness: dconf is seeded before the in-session steps run" "dconf line=$dconf_line hardware line=$hw_line"
fi

# (4) --remove on a symlinked ~/.bashrc keeps the symlink and the real file's mode
newhome 18
"$T" --yes >/dev/null 2>&1
mkdir -p "$HOME/dots"
# shellcheck disable=SC2016  # the guarded line is written literally, as tinkero-provision writes it
printf 'echo mine\n%s\n' '[[ ${XDG_SESSION_DESKTOP:-} == Hyprland && -r /usr/share/omarchy/default/bash/rc ]] && source /usr/share/omarchy/default/bash/rc  # tinkero-provision' > "$HOME/dots/bashrc"
chmod 600 "$HOME/dots/bashrc"
rm -f "$HOME/.bashrc"; ln -s dots/bashrc "$HOME/.bashrc"
"$T" --remove >/dev/null 2>&1
assert_symlink "$HOME/.bashrc" dots/bashrc "robustness: a symlinked bashrc stays a symlink"
assert_eq "$(cat "$HOME/dots/bashrc")" "echo mine" "robustness: and the guarded line is filtered from the real file"
assert_eq "$(stat -c %a "$HOME/dots/bashrc")" 600 "robustness: the real file's mode is preserved"

# (5) --remove lists and keeps an orphaned row whose target still exists
newhome 19
"$T" --yes >/dev/null 2>&1
rm "$OMARCHY_PATH/config/hypr/looknfeel.lua"
echo edited >> "$HOME/.config/hypr/looknfeel.lua"
"$T" --yes >/dev/null 2>&1
out=$("$T" --remove 2>&1)
assert_contains "$out" "kept (you changed it): .config/hypr/looknfeel.lua" "robustness: an orphaned row is listed"
assert_file "$HOME/.config/hypr/looknfeel.lua" "robustness: and kept"

# (6) --remove restores a non-empty ~/.bashrc byte for byte (issue #28 comment): seed_bashrc must
# not leave a blank line behind that --remove's grep -vxF does not know to drop.
newhome 21
printf 'echo mine\n' > "$HOME/.bashrc"
before=$(sha "$HOME/.bashrc")
"$T" --yes >/dev/null 2>&1
assert_eq "$(grep -c 'tinkero-provision' "$HOME/.bashrc")" 1 "robustness: seed_bashrc actually appended the guarded line"
assert_eq "$(grep -c '^$' "$HOME/.bashrc")" 0 "robustness: seed_bashrc appends without a leading blank line"
"$T" --remove >/dev/null 2>&1
assert_eq "$(sha "$HOME/.bashrc")" "$before" "robustness: --remove restores a non-empty .bashrc byte for byte"

# (7) --remove also drops a leading blank line from an old-style seed (one a pre-fix
# tinkero-provision left behind), so an upgraded home still restores byte for byte.
newhome 23
printf 'echo mine\n' > "$HOME/.bashrc"
before=$(sha "$HOME/.bashrc")
# shellcheck disable=SC2016  # the guarded line is written literally, as a pre-fix tinkero-provision wrote it
printf '\n%s\n' '[[ ${XDG_SESSION_DESKTOP:-} == Hyprland && -r /usr/share/omarchy/default/bash/rc ]] && source /usr/share/omarchy/default/bash/rc  # tinkero-provision' >> "$HOME/.bashrc"
"$T" --remove >/dev/null 2>&1
assert_eq "$(sha "$HOME/.bashrc")" "$before" "robustness: --remove also drops a leading blank line from an old-style (pre-fix) seed"

# 12. The glassy look is in gtk.css only during a session
glass() { mkdir -p "$HOME/.local/state/omarchy/toggles/hypr"; : > "$HOME/.local/state/omarchy/toggles/hypr/window-glassy.lua"; }
newhome 30; glass; css=$HOME/.config/gtk-4.0/gtk.css; mkdir -p "${css%/*}"; printf 'window { margin: 0 }' > "$css"; cp "$css" "$d/css"
for n in first second; do "$T" --session >/dev/null 2>&1; assert_eq "$(grep -c 'omarchy-glass begin' "$css")" 1 "glassy, $n session start: the block is there once"; done
assert_contains "$(cat "$css")" "@import url(\"file://$XDG_RUNTIME_DIR/tinkero/glass.css\");" "glassy: and imports a file that only a session has"
newhome 31; "$T" --session >/dev/null 2>&1; assert_no_path "$HOME/.config/gtk-4.0" "not glassy: gtk.css is not made"

# 13. --remove on a home that was used
used() {   # HOME NUMBER: the user's own files, a listing of them, then Tinkero and its choices
  newhome "$1"; mkdir -p "$HOME"/.config/{gtk-4.0,fcitx5/conf} "$HOME/.pi/agent" "$HOME/.claude"
  printf 'window { margin: 0 }' > "$HOME/.config/gtk-4.0/gtk.css"
  printf '[Added Associations]\na/b=x.desktop\n\n[Default Applications]\ntext/html=own.desktop\nimage/png=eog.desktop\n' > "$HOME/.config/hyprland-mimeapps.list"
  printf '# mine\nkitty.desktop\nfoot.desktop\n' > "$HOME/.config/hyprland-xdg-terminals.list"
  printf '{"theme":"own","x":1}\n' > "$HOME/.pi/agent/settings.json"; printf 'Theme=default\n' > "$HOME/.config/fcitx5/conf/classicui.conf"
  printf 'echo mine\n' > "$HOME/.bashrc"
  listing > "$d/before"
}
listing() { (cd "$HOME" && find . \( -type f -exec sha256sum {} + \) -o \( -type l -printf 'link %p %l\n' \) | sort -k2); }
mkdir "$d/real"; ln -s "$ROOT/desktop/bin/omarchy-theme-set" "$d/real/"   # not the stub
real() { PATH=$d/real:$PATH OMARCHY_PATH=$ROOT/desktop HYPRLAND_INSTANCE_SIGNATURE='' "$@" 2>&1; }
for b in foot chromium-browser; do printf '#!/bin/bash\n' > "$d/bin/$b"; chmod +x "$d/bin/$b"; done
used 32
real "$T" --yes > "$d/out" && rc=0 || rc=$?; assert_eq "$rc" 0 "used home: provisioned from the real tree"
assert_file "$HOME/.local/state/omarchy/current/theme/foot.ini" "used home: with a theme"
real "$T" --remove > "$d/out"; assert_eq "$(listing | diff "$d/before" -)" "" "seeded and removed at once: byte for byte as before"
for n in 33 34; do
  used $n; real "$T" --yes >/dev/null; glass
  real omarchy-theme-set-glass; real omarchy-default-browser chromium >/dev/null; real omarchy-default-terminal foot >/dev/null
  mkdir -p "$HOME/.config/omarchy/fontconfig"; echo x > "$HOME/.config/omarchy/fontconfig/60-font.conf"
  real omarchy-agent-integrate-herdr claude; real omarchy-agent-launcher claude; real omarchy-agent-instructions claude pi >/dev/null; real omarchy-powerprofiles-set ac performance >/dev/null
  mkdir -p "$HOME/.config/systemd/user/graphical-session.target.wants"; echo x > "$HOME/.config/systemd/user/omarchy-agent-resume.service"
  ln -s ../omarchy-agent-resume.service "$HOME/.config/systemd/user/graphical-session.target.wants/"
  assert_eq "$(sed -n '/^text.html/p' "$HOME/.config/hyprland-mimeapps.list")|$(grep -v '^#' "$HOME/.config/hyprland-xdg-terminals.list" | head -1)|$(cat "$POWER")" "text/html=chromium-browser.desktop|foot.desktop|performance" "used home $n: the choices are in place"
  if [[ $n == 34 ]]; then echo 'video/mp4=own.desktop' >> "$HOME/.config/hyprland-mimeapps.list"; echo '# later' >> "$HOME/.config/hyprland-xdg-terminals.list"; echo 'be brief' >> "$HOME/.agents/AGENTS.md"; echo 'b { color: red }' >> "$HOME/.config/gtk-4.0/gtk.css"; fi
  : > "$LOG"; real "$T" --remove > "$d/out"; rm -rf "$HOME/.local/state/omarchy"
  assert_contains "$(cat "$LOG")" "herdr integration uninstall claude" "used and removed: herdr's hooks are taken out of the agent"; assert_no_path "$HOME/.local/state/tinkero" "used and removed: nothing is left to do"
  if [[ $n == 33 ]]; then assert_eq "$(listing | diff "$d/before" -)" "" "used and removed: only what was there before is left, byte for byte"; fi
  assert_eq "$(cat "$POWER")" balanced "used and removed: the power profile is the one from before"
done
assert_eq "$(cat "$HOME/.config/hyprland-mimeapps.list")" $'[Added Associations]\na/b=x.desktop\n\n[Default Applications]\ntext/html=own.desktop\nimage/png=eog.desktop\nvideo/mp4=own.desktop' "removed after the user's own edits: the list of apps has their lines, old and new"
assert_eq "$(cat "$HOME/.config/hyprland-xdg-terminals.list")" $'# mine\nkitty.desktop\nfoot.desktop\n# later' "and the list of terminals"
assert_contains "$(cat "$HOME/.claude/CLAUDE.md" 2>&1)" "be brief" "and their instructions for agents, still linked"
assert_contains "$(cat "$HOME/.config/gtk-4.0/gtk.css")" "b { color: red }" "and gtk.css"; if grep -q omarchy-glass "$HOME/.config/gtk-4.0/gtk.css"; then not_ok "without our block"; else ok "without our block"; fi
n=40; for b in 'a\n\n' 'a' '\n' ''; do n=$((n + 1)); newhome $n; printf '%b' "$b" > "$HOME/.bashrc"; listing > "$d/before"; real "$T" --yes >/dev/null; real "$T" --remove >/dev/null
  assert_eq "$(listing | diff "$d/before" -)" "" "seeded and removed: a .bashrc of '$b' is as it was"; done
newhome 45; real "$T" --yes >/dev/null; real "$T" --remove >/dev/null; assert_no_path "$HOME/.bashrc" "seeded and removed: where there was no .bashrc, there is none"
newhome 46; real "$T" --yes >/dev/null; real omarchy-agent-integrate-herdr claude codex; real omarchy-default-terminal foot >/dev/null; rm "$HOME/.config/hyprland-xdg-terminals.list"; mkdir "$HOME/.config/hyprland-xdg-terminals.list"
HERDR_FAILS=codex real "$T" --remove > "$d/out"; assert_eq "$(find "$HOME/.local/state/tinkero" -type f -printf '%f\n' | sort | paste -sd' ')" "herdr-integrations hyprland-xdg-terminals.list.ours" "remove: what could not be taken back keeps its notes, and only that"
assert_contains "$(cat "$d/out")" "run 'tinkero-provision --remove' again" "remove: and it is said"
rmdir "$HOME/.config/hyprland-xdg-terminals.list"; real "$T" --remove > "$d/out"; assert_no_path "$HOME/.local/state/tinkero" "remove: the next try finishes"
old() { mkdir -p "$HOME/.config/fontconfig"; OMARCHY_FONT_HEADLESS=1 real bash -c "fc-list() { echo 'Some & Mono'; }; export -f fc-list; omarchy-font-set 'Some & Mono'" >/dev/null; mv "$HOME/.config/omarchy/fontconfig/60-font.conf" "$HOME/.config/fontconfig/fonts.conf"; }
newhome 47; old; cp "$HOME/.config/fontconfig/fonts.conf" "$d/old.conf"; real "$T" --yes >/dev/null; assert_no_path "$HOME/.config/fontconfig/fonts.conf" "an older build's font file leaves the place where GNOME looks"
assert_eq "$(cmp "$HOME/.config/omarchy/fontconfig/60-font.conf" "$d/old.conf" 2>&1)" "" "and the font stays chosen in Tinkero"
newhome 48; old; real "$T" --remove >/dev/null; assert_no_path "$HOME/.config/fontconfig/fonts.conf" "remove: an older build's font file goes"
newhome 49; old; echo '<!-- mine -->' >> "$HOME/.config/fontconfig/fonts.conf"; real "$T" --yes >/dev/null; real "$T" --remove >/dev/null; assert_contains "$(cat "$HOME/.config/fontconfig/fonts.conf")" "mine" "a font file that the user changed stays"
newhome 35; real "$T" --yes >/dev/null; echo '# mine' >> "$HOME/.config/foot/foot.ini"; mkdir -p "$HOME/.local/state/omarchy/current/theme"; : > "$HOME/.local/state/omarchy/current/theme/foot.ini"
real "$T" --remove >/dev/null; assert_file "$HOME/.local/state/omarchy/current/theme/foot.ini" "remove: a terminal setting that is kept keeps the theme file it names"
newhome 36; mkdir -p "$HOME/.agents/skills/omarchy"; echo own > "$HOME/.agents/skills/omarchy/SKILL.md"; real "$T" --yes >/dev/null
assert_eq "$(find "$HOME/.agents/skills/omarchy" | wc -l)" 2 "skills: a folder of the user's by the same name is left alone"

"$ROOT/tests/fixtures/make-payload.sh" "$d/payload" >/dev/null

# A .bashrc is never lost to a full disk: when the new text cannot be written, the old one stays.
newhome 2m; printf 'echo mine\n' > "$HOME/.bashrc"; "$T" --yes >/dev/null 2>&1; cp "$HOME/.bashrc" "$d/bashrc.before"
mkdir -p "$d/fail"; printf '#!/bin/bash\n[[ "$*" != *line=* ]] && exec /usr/bin/awk "$@"\nexit 2\n' > "$d/fail/awk"; chmod +x "$d/fail/awk"
out=$(PATH=$d/fail:$PATH "$T" --remove 2>&1); rc=$?
assert_eq "$rc:$(cat "$HOME/.bashrc")" "1:$(cat "$d/bashrc.before")" "remove: a .bashrc that cannot be rewritten stays as it is"
assert_contains "$out" "could not take Tinkero's line out of ~/.bashrc" "remove: and it is said"
assert_eq "$(find "$HOME" -maxdepth 1 -name '.bashrc?*' | wc -l)" 0 "remove: no half-written copy is left"
"$T" --remove >/dev/null 2>&1; assert_eq "$?:$(cat "$HOME/.bashrc")" "0:echo mine" "remove: the next try finishes it"
newhome 2n; mkdir "$HOME/dots"; printf 'echo mine' > "$HOME/dots/rc"; chmod 600 "$HOME/dots/rc"; ln -s dots/rc "$HOME/.bashrc"; "$T" --yes >/dev/null 2>&1; "$T" --remove >/dev/null 2>&1
assert_symlink "$HOME/.bashrc" dots/rc "remove: a linked .bashrc stays a link"
assert_eq "$(cat "$HOME/dots/rc"; stat -c %a "$HOME/dots/rc")" "echo mine600" "remove: with its text and its mode"

rm -rf "$d"; finish
