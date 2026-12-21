#!/usr/bin/env bash
# A shell that hangs holds the lock screen with it. omarchy-launch-shell pings the shell once it has
# answered, and after three missed pings in a row kills it; the shell it starts again runs without the
# user's plugins, and says so. Sleep does not go ahead on a hung shell without that restart, and
# `omarchy plugin disable` works while nothing answers. Stubs stand for Quickshell, its IPC and the
# rest; `sleep` is short, so the watchdog's five seconds pass at once.
source "$(dirname "$0")/lib.sh"
d=$(mktmp)
# stubs ACTION: the stub shells of this test that are still running, and kill them.
# Read from /proc: the CI image has no pgrep.
stubs() {
  local p c
  for p in /proc/[0-9]*; do
    c=$(tr '\0' ' ' 2>/dev/null < "$p/cmdline") || continue
    [[ $c == *"$d/bin/quickshell "* ]] || continue
    [[ $1 == kill ]] && kill -9 "${p#/proc/}" 2>/dev/null
    echo "${p#/proc/}"
  done
}
trap 'stubs kill >/dev/null; rm -rf "$d"' EXIT
R=$ROOT/desktop/bin D=$ROOT/desktop
export LOG=$d/log Q=$d/answers XDG_RUNTIME_DIR=$d/run HYPRLAND_INSTANCE_SIGNATURE=sig OMARCHY_PATH=$D HOME=$d/home
unset OMARCHY_SESSION_ID
mkdir -p "$d/bin" "$XDG_RUNTIME_DIR" "$HOME/.local/state/omarchy"
echo sig > "$HOME/.local/state/omarchy/background-intro.session-id"   # no startup cover

stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$d/bin/$1"; chmod +x "$d/bin/$1"; }
# shellcheck disable=SC2016  # the stubs expand these when they run
{
stub systemd-cat 'while [[ $1 != -- ]]; do shift; done; shift; exec "$@"'
stub quickshell 'echo "quickshell $*" >> "$LOG"; [[ $* == *startup-cover* ]] || date +%s.%N >> "$(dirname "$LOG")/started"; trap "exit 0" TERM; for _ in {1..1500}; do [[ -e $(dirname "$LOG")/stop ]] && exit 0; /usr/bin/sleep 0.02; done'
stub hyprctl 'exit 0'
stub logger 'echo "logger $*" >> "$LOG"'
stub omarchy-notification-send 'echo "notify $*" >> "$LOG"'
stub omarchy-i18n 'echo "$1"'
stub sleep 'exec /usr/bin/sleep 0.01'
# Each ping takes the next answer: up, no (no answer within the time out), slow (answers late but in
# time), end (answers, and the shell then exits by itself).
stub omarchy-shell '[[ $1 == -q ]] && shift
echo "omarchy-shell $* timeout=${OMARCHY_SHELL_IPC_TIMEOUT:-}" >> "$LOG"
[[ "$1 $2" != "lock lock" || -z ${LOCK_HANGS:-} ]] || exec /usr/bin/sleep 30
[[ "$1 $2" == "shell ping" ]] || exit "${SHELL_RC:-0}"
# FIRST_AT: the first shell answers nothing until that many seconds after it started.
started=$(wc -l < "$(dirname "$LOG")/started")
if [[ -n ${FIRST_AT:-} ]] && { [[ $started == 0 ]] || { [[ $started == 1 ]] &&
   awk -v s="$(head -n1 "$(dirname "$LOG")/started")" -v n="$(date +%s.%N)" -v a="$FIRST_AT" "BEGIN { exit !(n - s < a) }"; }; }; then
  /usr/bin/sleep 0.05; echo "omarchy-shell is not responding" >&2; exit 1
fi
a=$(head -n1 "$Q"); sed -i 1d "$Q"
case $a in
  up) echo ok ;;
  slow) /usr/bin/sleep 0.3; echo ok ;;
  end) echo "answered=$(cat "$XDG_RUNTIME_DIR/omarchy/shell.answered" 2>/dev/null)" >> "$LOG"; touch "$(dirname "$LOG")/stop"; echo ok ;;
  # a suspend that could not lock leaves its flag: while the shell answers (relock), or not (nolock)
  relock) touch "$XDG_RUNTIME_DIR/omarchy/lock-on-answer"; echo ok ;;
  nolock) touch "$XDG_RUNTIME_DIR/omarchy/lock-on-answer"; echo "omarchy-shell is not responding" >&2; exit 1 ;;
  *) echo "omarchy-shell is not responding" >&2; exit 1 ;;
esac'
}
PATH=$d/bin:$R:$PATH

# launch ANSWERS...: run the launcher with these answers to its pings, at most 20 seconds.
launch() {
  printf '%s\n' "$@" > "$Q"; : > "$LOG"; : > "$d/started"; rm -f "$d/stop"; rm -rf "${XDG_RUNTIME_DIR:?}/omarchy"
  timeout 10 bash "$R/omarchy-launch-shell" >/dev/null 2>&1; rc=$?
  touch "$d/stop"
  # Each stub sees the stop before the next launch takes it away, or is killed.
  for _ in {1..100}; do [[ -z $(stubs list) ]] && break; /usr/bin/sleep 0.02; done
  stubs kill >/dev/null
}
# running PID: alive, and not a zombie. In GitHub's container PID 1 (tail -f /dev/null) reaps
# nobody, so a killed orphan stays a zombie for good, and kill -0 says it is there.
running() { local s; s=$(cat "/proc/$1/stat" 2>/dev/null) || return 1; s=${s##*) }; [[ ${s%% *} != Z ]]; }
# gone PID: kill it, and wait at most 3 seconds until it is.
gone() { kill -9 "$1" 2>/dev/null; for _ in {1..150}; do running "$1" || return 0; /usr/bin/sleep 0.02; done; return 1; }
# fails_in_time DESC CMD...: CMD fails within 10 seconds. A hang (timeout's 124) is no failure.
fails_in_time() {
  local desc=$1 rc=0; shift
  timeout 10 "$@" >/dev/null 2>&1 || rc=$?
  if (( rc == 124 )); then not_ok "$desc" "still running after 10 s"
  elif (( rc == 0 )); then not_ok "$desc" "command succeeded"
  else ok "$desc"; fi
}
uptime_ms() { awk '{ printf "%d", $1 * 1000 }' /proc/uptime; }
pings_before_kill() { awk '/stopped answering/ { print n; exit } /shell ping/ { n++ }' "$LOG"; }
shells() { grep -c "^quickshell -n -p $D/shell$" "$LOG"; }
off() { cat "$XDG_RUNTIME_DIR/omarchy/plugins-off" 2>/dev/null | paste -sd' '; }

launch up no no no up up end
assert_eq "$rc" 0 "a hung shell: the launcher goes on"
assert_eq "$(pings_before_kill)" 4 "a hung shell: killed at the third miss in a row, not before"
assert_eq "$(shells)" 2 "a hung shell: and started again"
assert_eq "$(off)" "sig told" "a hung shell: the next one runs without plugins in this session, and has said so"
assert_eq "$(grep -c '^notify ' "$LOG")" 1 "a hung shell: one notification"
assert_contains "$(grep '^notify ' "$LOG")" "shell.pluginsOff" "a hung shell: which says what happened"
assert_eq "$(grep 'shell ping' "$LOG" | grep -vc 'timeout=2s$')" 0 "every ping waits two seconds for its answer"
assert_no_path "$XDG_RUNTIME_DIR/omarchy/shell.pid" "the pid of a shell that is gone is not kept"
launch up up end
a=$(sed -n 's/^answered=//p' "$LOG"); now=$(uptime_ms)
if [[ $a =~ ^[0-9]+$ ]] && (( now - a >= 0 && now - a < 60000 )); then ok "the watchdog keeps when the shell last answered, on the uptime clock"
else not_ok "the watchdog keeps when the shell last answered, on the uptime clock" "answered=$a, uptime $now"; fi
# An NTP step at login must not kill a starting shell: the watchdog counts on the uptime clock only.
w=$(grep -vE '^[[:space:]]*#' "$R/omarchy-launch-shell")
assert_contains "$w" "/proc/uptime" "the watchdog's clock is /proc/uptime"
assert_eq "$(grep -oE 'EPOCHREALTIME|EPOCHSECONDS|date \+%s' <<<"$w" | sort -u | paste -sd,)" "" "and no wall clock"

launch up no no up no no up end
assert_eq "$(pings_before_kill)" "" "one or two misses in a row: not killed"
assert_eq "$(shells):$(off)" "1:" "one or two misses in a row: no restart, plugins on"

launch up slow slow slow slow end
assert_eq "$(pings_before_kill)$(shells)" 1 "a slow shell that answers in time: never killed"

launch no no no no no up no no end
assert_eq "$(pings_before_kill)" "" "misses before the first answer: a shell that is starting is not killed"
n=$(grep -c 'shell ping' "$LOG"); if (( n >= 9 )); then ok "and it is asked until it answers"; else not_ok "and it is asked until it answers" "$n pings"; fi

# A suspend that could not lock, because the shell hung, leaves a flag: the first shell that answers
# locks before anything else, also one that was only slow.
flag=$XDG_RUNTIME_DIR/omarchy/lock-on-answer
order() { grep -oE 'stopped answering|omarchy-shell lock lock|^notify' "$LOG" | paste -sd,; }
launch up nolock no no up up end
assert_eq "$(order)" "stopped answering,omarchy-shell lock lock,notify" "no lock before a suspend: the next shell locks first, then says what happened"
assert_no_path "$flag" "no lock before a suspend: the flag is gone once the lock is asked"
assert_contains "$(grep 'lock lock' "$LOG")" "timeout=2s" "no lock before a suspend: the lock request waits two seconds for its answer"
launch up relock up end
assert_eq "$(order)" "omarchy-shell lock lock" "no lock before a suspend: a shell that answers again locks at once"
assert_no_path "$flag" "and the flag is gone"
SHELL_RC=1 launch up relock up up end
n=$(grep -c 'lock lock' "$LOG"); if (( n >= 2 )); then ok "a lock request that fails: asked again at the next answer"; else not_ok "a lock request that fails: asked again at the next answer" "$n requests"; fi
assert_file "$flag" "a lock request that fails: the flag stays"
LOCK_HANGS=1 launch up relock end
assert_eq "$rc:$(grep -c '^answered=' "$LOG")" 0:1 "a lock request that hangs: the watchdog goes on"
assert_file "$flag" "a lock request that hangs: the flag stays"
assert_eq "$(stubs list | paste -sd' ')" "" "no stub of this test is left running"

# A plugin can hang the shell before it ever answers, at login. That shell gets 45 seconds (here 2).
export OMARCHY_SHELL_FIRST_ANSWER_LIMIT=2
FIRST_AT=99 launch up end
assert_eq "$(grep -c 'stopped answering' "$LOG")" 1 "no first answer in time: killed, once"
assert_contains "$(grep 'stopped answering' "$LOG")" "of its start" "no first answer in time: and the journal says so"
assert_eq "$(shells)" 2 "no first answer in time: started again"
assert_eq "$(off)" "sig told" "no first answer in time: without plugins, and says so"
FIRST_AT=1.5 launch up end
assert_eq "$(grep -c 'stopped answering' "$LOG"):$(shells):$(off)" "0:1:" "a first answer late but in time: never touched"
unset OMARCHY_SHELL_FIRST_ANSWER_LIMIT

# --- omarchy-shell-stop-hung kills only a shell of this desktop
/usr/bin/sleep 30 & other=$!
fails_in_time "stop-hung: a process that is no shell is left alone" omarchy-shell-stop-hung "$other" test
assert_eq "$(running "$other" && echo alive)" alive "stop-hung: it is still alive"
gone "$other"; wait "$other" 2>/dev/null
fails_in_time "stop-hung: nor a pid that is not a number" omarchy-shell-stop-hung "1 2" test

# --- the shell's plugin scan reads the flag: user plugins are not found while it stands for this session
mkdir -p "$d/fp/a" "$d/tp/tink.x"; echo '{}' > "$d/fp/a/manifest.json"; echo '{}' > "$d/tp/tink.x/manifest.json"
python3 - "$D/shell/services/PluginRegistry.qml" > "$d/scan.sh" <<'P'
import json, re, sys
text = open(sys.argv[1]).read()
body = text[text.index('    var script = ""'):text.index("    scanProcess.command")]
print("".join(json.loads(s) for s in re.findall(r'\+ ("(?:[^"\\]|\\.)*")', body)))
P
scan() { timeout 10 bash -c "$(cat "$d/scan.sh")" "$d/fp" "$d/tp" | grep -oE '^===(first|third)party' | sort -u | paste -sd' '; }
rm -rf "$XDG_RUNTIME_DIR/omarchy"; mkdir -p "$XDG_RUNTIME_DIR/omarchy"
assert_eq "$(scan)" "===firstparty ===thirdparty" "scan: without the flag, both"
printf 'sig\nhung\n' > "$XDG_RUNTIME_DIR/omarchy/plugins-off"
assert_eq "$(scan)" "===firstparty" "scan: with it, the built-in parts only"
printf 'another\nhung\n' > "$XDG_RUNTIME_DIR/omarchy/plugins-off"
assert_eq "$(scan)" "===firstparty ===thirdparty" "scan: a flag of another session does not count"

# --- turning a plugin on again lifts the flag first, so the shell finds the plugins again
printf 'sig\ntold\n' > "$XDG_RUNTIME_DIR/omarchy/plugins-off"
stub omarchy-plugin-catalog 'echo "[]"'
stub omarchy-plugin-list 'echo "[{\"id\":\"tink.x\"}]"'
: > "$LOG"; out=$(SHELL_RC=0 timeout 10 omarchy-plugin-enable tink.x 2>&1); rc=$?
assert_no_path "$XDG_RUNTIME_DIR/omarchy/plugins-off" "enable: the flag is gone"
assert_eq "$(grep -oE 'shell (rescanPlugins|enablePlugin)' "$LOG" | paste -sd,)" "shell rescanPlugins,shell enablePlugin" "enable: the shell looks again before it enables"

# --- disable while nothing answers: written where the shell reads it when it starts
mkdir -p "$HOME/.config/omarchy"; rm -f "$HOME/.config/omarchy/shell.json"
out=$(SHELL_RC=1 timeout 10 omarchy-plugin-disable tink.x 2>&1); rc=$?
assert_eq "$rc" 0 "disable without a shell: succeeds"
assert_eq "$(jq -c '.disabledPlugins' "$HOME/.config/omarchy/shell.json" 2>&1)" '["tink.x"]' "disable without a shell: the plugin is in disabledPlugins"
assert_contains "$out" "when the shell starts" "disable without a shell: and says when it counts"
out=$(SHELL_RC=1 timeout 10 omarchy-plugin-disable tink.x 2>&1)
assert_eq "$(jq -c '.disabledPlugins' "$HOME/.config/omarchy/shell.json")" '["tink.x"]' "disable without a shell: twice is once"
stub omarchy-shell 'echo unknown'
fails_in_time "disable: a shell that answers 'unknown' is still believed" omarchy-plugin-disable tink.y

# --- sleep: a shell that answers nothing is restarted before the budget runs out
# shellcheck disable=SC2016  # the stub expands these when it runs
stub omarchy-shell '[[ $1 == -q ]] && shift; echo "omarchy-shell $*" >> "$LOG"; case ${MODE:-} in hung) /usr/bin/sleep 5 ;; locking) [[ $2 == status ]] && echo "{\"requested\":true}" ;; secure) [[ $2 == status ]] && echo "{\"secure\":true}" ;; esac; exit 0'
stub omarchy-hyprland-monitor-clamshell 'exit 0'; stub busctl 'exit 1'
sleep_lock() { # MODE [MS since the shell last answered | unknown]
  rm -rf "$XDG_RUNTIME_DIR/omarchy"; mkdir -p "$XDG_RUNTIME_DIR/omarchy"; rm -f "$d/stop"; : > "$LOG"
  [[ -z ${PRE_FLAG:-} ]] || touch "$flag"
  # Not a job of this shell: started in a new session, its pid read back.
  # shellcheck disable=SC2016  # the inner shell expands these
  qs=$(setsid bash -c '"$1" -n -p "$2" >/dev/null 2>&1 & echo $!' _ "$d/bin/quickshell" "$D/shell")
  if [[ ${2:-} != unknown ]]; then
    echo "$qs" > "$XDG_RUNTIME_DIR/omarchy/shell.pid"
    echo $(( $(uptime_ms) - ${2:-20000} )) > "$XDG_RUNTIME_DIR/omarchy/shell.answered"
  fi
  MODE=$1 timeout 10 omarchy-system-sleep-lock 4500 >/dev/null 2>&1; rc=$?
  alive=$(running "$qs" && echo alive || echo killed)
  gone "$qs" || not_ok "sleep: the stub shell $qs could not be stopped"
}
sleep_lock hung 20000
assert_eq "$alive" killed "sleep: a shell that answers nothing is killed, so that it is started again"
assert_eq "$(off)" "sig hung" "sleep: and comes back without plugins"
assert_contains "$(cat "$LOG")" "stopped answering" "sleep: and the journal says why"
assert_file "$flag" "sleep: and the next shell is asked to lock first"
sleep_lock hung 1000
assert_eq "$alive" alive "sleep: a shell that answered the watchdog a moment ago is slow, not hung: left to lock"
assert_file "$flag" "sleep: it said nothing, so the first shell to answer locks"
sleep_lock locking
assert_eq "$alive" alive "sleep: a shell that answers, but is slow to lock, is not"
assert_no_path "$flag" "sleep: it has the request, so no flag"
sleep_lock hung unknown
assert_eq "$alive:$rc" alive:1 "sleep: a shell that never answered since it started is not either, and the failure is told as before"
assert_file "$flag" "sleep: and the first shell to answer locks"
PRE_FLAG=1 sleep_lock secure
assert_eq "$rc" 0 "sleep: a secure lock"
assert_no_path "$flag" "sleep: takes away a flag of an earlier suspend, since the session is locked now"
assert_eq "$(stubs list | paste -sd' ')" "" "no stub of this test is left running"
finish
