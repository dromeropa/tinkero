#!/bin/bash
# The agent accounts: omarchy-agent-account-*, in a scratch home, with stubs in the place of the
# agents that write the files the real ones write. Every sign-in here is invented and holds the word
# TkSecret, which the tests look for where it must not be. PATH holds only stubs and wrappers around
# the tools needed, and each wrapper writes down its arguments.
# Cases marked "(as it was)" passed before stage 4 and describe what was there.
source "$(dirname "$0")/lib.sh"
umask 022
d=$(mktmp); trap 'rm -rf "$d"' EXIT
# An account is a dozen programs, so each agent has its part, and the parts run side by side.
if [[ -z ${PART:-} ]]; then
  for part in claude codex grok rest; do { PART=$part bash "$0" > "$d/$part" 2>&1 || echo "not ok 0 - the part '$part' failed" >> "$d/$part"; } & done; wait
  cat "$d/claude" "$d/codex" "$d/grok" "$d/rest" | grep -v '^1\.\.' | awk '/^(not )?ok / { n++; sub(/ok [0-9]+/, "ok " n) } { print } /^not ok / { bad = 1 } END { print "1.." n; exit bad }'
  exit
fi
agents=$PART; [[ $PART != rest ]] || agents=''
R=$ROOT/desktop/bin; export D=$d ARGS=$d/args NOTES=$d/notes OUTS=$d/outs
mkdir -p "$d/bin" "$d/tools"; : > "$ARGS"; : > "$NOTES"; : > "$OUTS"
for t in awk basename bash cat chmod chrt column cp cut date dirname env find flock grep head install ionice jq ln ls mkdir mkfifo mktemp mv paste python3 readlink sed setsid sleep sort stat tail tee timeout touch tr uname uniq wc xargs; do
  real=$(type -P "$t") || continue
  # shellcheck disable=SC2016  # the wrappers and stubs expand these when they run
  printf '#!/bin/bash\n{ printf "%%s " %s "$@"; echo; } >> "$ARGS"\nexec %s "$@"\n' "$t" "$real" > "$d/tools/$t"
done
ln -s "$(type -P rm)" "$d/tools/rm"
for s in omarchy-shell omarchy-notification-send omarchy-launch-browser omarchy-agent-usage-update herdr xdg-open mise; do
  # shellcheck disable=SC2016
  printf '#!/bin/bash\necho "%s $*" | tee -a "$ARGS" >> "$NOTES"\n[[ %s != mise ]] || [[ $1 == which ]]\n' "$s" "$s" > "$d/bin/$s"
done
# The keyring that GNOME shares: one entry a line, its attributes and its secret.
cat > "$d/bin/secret-tool" <<'S'
#!/bin/bash
echo "secret-tool $*" >> "$ARGS"
[[ -z ${KEYRING_FAILS:-} ]] || { echo "secret-tool: Cannot autolaunch D-Bus" >&2; exit 1; }
verb=$1; shift
case $verb in
lookup) line=$(grep -m1 "^$*"$'\t' "$D/keyring") && cut -f2 <<<"$line" ;;
clear) grep -v "^$*"$'\t' "$D/keyring" > "$D/keyring.new"; mv "$D/keyring.new" "$D/keyring" ;;
*) exit 2 ;;
esac
S
# Claude Code, Codex and Grok. (It spells the word in two parts, so that it is no find itself.) A sign-in is as person $WHO; $MODE is how it goes. With "chat" it is a
# running session that says, for every line it reads, whose sign-in it uses.
cat > "$d/agent" <<'S'
#!/bin/bash
agent=${0##*/}; echo "$agent $*" >> "$ARGS"
case $agent in
claude) home=${CLAUDE_CONFIG_DIR:-$HOME/.claude}; login=$home/.credentials.json; profile=${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json ;;
codex) home=${CODEX_HOME:-$HOME/.codex}; login=$home/auth.json ;;
grok) home=${GROK_HOME:-$HOME/.grok}; login=$home/auth.json ;;
*) home=$HOME/.$agent; login=$home/auth.json ;;
esac
sign_in() {
  local n s; mkdir -p "$home"; n=$(($(cat "$D/count" 2>/dev/null) + 1)); echo "$n" > "$D/count"; s=Tk''Secret-$agent-$WHO-$n
  rm -f "$login"
  case $agent in
  claude)
    [[ -f $profile ]] || echo '{}' > "$profile"
    jq --arg w "$WHO" '.oauthAccount = {accountUuid: "id-\($w)", emailAddress: "\($w)@example.invalid", organizationName: (env.ORG // "Home")}' "$profile" > "$profile.n" && mv "$profile.n" "$profile"
    [[ ${MODE:-} != half ]] || exit 1
    S=$s jq -n '{claudeAiOauth: {accessToken: "\(env.S)-access", refreshToken: "\(env.S)-refresh", expiresAt: 4102444800000, subscriptionType: "max"}}' > "$login" ;;
  codex)
    claims=$(jq -nr --arg w "$WHO" '{email: "\($w)@example.invalid", "https://api.openai.com/auth": {chatgpt_plan_type: "plus"}} | @base64')
    S=$s jq -n --arg w "${TEAM:-$WHO}" --arg c "$claims" '{tokens: {id_token: "e30.\($c).\(env.S)-id", access_token: "\(env.S)-access", refresh_token: "\(env.S)-refresh", account_id: "id-\($w)"}}' > "$login" ;;
  grok)
    S=$s jq -n --arg w "$WHO" '{"https://auth.invalid": {key: "\(env.S)-access", refresh_token: "\(env.S)-refresh", user_id: "id-\($w)", email: "\($w)@example.invalid"}}' > "$login" ;;
  esac
  chmod "${LOGIN_MODE:-600}" "$login"
}
whose() { grep -o 'Tk[S]ecret-[a-z]*-[a-z]*-[0-9]*' "$login" 2>/dev/null | head -1 | cut -d- -f3; }
case "$*" in
"auth login" | login)
  case ${OPENS:-} in
  # A program has its own copy of xdg-open, as some bring one, or the one on PATH, and goes on.
  own) "$D/own/xdg-open" "https://sign-in.invalid/$agent" & ;;
  path) env --default-signal=INT xdg-open "https://sign-in.invalid/$agent" & ;;
  variable) env --default-signal=INT "${BROWSER:-xdg-open}" "https://sign-in.invalid/$agent" & ;;
  *) case ${BROWSER:-} in "") xdg-open "https://sign-in.invalid/$agent" ;; *) "$BROWSER" "https://sign-in.invalid/$agent" ;; esac ;;
  esac
  case ${MODE:-} in
  fail) exit 1 ;;
  # The real Codex and others may take the old sign-in away before the new one is there.
  wait) rm -f "$login"; echo $$ > "$D/at"; while [[ ! -e $D/go ]]; do sleep 0.05; done; sign_in ;;
  # A helper that does not end when asked to, and writes its file late.
  stubborn) rm -f "$login"; (trap '' TERM; sleep 0.4; sign_in) & echo $$ > "$D/at"; wait ;;
  # The same helper after a child that ended and was not waited for, or with a command line of one word.
  zombie | oneword) rm -f "$login"; export home login; exec python3 "$D/helpers.py" "$MODE" ;;
  *) sign_in ;;
  esac ;;
chat)
  held=$(whose)
  while read -r _; do [[ $agent != claude ]] || held=$(whose); echo "$held"; done ;;
who) whose ;;
esac
S
cat > "$d/helpers.py" <<'P'
import os, sys, time
def child(work):
  if not os.fork(): work()
late = 'trap "" TERM; echo $$ > "$D/helper"; sleep 0.4; mkdir -p "$home"; echo late > "$login"'
def helper():
  if sys.argv[1] == "zombie": os.execv("/bin/bash", ["bash", "-c", late])
  out, into = os.pipe(); os.write(into, late.encode()); os.close(into); os.dup2(out, 0)
  os.execv("/bin/bash", ["helper"])
if sys.argv[1] == "zombie": child(lambda: os._exit(0)); time.sleep(0.1)
child(helper)
while not os.path.exists(os.environ["D"] + "/helper"): time.sleep(0.02)
open(os.environ["D"] + "/at", "w").write(f"{os.getpid()}\n")
time.sleep(30)
P
chmod +x "$d/bin"/* "$d/tools"/* "$d/agent"
export PATH=$d/bin:$R:$d/tools OMARCHY_PATH=$ROOT/desktop PYTHONDONTWRITEBYTECODE=1 LANG=C.UTF-8 XDG_RUNTIME_DIR=$d
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME MISE_DATA_DIR CLAUDE_CONFIG_DIR CODEX_HOME GROK_HOME BROWSER \
  OMARCHY_AGENT_CLAUDE_HOME OMARCHY_AGENT_CODEX_HOME OMARCHY_AGENT_GROK_HOME CODEX_ACCESS_TOKEN MODE ORG TEAM LOGIN_MODE
newhome() {
  export HOME=$d/home; rm -rf "$HOME" "$d/at" "$d/go"; mkdir -p "$HOME/.local/share/mise/shims"
  for a in claude codex grok; do cp "$d/agent" "$HOME/.local/share/mise/shims/$a"; done
  export PATH=$d/bin:$R:$HOME/.local/state/omarchy/agent-accounts/bin:$d/tools:$HOME/.local/share/mise/shims
  acc=$HOME/.local/state/omarchy/agents/accounts
}
run() { "$@" < /dev/null > "$d/out" 2>&1; rc=$?; cat "$d/out" >> "$OUTS"; out=$(cat "$d/out"); }
add() { export WHO=$1; shift; run omarchy-agent-account-add "$@"; }
three() { # Main, Work and Side, made once and then copied: every path stays the same
  newhome
  if [[ ! -d $d/three-$1 ]]; then add ann "$1"; add bob "$1" Work; add cyd "$1" Side; cp -a "$HOME" "$d/three-$1"; fi
  rm -rf "$HOME"; cp -a "$d/three-$1" "$HOME"
}
field() { omarchy-agent-account-list "$1" --json | jq -r ".[0].accounts | map($2) | join(\" \")"; }
# the accounts as "label:person", the one in use with a star
state() { field "$1" '(if .active then "*" else "" end) + .label + ":" + (.email | split("@")[0])'; }
file_of() { case $1 in claude) echo .credentials.json ;; *) echo auth.json ;; esac; }
# what is left of sign-ins that did not come to an end
pending() { find "$HOME/.local/state/omarchy" -path '*/.pending/*' -prune -print 2>/dev/null; }
# every file that holds a sign-in, with its mode, and the folders Tinkero made for accounts
secrets() { grep -rlZ TkSecret "$HOME" 2>/dev/null | xargs -0r stat -c '%a %n' | sort; }
tokens() { secrets | cut -d' ' -f2- | xargs cat | grep -o 'TkSecret[^"]*' | sort; }
folders() { find "$acc" -type d -exec stat -c '%a' {} + | sort -u | paste -sd' '; }
modes_ok() {
  assert_eq "$(secrets | cut -d' ' -f1 | sort -u)" 600 "$1: every file with a sign-in is 0600"
  assert_eq "$(folders)" 700 "$1: every folder of the accounts is 0700"
}
until_file() { for _ in {1..200}; do [[ ! -s $1 ]] || return 0; sleep 0.05; done; return 1; }
gone() { for _ in {1..100}; do kill -0 "$1" 2>/dev/null || return 0; sleep 0.05; done; return 1; }

if [[ $PART == rest ]]; then
# what is left of the commands
assert_no_path "$R/omarchy-agent-account-copy" "no command sends sign-ins to another machine"
assert_no_path "$R/omarchy-agent-account-transfer" "nor prepares that"
assert_eq "$(grep -oE 'omarchy-agent-account-[a-z]+' "$ROOT/desktop/shell/plugins/agents/Panel.qml" | sort -u | sed 's/.*-//' | paste -sd' ')" "add remove rename use" "the panel uses the commands with a help text only (as it was)"
fi

# three accounts each: add, switch, rename, remove
for p in $agents; do
  newhome
  add ann "$p"; assert_eq "$rc:$(state "$p")" "0:*Main:ann" "$p: the first sign-in is Main"
  assert_contains "$(tail -20 "$NOTES")" "omarchy-launch-browser https://sign-in.invalid/$p" "$p: through the normal browser"
  add bob "$p" Work; assert_eq "$rc:$(state "$p")" "0:Main:ann *Work:bob" "$p: the second is added, and used"
  assert_contains "$(tail -20 "$NOTES")" "omarchy-launch-browser --private https://sign-in.invalid/$p" "$p: through a private window"
  add cyd "$p" Side; assert_eq "$rc:$(state "$p")" "0:Main:ann Work:bob *Side:cyd" "$p: and a third"
  assert_eq "$("$p" who)" cyd "$p: a new session uses the newest"
  modes_ok "$p, three accounts"; assert_eq "$(secrets | wc -l)" 3 "$p: three files hold the three sign-ins"
  mkfifo "$d/ask"; "$p" chat < "$d/ask" >> "$d/said" & chat=$!; exec 5> "$d/ask"
  say_who() { : > "$d/said"; echo >&5; until_file "$d/said"; tail -1 "$d/said"; }
  assert_eq "$(say_who)" cyd "$p: a running session uses it too"
  run omarchy-agent-account-use "$p" work; assert_eq "$rc:$("$p" who)" "0:bob" "$p: after a switch a new session uses the other"
  if [[ $p == claude ]]; then
    assert_eq "$(say_who)" bob "claude: a running session follows with its next message"
    assert_contains "$(cat "$HOME/.claude/.credentials.json")" claude-bob "claude: the sign-in is moved into ~/.claude"
  else
    assert_eq "$(say_who)" cyd "$p: a running session keeps its own"
    run omarchy-agent-account-remove --yes "$p" side; assert_eq "$rc" 1 "$p: the account of a running session is not removed"
    assert_contains "$out" "Quit it first" "$p: and it says why"
  fi
  exec 5>&-; wait "$chat"; rm "$d/ask"
  modes_ok "$p, after a switch"
  run omarchy-agent-account-use "$p" next; assert_eq "$(state "$p")" "Main:ann Work:bob *Side:cyd" "$p: next is the next"
  run omarchy-agent-account-use "$p" nobody; assert_eq "$rc:$(state "$p")" "1:Main:ann Work:bob *Side:cyd" "$p: an unknown name changes nothing"
  run omarchy-agent-account-rename "$p" side "Night shift"; assert_eq "$rc:$(state "$p")" "0:Main:ann Work:bob *Night shift:cyd" "$p: renamed"
  assert_eq "$("$p" who)" cyd "$p: a renamed account works on"
  run omarchy-agent-account-threshold "$p" 80; assert_contains "$out" "80%" "$p: the threshold is kept"
  run omarchy-agent-account-remove --yes "$p" night-shift; assert_eq "$rc:$(state "$p")" "0:*Main:ann Work:bob" "$p: the one in use is removed, and Main takes over"
  assert_eq "$("$p" who)" ann "$p: so a new session uses Main"
  assert_eq "$(grep -rl "$p-cyd" "$HOME")" "" "$p: nothing of the removed sign-in is left"
  run omarchy-agent-account-remove --yes "$p" main; assert_eq "$rc:$(state "$p"):$("$p" who)" "0:*Work:bob:bob" "$p: Main is removed, and the other takes its place"
  assert_eq "$(secrets | wc -l):$(grep -rl "$p-ann" "$HOME")" "1:" "$p: one file with a sign-in is left"
  modes_ok "$p, after Main was removed"
  run omarchy-agent-account-remove --yes "$p" work; assert_eq "$rc:$(secrets)" "0:" "$p: the last is removed, and no sign-in is left"
done

if [[ $PART == rest ]]; then
# a file that its program left readable for all is closed when Tinkero moves it
newhome; for p in claude codex; do add ann $p; LOGIN_MODE=644 add bob $p Work; run omarchy-agent-account-use $p main; done; modes_ok "a program that writes 0644"
newhome; add ann codex; LOGIN_MODE=644 add bob codex Work; chmod 644 "$acc/codex/work/auth.json"; run omarchy-agent-account-remove --yes codex main; modes_ok "0644, put in Main's place"
fi

# a sign-in that does not come to an end
for p in $agents; do
  three "$p"; before=$(state "$p"); were=$(secrets)
  for how in "dee $p Extra" "bob --reauth work $p" "ann --reauth main $p"; do
    read -ra words <<<"$how"
    MODE=fail add "${words[@]}"; assert_eq "$rc:$(state "$p"):$(pending)" "1:$before:" "$p, $how: a sign-in that fails changes nothing"
    # the panel sends TERM, Ctrl+C INT, and a terminal that is closed HUP
    for end in "wait TERM" "wait INT" "wait HUP" "stubborn TERM" "zombie TERM" "oneword TERM"; do
      read -r mode signal <<<"$end"; [[ $end == *TERM || $how == dee* ]] || continue
      rm -f "$d/at" "$d/helper"; MODE=$mode WHO=${words[0]} env --default-signal=INT omarchy-agent-account-add --events "${words[@]:1}" < /dev/null >> "$OUTS" 2>&1 & job=$!
      until_file "$d/at"; kill -"$signal" "$job" 2>/dev/null; wait "$job"; sleep 0.6
      assert_eq "$(state "$p"):$(pending):$(secrets)" "$before::$were" "$p, $how: cancelled ($mode, $signal), every account is as it was"
      pending | xargs -r rm -rf
    done
  done
  # killed: nothing can clean up at that moment, so the next check does
  rm -f "$d/at"; MODE=wait WHO=dee omarchy-agent-account-add "$p" Extra < /dev/null >> "$OUTS" 2>&1 & job=$!
  until_file "$d/at"; run omarchy-agent-account-state refresh "$p"
  assert_eq "$(pending | wc -l)" 1 "$p: a check leaves a sign-in that is under way alone (as it was)"
  kill -KILL "$job"; wait "$job" 2>/dev/null; run omarchy-agent-account-state refresh "$p"
  assert_eq "$(pending | wc -l)" 1 "$p: and one whose program still runs (as it was)"
  kill -KILL "$(cat "$d/at")"; gone "$(cat "$d/at")"; run omarchy-agent-account-state refresh "$p"
  assert_eq "$(state "$p"):$(pending):$(secrets)" "$before::$were" "$p: killed, nothing is left after the next check"
  pending | xargs -r rm -rf
  # the program came to its end without Tinkero: the sign-in is not lost
  rm -f "$d/at"; MODE=wait WHO=dee omarchy-agent-account-add "$p" Extra < /dev/null >> "$OUTS" 2>&1 & job=$!
  until_file "$d/at"; kill -KILL "$job"; wait "$job" 2>/dev/null; touch "$d/go"; gone "$(cat "$d/at")"; rm "$d/go"; run omarchy-agent-account-state refresh "$p"
  assert_eq "$(state "$p"):$(pending)" "$before Extra:dee:" "$p: a sign-in that ended after Tinkero was killed is added (as it was)"
  modes_ok "$p, after that"
done
# The sign-in opened the browser, and none was running: a cancel leaves it open. xdg-open has it for a
# child; omarchy-launch-browser gives it to systemd, which a session of its own stands for here.
cat > "$d/terminal.py" <<'P'
"""terminal.py COMMAND...: runs it on a terminal of its own, presses Ctrl+C when $D/browser is there."""
import os, pty, signal, sys, time
pid, tty = pty.fork()
if pid == 0:
  signal.signal(signal.SIGINT, signal.SIG_DFL)  # which a program in the background is started without
  os.execvp(sys.argv[1], sys.argv[1:])
end = time.time() + 20
while time.time() < end and not (os.path.exists(os.environ["D"] + "/at") and os.path.exists(os.environ["D"] + "/browser")): time.sleep(0.05)
os.write(tty, b"\x03")
try:
  while os.read(tty, 65536): pass
except OSError: pass
os.waitpid(pid, 0)
P
# shellcheck disable=SC2016  # the stubs expand these when they run
if [[ $PART == rest ]]; then
  three codex; cp "$d/agent" "$HOME/.local/share/mise/shims/cursor-agent"
  mkdir "$d/own"; cp "$d/bin/xdg-open" "$d/plain-open"; cp "$d/bin/omarchy-launch-browser" "$d/plain-launch"
  printf '#!/bin/bash\necho $$ > "$D/browser.new"; mv "$D/browser.new" "$D/browser"; while sleep 0.1; do :; done\n' > "$d/bin/firefox"
  printf '#!/bin/bash\nfirefox "$1"\n' > "$d/own/xdg-open"; cp "$d/own/xdg-open" "$d/bin/xdg-open"
  printf '#!/bin/bash\nsetsid -f firefox "$@" < /dev/null > /dev/null 2>&1\n' > "$d/bin/omarchy-launch-browser"
  chmod +x "$d/bin/firefox" "$d/own/xdg-open"
  browser_lives() { # browser_lives TEXT: and ends it
    local pid; sleep 0.3; pid=$(cat "$d/browser" 2>/dev/null)
    if [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null; then ok "$1"; else not_ok "$1" "browser ${pid:-never opened}"; fi
    [[ -z $pid ]] || kill -KILL "$pid" 2>/dev/null
  }
  for how in "dee codex Extra" "ann --reauth main codex" "dee cursor"; do
    read -ra words <<<"$how"
    for opens in path own variable; do
      rm -f "$d/at" "$d/browser"; OPENS=$opens MODE=wait WHO=${words[0]} omarchy-agent-account-add --events "${words[@]:1}" < /dev/null >> "$OUTS" 2>&1 & job=$!
      until_file "$d/at"; until_file "$d/browser"; kill "$job"; wait "$job"
      browser_lives "$how, opened by $opens: the browser outlives a cancel in the panel"
      assert_eq "$(gone "$(cat "$d/at")"; echo $?):$(pending)" "0:" "$how, opened by $opens: and the program does not"
      [[ $opens != own ]] || continue
      rm -f "$d/at" "$d/browser"; BROWSER=firefox OPENS=$opens MODE=wait WHO=${words[0]} "$(type -P python3)" "$d/terminal.py" omarchy-agent-account-add "${words[@]:1}" < /dev/null >> "$OUTS" 2>&1
      browser_lives "$how, opened by $opens: and Ctrl+C in a terminal"
    done
  done
  mv "$d/plain-open" "$d/bin/xdg-open"; mv "$d/plain-launch" "$d/bin/omarchy-launch-browser"; rm "$d/bin/firefox"
fi
[[ $PART != claude ]] || { three claude; MODE=half add dee claude Extra; assert_eq "$rc:$(pending)" "1:" "claude: a name without a sign-in is no account (as it was)"; }
# a first sign-in
for p in $agents; do
  newhome; MODE=fail add ann "$p"; assert_eq "$rc:$(secrets):$(pending)" "1::" "$p: a first sign-in that fails leaves nothing (as it was)"
  MODE='' add ann "$p"; assert_eq "$rc:$(state "$p")" "0:*Main:ann" "$p: and the next one works (as it was)"
done

# the same person again
count_of() { secrets | while read -r _ f; do grep -oE "TkSecret-$1-$2-[0-9]+" "$f" | sort -u; done; }
for p in $agents; do
  for again in "" main work; do
    three "$p"; who=bob; [[ $again != main ]] || who=ann
    before=$(state "$p"); old=$(count_of "$p" $who); noted=$(wc -l < "$NOTES")
    if [[ -n $again ]]; then add $who --reauth $again "$p"; want=0; else add $who --events "$p" Again; fi
    assert_eq "$rc:$(state "$p"):$(pending)" "0:$before:" "$p, ${again:-added} again: no second account, and no failure"
    if [[ -z $again ]]; then
      assert_contains "$(grep '^@@omarchy done ' "$d/out")" "no account was added" "$p, added again: it says that no account was added"
      told=$(grep '^omarchy-notification-send' "$NOTES" | tail -1)
      assert_contains "$told" "ready again" "$p, added again: the notification says that the agent is ready again"; assert_contains "$told" "no account was added" "$p, added again: and that too"
      sleep 0.1; assert_contains "$(sed -n "$((noted + 1)),\$p" "$NOTES")" "omarchy-agent-usage-update --force $p" "$p, added again: and its usage is asked for"
    fi
    now=$(count_of "$p" $who); assert_eq "$(wc -l <<<"$now")" 1 "$p, ${again:-added} again: one sign-in"
    if [[ $now != "$old" ]]; then ok "$p, ${again:-added} again: the new one replaced the old"; else not_ok "$p, ${again:-added} again: the new one replaced the old" "still $old"; fi
    modes_ok "$p, ${again:-added} again"
  done
  assert_contains "$(state "$p")" "Work:bob" "$p: the account keeps its name"
  three "$p"; before=$(state "$p"); were=$(tokens)
  add ann --reauth work "$p"; assert_eq "$rc:$(state "$p"):$(pending)" "1:$before:" "$p: signing in again as somebody else is refused"
  assert_contains "$out" "not Work" "$p: and it says who that is"
  assert_eq "$(tokens)" "$were" "$p: and every sign-in is the old one"
  # signed out by hand where the program looks first, then signed in as a person who is there already
  sign_out() { if [[ $p == claude ]]; then rm "$HOME/.claude/.credentials.json"; echo '{}' > "$HOME/.claude.json"; else rm "$HOME/.$p/auth.json"; fi; }
  run omarchy-agent-account-use "$p" main; run omarchy-agent-account-state refresh "$p"; sign_out; add bob "$p"
  assert_eq "$rc:$(field "$p" 'select(.email | startswith("bob")) | .label')" "1:Work" "$p: nor does a sign-in after signing out by hand make a second"
  add ann "$p"; assert_eq "$rc:$(state "$p")" "0:*Main:ann Work:bob Side:cyd" "$p: signing in as the person who was there brings the account back"
  sign_out; add eve "$p"; assert_eq "$rc:$(state "$p"):$(pending)" "0:*Main:eve Work:bob Side:cyd:" "$p: and somebody new can take the place of who signed out"
done
if [[ $PART == rest ]]; then
# The same number and not the same sign-in: the plan of another organization, a colleague's seat. The old one stays.
three claude; old=$(count_of claude bob); ORG=Office add bob claude Office; assert_eq "$rc:$(count_of claude bob)" "1:$old" "claude: the same person in another organization does not replace the sign-in"
newhome; add ann codex; TEAM=team add bob codex Work; old=$(count_of codex bob)
TEAM=team add dee codex Dee; assert_eq "$rc:$(count_of codex bob):$(count_of codex dee)" "1:$old:" "codex: a colleague in the same workspace does not replace it"
TEAM=team add dee --reauth work codex; assert_eq "$rc:$(count_of codex bob):$(count_of codex dee)" "1:$old:" "codex: nor when signing in again"
fi

# two switches at once, from the panel and a terminal
for p in ${agents/grok/}; do
  three "$p"; bad=0; held=$(secrets | wc -l)
  for _ in {1..6}; do
    omarchy-agent-account-use "$p" work >> "$OUTS" 2>&1 & omarchy-agent-account-use "$p" side >> "$OUTS" 2>&1 & omarchy-agent-account-state refresh "$p" >> "$OUTS" 2>&1 & wait
    case $(state "$p") in "Main:ann *Work:bob Side:cyd") who=bob ;; "Main:ann Work:bob *Side:cyd") who=cyd ;; *) who=nobody ;; esac
    [[ $("$p" who) == "$who" && $(secrets | wc -l) == "$held" ]] || bad=$((bad + 1))
    secrets | cut -d' ' -f2- | while read -r f; do jq -e . "$f" > /dev/null || echo "$f"; done | grep -q . && bad=$((bad + 1))
  done
  assert_eq "$bad" 0 "$p: two switches at once leave whole files, and the registry agrees (as it was)"; modes_ok "$p, after switches at once"
done

# A command is stopped at every file it touches: killed there, or the disk is full from there on. Then
# the next check runs. Nobody's sign-in may be gone, and the registry must name the right people.
cat > "$d/fault.py" <<'P'
"""fault.py PROVIDER GONE "LABEL=PERSON..." COMMAND...: prints what was wrong after a fault, and
"N places" for each kind. $AFTER is a command between the fault and the next check. Every try begins with the home saved in $D/saved."""
import errno, importlib.machinery, importlib.util, json, os, re, shutil, stat, sys, time
from pathlib import Path
home, saved = Path(os.environ["HOME"]), os.environ["D"] + "/saved"
loader = importlib.machinery.SourceFileLoader("state", os.environ["OMARCHY_PATH"] + "/bin/omarchy-agent-account-state")
state = importlib.util.module_from_spec(importlib.util.spec_from_loader("state", loader)); loader.exec_module(state)
os.fsync = lambda fd: None  # nothing here cuts the power
provider, gone, want, command = sys.argv[1], sys.argv[2], dict(a.split("=") for a in sys.argv[3].split()), sys.argv[4:]
login, accounts = ".credentials.json" if provider == "claude" else "auth.json", home / ".local/state/omarchy/agents/accounts"
TOUCH = {"os.rename", "os.remove", "os.mkdir", "os.rmdir", "os.chmod", "os.symlink", "os.link"}

def fault(how, at):
  seen, hit = 0, False
  def hook(event, args):
    nonlocal seen, hit
    if event == "open":
      if not isinstance(args[2], int) or not args[2] & (os.O_WRONLY | os.O_RDWR | os.O_CREAT): return
    elif event not in TOUCH or (how == "full" and event not in ("os.mkdir", "os.symlink")): return
    if not str(args[1] if event == "os.symlink" else args[0]).startswith(str(home)): return
    seen += 1
    if seen < at: return
    hit = True
    if how == "kill": os._exit(9)
    raise OSError(errno.ENOSPC, "No space left on device")
  sys.addaudithook(hook)
  status = state.main(command)
  return 9 if hit else status

def child(work):
  pid = os.fork()
  if pid: return os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
  try:
    out = os.open(os.environ["OUTS"], os.O_WRONLY | os.O_APPEND); os.dup2(out, 1); os.dup2(out, 2)
    status = work()
    sys.stdout.flush()
  except BaseException as error:
    print(repr(error), file=sys.stderr, flush=True); status = 99
  os._exit(status)

def wrong():
  held = {}
  for folder, _, names in os.walk(home):
    for path in (Path(folder) / name for name in names):
      if path.is_symlink(): continue
      people = set(re.findall(rf"TkSecret-{provider}-([a-z]+)-", path.read_text(errors="replace")))
      for person in people: held.setdefault(person, []).append(str(path))
      if people and stat.S_IMODE(path.stat().st_mode) != 0o600: yield f"{path} is readable"
      if people and path.name != login: yield f"a copy of {people} is left in {path}"
  for person in want.values():
    if person not in held: yield f"the sign-in of {person} is lost"
  for person, paths in held.items():
    if len(paths) > 1: yield f"{person} is held twice: {paths}"
    if person == gone and not any(a["email"].startswith(gone) for a in listed()): yield f"{gone} is off the list, and held in {paths}"
  for a in listed():
    who = a["email"].split("@")[0]
    if want.get(a["label"], who) != who: yield f"{a['label']} is said to be {who}"
    file = Path(a["home"]) / login
    if who and not (file.exists() and f"-{who}-" in file.read_text()): yield f"{a['label']} is said to be {who}, and its home holds another sign-in"
    if not who: yield f"{a['label']} is signed out"
  for label in set(want) - {a["label"] for a in listed()}: yield f"{label} is gone from the list"
  if list(accounts.rglob(".pending/*")): yield "a sign-in that did not end is left"
  if provider == "claude" and state.read_json(home / ".claude.json").get("keep") != "me": yield "~/.claude.json lost what else it held"

def listed():
  return state.summary(provider, state.load(provider))["accounts"]

def restore():
  shutil.rmtree(home); shutil.copytree(saved, home, symlinks=True)

for how in ("kill", "full"):
  at = 0
  while True:
    at += 1
    restore()
    status = child(lambda: fault(how, at))
    if status not in (0, 1, 9): print(f"{how} at {at}: ended with {status}")
    old = time.time() - 3600  # Claude's own locks, and a folder without a receipt, count as old by now
    for path in [*home.glob("*.lock"), *home.glob(".*.lock"), *home.glob(".claude/.*.lock"), *accounts.rglob("*.lock"), *accounts.glob("*/.pending/*")]:
      if path.is_dir(): os.utime(path, (old, old))
    if after := os.environ.get("AFTER", "").split(): child(lambda: state.main(after))
    if child(lambda: state.main(["refresh", provider])): print(f"{how} at {at}: the next check fails")
    for line in wrong(): print(f"{how} at {at}: {line}")
    if status != 9 or at > 300: break
  print(f"{how}: {'many' if at > 3 and status != 9 else at} places, then {status}")
P
PY=$(type -P python3)
faults() { # faults PROVIDER GONE "LABEL=PERSON..." STATUS COMMAND...: from the home as it is
  local p=$1 gone=$2 want=$3 status=$4; shift 4
  [[ ! -f $HOME/.claude.json ]] || { jq '.keep = "me"' "$HOME/.claude.json" > "$d/keep"; cat "$d/keep" > "$HOME/.claude.json"; }
  rm -rf "$d/saved"; cp -a "$HOME" "$d/saved"
  assert_eq "$("$PY" "$d/fault.py" "$p" "$gone" "$want" "$@" 2>&1 | head -12 | paste -sd'|')" "kill: many places, then $status|full: many places, then $status" "$p, ${*:1:3}: killed or out of space at any place, nobody's sign-in is lost${AFTER:+, also with $AFTER next}"
  rm -rf "$HOME"; cp -a "$d/saved" "$HOME"
}
all="Main=ann Work=bob Side=cyd"
signed_in() { # signed_in PROVIDER PERSON LABEL: a sign-in that ended, in its folder
  local env; case $1 in claude) env=CLAUDE_CONFIG_DIR ;; codex) env=CODEX_HOME ;; *) env=GROK_HOME ;; esac
  home=$(omarchy-agent-account-state begin "$1" "$3"); env "$env=$home" WHO="$2" BROWSER=true "$HOME/.local/share/mise/shims/$1" login
}
if [[ $PART == claude ]]; then
three claude; run omarchy-agent-account-use claude main
# The last time Main's sign-in was put away, it was somebody else's
mkdir -p "$acc/claude/.primary"; echo '{"oauthAccount": {"accountUuid": "id-old", "emailAddress": "old@example.invalid"}}' > "$acc/claude/.primary/.claude.json"
faults claude nobody "$all" 0 use claude work
run omarchy-agent-account-use claude work; faults claude nobody "$all" 0 use claude main
faults claude bob "Main=ann Side=cyd" 0 remove claude work
faults claude ann "Work=bob Side=cyd" 0 remove claude main
fi
# a removal that did not come about, and then the account gets another name
for p in ${agents/grok/}; do
  three "$p"; run omarchy-agent-account-use "$p" main
  AFTER="rename $p work Job" faults "$p" bob "Main=ann Side=cyd" 0 remove "$p" work
  AFTER="rename $p main First" faults "$p" ann "Work=bob Side=cyd" 0 remove "$p" main
done
for p in ${agents/grok/}; do
  three "$p"; signed_in "$p" dee Extra; faults "$p" nobody "$all" 0 register "$p" Extra "$home"
  three "$p"; signed_in "$p" bob ""; faults "$p" nobody "$all" 0 relogin "$p" work "$home"
  three "$p"; signed_in "$p" ann ""; faults "$p" nobody "$all" 0 register "$p" "" "$home"
done
for p in ${agents/claude/}; do three "$p"; run omarchy-agent-account-use "$p" main; faults "$p" ann "Work=bob Side=cyd" 0 remove "$p" main; done

if [[ $PART == rest ]]; then
# Gemini's sign-in is in the keyring that GNOME shares
newhome; ring() { printf 'service gemini username antigravity\tTkSecret-agy\nservice gemini username other\tTkSecret-other\nservice wifi username home\tTkSecret-wifi\nusername antigravity\tTkSecret-near\n' > "$d/keyring"; }
ring; mkdir -p "$HOME/.gemini/antigravity-cli"; echo TkSecret-file > "$HOME/.gemini/antigravity-cli/antigravity-oauth-token"; echo keep > "$HOME/.gemini/antigravity-cli/history.jsonl"
KEYRING_FAILS=1 run omarchy-agent-account-remove --yes gemini; assert_eq "$rc:$(wc -l < "$d/keyring"):$(secrets | wc -l)" "1:4:1" "gemini: when the keyring does not answer, nothing is removed (as it was)"
run omarchy-agent-account-remove --yes gemini; assert_eq "$rc" 0 "gemini: removed (as it was)"
assert_eq "$(cut -f2 "$d/keyring" | paste -sd' ')" "TkSecret-other TkSecret-wifi TkSecret-near" "gemini: that one entry of the keyring, and nothing else (as it was)"
assert_eq "$(ls -A "$HOME/.gemini/antigravity-cli")" "history.jsonl" "gemini: and its file, for a computer without a keyring (as it was)"
shared=$(sed -n '/^## What Tinkero shares with GNOME/,/^## Principles/p' "$ROOT/README.md" | grep -i keyring)
assert_contains "$shared" "Antigravity" "the README says that Antigravity uses the keyring"; assert_contains "$shared" "Copilot" "and Copilot"

# the usage records, with the real readers; the proxy that nobody answers at keeps them off the network
export https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 all_proxy=http://127.0.0.1:9 no_proxy=''
ring; for p in claude codex grok; do for who in "ann $p" "bob $p Work"; do read -ra words <<<"$who"; add "${words[@]}"; done; done
run "$R/omarchy-agent-usage-update" --force claude codex grok agy
for p in claude codex grok agy; do
  if jq -e . "$HOME/.local/state/omarchy/agents/usage/$p.json" > /dev/null 2>&1; then ok "$p: its usage record is written"; else not_ok "$p: its usage record is written"; fi
done
assert_eq "$(grep -rl TkSecret "$HOME/.local/state/omarchy/agents/usage" "$HOME/.cache" 2>/dev/null)" "" "no usage record or cache holds a sign-in (as it was)"
fi

# over everything above
for f in ARGS NOTES OUTS; do
  if [[ -s ${!f} ]]; then ok "$f: recorded"; else not_ok "$f: recorded"; fi
  assert_eq "$(grep -aEm3 'TkSecret-([a-z]+-[a-z]+-[0-9]|agy|other|wifi|near|file)' "${!f}")" "" "no sign-in in $(case $f in ARGS) echo "the arguments of a program" ;; NOTES) echo "a notification or an address" ;; *) echo "what the commands print" ;; esac)"
done
assert_contains "$(cat "$ARGS")" "omarchy-notification-send" "the arguments of the notifications are among them"
finish
