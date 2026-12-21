#!/bin/bash
# Installing a coding agent: omarchy-install-ai-cli and the commands that call it, in a scratch
# home, with a stub mise that logs its arguments. PATH holds only links to the tools needed, so
# neither the host's mise nor an agent installed on the host is ever found.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); R=$ROOT/desktop/bin; export LOG=$d/log REGISTRY=$ROOT/tests/fixtures/mise-registry.tsv
mkdir -p "$d/bin" "$d/tools"
for t in awk basename bash cat chmod cmp comm cp cut date dirname env find flock grep head id install jq ln ls mkdir mkfifo mktemp mv paste ps python3 readlink rm sed setsid sleep sort stat stty tail tee timeout touch tr uname uniq wc xargs; do
  ln -s "$(type -P "$t")" "$d/tools/$t"
done
# command, tool in mise's registry
agents="pi pi
omp oh-my-pi
opencode opencode
claude claude
codex codex
crush crush
grok grok
agy agy
copilot copilot
muse muse
cursor-agent cursor-agent
qwen qwen
amp amp"
export AGENTS=$agents
# mise use -g TOOL: fails for $MISE_FAILS, else leaves a shim for the tool's command
cat > "$d/bin/mise" <<'S'
#!/bin/bash
# mise which COMMAND: fails for a shim whose tool is no longer in mise's list
[[ $1 == which ]] && { [[ $PWD == "$HOME" && ! -e $HOME/unlisted-$2 ]]; exit; }
echo "mise $*" >> "$LOG"
tool=${!#}
[[ ${MISE_FAILS:-} == "$tool" ]] && exit 1
# amp publishes prereleases only, so a plain "amp" finds no version
[[ $tool == amp ]] && { echo "no versions found for amp matching date filter" >&2; exit 1; }
tool=${tool%%[*}
shims=$HOME/.local/share/mise/shims; mkdir -p "$shims"
commands=$(awk -v t="$tool" '$2 == t { print $1 }' <<<"$AGENTS"); [[ $tool == node ]] && commands="node npm"
for c in $commands; do printf '#!/bin/bash\n' > "$shims/$c"; chmod +x "$shims/$c"; done
S
for s in herdr omarchy-notification-send omarchy-launch-tui omarchy-launch-floating-terminal-with-presentation omarchy-shell hyprctl sudo pkexec dnf; do
  # shellcheck disable=SC2016  # the stubs log their own arguments at run time
  printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "$s" > "$d/bin/$s"
done
chmod +x "$d/bin"/*
export PATH=$d/bin:$R:$d/tools OMARCHY_PATH=$ROOT/desktop
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME MISE_DATA_DIR CLAUDE_CONFIG_DIR CODEX_HOME GROK_HOME
newhome() { export HOME=$d/home; rm -rf "$HOME"; mkdir -p "$HOME"; : > "$LOG"; }
missing() { if grep -q "$1" <<<"$2"; then not_ok "$3" "found '$1' in: $2"; else ok "$3"; fi; }

# each of the thirteen
while read -r agent tool; do
  newhome
  omarchy-install-ai-cli --check "$agent" >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 1 "$agent: --check fails while it is not installed"
  assert_eq "$(cat "$LOG")" "" "$agent: --check does not ask mise"
  assert_eq "$(omarchy-install-ai-cli --package "$agent" 2>&1)" "$tool" "$agent: --package names the tool"
  row=$(awk -F'\t' -v t="$tool" '$1 == t { print $2 }' "$REGISTRY")
  if [[ -n $row ]]; then ok "$agent: $tool is in mise's registry"; else not_ok "$agent: $tool is in mise's registry"; fi
  out=$(omarchy-install-ai-cli "$agent" 2>&1); rc=$?
  assert_eq "$rc" 0 "$agent: installs"
  want="mise use -g $tool"; [[ $tool == amp ]] && want+="[prerelease=true]"
  [[ $row == npm:* ]] && want="mise use -g node,$want"
  assert_eq "$(grep '^mise' "$LOG" | paste -sd,)" "$want" "$agent: through mise, with node first when the tool needs npm"
  missing '^sudo\|^pkexec\|^dnf' "$(cat "$LOG")" "$agent: nothing runs as root"
  omarchy-install-ai-cli --check "$agent" >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 0 "$agent: --check succeeds afterwards, without the shims on PATH"
  assert_file "$HOME/.local/share/applications/omarchy-agent-$agent.desktop" "$agent: gets its launcher"
  omarchy-agent --check --agent "$agent" >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 0 "$agent: omarchy-agent can start it"
  assert_eq "$(omarchy-default-agent --select "$agent" 2>&1; omarchy-default-agent)" "$agent" "$agent: can be the default"
done <<<"$agents"
assert_eq "$(cd "$ROOT/desktop/default/applications" && printf '%s\n' omarchy-agent-*.desktop | sed 's/^omarchy-agent-//; s/\.desktop$//' | sort | paste -sd' ')" \
  "$(cut -d' ' -f1 <<<"$agents" | sort | paste -sd' ')" "the thirteen are the agents with a launcher"

# node is there already: not installed again
newhome; mkdir -p "$d/node"; for c in node npm; do printf '#!/bin/bash\n' > "$d/node/$c"; chmod +x "$d/node/$c"; done
PATH=$PATH:$d/node omarchy-install-ai-cli amp >/dev/null 2>&1
assert_eq "$(grep '^mise' "$LOG")" "mise use -g amp[prerelease=true]" "npm tool: node is left alone when it is present"

# follow-up steps
newhome; omarchy-install-ai-cli claude >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "herdr integration install claude" "follow-up: herdr's hooks"
assert_eq "$(cut -f1 "$HOME/.local/state/tinkero/herdr-integrations")" claude "follow-up: and a note of it, for tinkero-provision --remove"
assert_file "$HOME/.local/state/omarchy/agent-accounts/bin/claude" "follow-up: the account dispatcher"
assert_symlink "$HOME/.claude/CLAUDE.md" "$HOME/.agents/AGENTS.md" "follow-up: the shared instructions"
: > "$LOG"; out=$(omarchy-install-ai-cli claude 2>&1); rc=$?
assert_eq "$rc" 0 "installed already: succeeds"; assert_contains "$out" "already installed at" "installed already: says where"
assert_eq "$(cat "$LOG")" "" "installed already: mise is not called"

# herdr's hooks, in and out: only those that were not there before
cp "$d/bin/herdr" "$d/herdr.plain"
cat > "$d/bin/herdr" <<'S'
#!/bin/bash
echo "herdr $* ${CLAUDE_CONFIG_DIR:-}" >> "$LOG"
[[ $2 != install || $3 != "${HERDR_FAILS:-}" ]] || exit 1
case "$2" in
status) echo "pi: current (v8) (/x)"; echo "claude: not installed (/x)"; echo "codex: not installed (/x)" ;;
uninstall) [[ $3 != "${HERDR_FAILS:-}" ]] || { echo "failed to parse settings.json" >&2; exit 1; } ;;
esac
S
newhome; CLAUDE_CONFIG_DIR=$HOME/cc omarchy-agent-integrate-herdr claude pi codex qwen 2>"$d/err"; note=$HOME/.local/state/tinkero/herdr-integrations
assert_eq "$(paste -sd'|' "$note")" "claude"$'\t'"$HOME/cc|codex"$'\t'"$HOME/.codex" "herdr: notes what it put in, not what the user had"
assert_eq "$(cat "$d/err")" "" "herdr: does not ask for an agent herdr does not know"
HERDR_FAILS=claude omarchy-agent-integrate-herdr claude 2>/dev/null; assert_eq "$(wc -l < "$note")" 3 "herdr: another folder of the same agent is noted too, and an install that stopped halfway"
: > "$LOG"; mkdir -p "$HOME/.codex"; printf '[features]\nhooks = true\n' > "$HOME/.codex/config.toml"; out=$(HERDR_FAILS=codex omarchy-agent-integrate-herdr --remove 2>&1); rc=$?
assert_eq "$(grep uninstall "$LOG" | paste -sd'|')" "herdr integration uninstall claude $HOME/cc|herdr integration uninstall codex |herdr integration uninstall claude " "herdr: takes out what it put in, where it put it"
assert_eq "$rc:$(cut -f1 "$note")" "1:codex" "herdr: what could not be taken out stays noted"; assert_contains "$out" "codex" "herdr: and is said"
out=$(omarchy-agent-integrate-herdr --remove 2>&1); assert_eq "$?" 0 "herdr: the next try"; assert_no_path "$note" "herdr: leaves no note"; assert_contains "$out" ".codex/config.toml" "herdr: names the switch in Codex's settings that its uninstall leaves on"
# opencode: herdr's plugin for it does not load in opencode 2.6 ("1 plugin failed"), so it is not
# installed, and one that Tinkero 45.0 installed and noted is taken out again.
newhome; note=$HOME/.local/state/tinkero/herdr-integrations; : > "$LOG"; omarchy-agent-integrate-herdr opencode 2>"$d/err"
assert_eq "$(grep -c 'integration install opencode' "$LOG")" 0 "herdr: opencode gets no integration"
assert_no_path "$note" "herdr: and nothing is noted for it"
mkdir -p "${note%/*}"; printf 'opencode\t%s\nclaude\t%s\n' "$HOME/.config/opencode" "$HOME/.claude" > "$note"; : > "$LOG"
omarchy-agent-integrate-herdr opencode pi 2>"$d/err"
assert_contains "$(cat "$LOG")" "herdr integration uninstall opencode" "herdr: the noted opencode integration is taken out"
assert_eq "$(cut -f1 "$note" | paste -sd' ')" "claude" "herdr: its note goes, the others stay"
assert_contains "$(cat "$LOG")" "herdr integration install pi" "herdr: the other agents still get theirs"
printf 'opencode\t%s\n' "$HOME/.config/opencode" > "$note"; : > "$LOG"
out=$(HERDR_FAILS=opencode omarchy-agent-integrate-herdr opencode 2>&1); rc=$?
assert_eq "$rc:$(cut -f1 "$note")" "0:opencode" "herdr: an uninstall that fails only warns, and the note stays"
assert_contains "$out" "Could not take the herdr integration out of opencode" "herdr: and says so"
printf 'opencode\t%s\n' "$HOME/.config/opencode" > "$note"; omarchy-agent-integrate-herdr opencode 2>/dev/null
assert_no_path "$note" "herdr: with opencode the only note, the notes file goes"
: > "$LOG"; omarchy-agent-integrate-herdr --drop opencode; assert_eq "$?:$(cat "$LOG")" "0:" "herdr: --drop with nothing noted calls no herdr at all, as at every login"
printf 'opencode\t%s\n' "$HOME/.config/opencode" > "$note"; omarchy-agent-integrate-herdr --drop opencode
assert_eq "$(grep -c '^herdr integration uninstall opencode' "$LOG"):$(grep -c 'integration install' "$LOG")" "1:0" "herdr: --drop takes the noted one out and installs nothing"; assert_no_path "$note" "herdr: --drop leaves no empty notes file"
mv "$d/herdr.plain" "$d/bin/herdr"

# the account dispatcher is not the agent
newhome; w=$HOME/.local/state/omarchy/agent-accounts/bin; mkdir -p "$w"; printf '#!/bin/bash\n' > "$w/claude"; chmod +x "$w/claude"
PATH=$w:$PATH omarchy-install-ai-cli --check claude >/dev/null 2>&1; rc=$?
assert_eq "$rc" 1 "--check ignores the account dispatcher"

# unknown agents, and those upstream has and Tinkero does not
for a in "" nope ori kimi dsh mcode freebuff kilo devin openclaw hermes local; do
  newhome
  for mode in "" --check --package; do
    out=$(omarchy-install-ai-cli ${mode:+"$mode"} "$a" 2>&1); rc=$?
    assert_eq "$rc" 1 "'$a' is refused ${mode}"; assert_contains "$out" "Usage: omarchy-install-ai-cli" "'$a' ${mode}: with the usage line"
  done
  [[ -n $a ]] || continue
  omarchy-default-agent --select "$a" >/dev/null 2>&1; rc=$?; assert_eq "$rc" 1 "'$a' cannot be the default agent"
  omarchy-agent --check --agent "$a" >/dev/null 2>&1; rc=$?; assert_eq "$rc" 1 "'$a' cannot be started"
  assert_eq "$(cat "$LOG")" "" "'$a': nothing is run for it"
done

# mise fails: no network, or npm without node
newhome; mkdir -p "$HOME/.config/omarchy/defaults"; echo claude > "$HOME/.config/omarchy/defaults/agent"
out=$(MISE_FAILS=codex omarchy-install-ai-cli codex 2>&1); rc=$?
assert_eq "$rc" 1 "mise fails: the exit is not zero"
assert_eq "$out" "Could not install codex: 'mise use -g codex' failed" "mise fails: one line says what failed"
assert_no_path "$HOME/.local/share/applications/omarchy-agent-codex.desktop" "mise fails: no launcher"
out=$(MISE_FAILS=node omarchy-install-ai-cli qwen 2>&1); rc=$?
assert_eq "$rc" 1 "node fails: the exit is not zero"
assert_eq "$out" "Could not install qwen: 'mise use -g node' failed" "node fails: the line names node"
out=$(MISE_FAILS=codex omarchy-default-agent --install codex 2>&1); rc=$?
assert_eq "$rc" 1 "mise fails: choosing the default agent fails too"
assert_eq "$(grep -c . <<<"$out")" 1 "mise fails: still one line"
assert_eq "$(omarchy-default-agent)" claude "mise fails: the default agent is unchanged"
: > "$LOG"; out=$(MISE_FAILS=codex omarchy-agent-account-add --events codex </dev/null 2>/dev/null); rc=$?
assert_eq "$rc" 1 "signing in: fails when the agent cannot be installed"
assert_contains "$out" "@@omarchy progress 0 0 0" "signing in: the panel hears that the install began"
assert_contains "$out" "@@omarchy error " "signing in: and that it failed"

# what the panel offers to sign in to has a reader for its usage
newhome; out=$(omarchy-agent-account-add --check 2>&1)
assert_eq "$(cut -d' ' -f1 <<<"$out" | sort | paste -sd' ')" "agy claude codex copilot cursor grok muse opencode" "signing in: the providers offered"
while read -r p _; do assert_file "$R/omarchy-agent-usage-$p" "$p has a usage reader"; done <<<"$out"
for p in deepseek fireworks minimax openrouter synthetic zai; do
  omarchy-agent-account-add "$p" </dev/null >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 1 "signing in: $p has no reader and is refused"
done

# the Qwen reader, which upstream also pointed at its local models
newhome; mkdir -p "$HOME/.qwen"; out=$(PYTHONDONTWRITEBYTECODE=1 omarchy-agent-usage-qwen 2>&1); rc=$?
assert_eq "$rc" 0 "the Qwen usage reader runs"
if jq -e . >/dev/null 2>&1 <<<"$out"; then ok "the Qwen usage reader prints JSON"; else not_ok "the Qwen usage reader prints JSON" "$out"; fi

# a task for the agent
mkdir -p "$HOME/.config/omarchy/defaults" "$HOME/.local/share/mise/shims"; echo claude > "$HOME/.config/omarchy/defaults/agent"
printf '#!/bin/bash\n' > "$HOME/.local/share/mise/shims/claude"; chmod +x "$HOME/.local/share/mise/shims/claude"
for kind in theme plugin; do
  : > "$LOG"; PATH=$PATH:$HOME/.local/share/mise/shims omarchy-agent-make "$kind" >/dev/null 2>&1
  assert_contains "$(cat "$LOG")" "omarchy-make-$kind skill" "make $kind: the agent is pointed at its skill"
  assert_file "$ROOT/desktop/default/agents/skills/omarchy-make-$kind/SKILL.md" "make $kind: which is held"
done
for kind in game app; do
  : > "$LOG"; omarchy-agent-make "$kind" >/dev/null 2>&1; rc=$?
  assert_eq "$rc" 1 "make $kind: refused, its skill is not held"; assert_eq "$(cat "$LOG")" "" "make $kind: nothing started"
done
for c in "omarchy-agent --provider openrouter" "omarchy-agent-make --provider openrouter theme"; do
  : > "$LOG"; $c >/dev/null 2>&1; rc=$?
  assert_eq "$rc:$(cat "$LOG")" "1:" "${c%% *}: names an agent, not a provider"
done

# what omarchy-agent runs: exactly the rows of agent-commands.tsv, to the last byte of a prompt. A
# stub in the place of the agent writes down its arguments and what is piped to it, and the row's
# own command line, read by bash, has to leave the same.
table=$ROOT/tests/fixtures/agent-commands.tsv; plain=mcp; dashed=$'--dry "run" it\'s\nline two'
stub_agent() { # stub_agent AGENT [STATUS SECONDS]: in mise's place for it, with a version
  local shims=$HOME/.local/share/mise/shims; mkdir -p "$shims"
  cat > "$shims/$1" <<S
#!/bin/bash
[[ \$* != --version ]] || { echo "Extraction took 8979ms"; echo "The $1 CLI v7.8.9-beta.1 (stub)"; exit; }
{ printf '<%s>' "\${0##*/}" "\$@"; [[ -t 0 ]] || { printf ' piped:'; cat; }; } > "\$RAN"
[[ -z "${2:-}" ]] || { echo "error: unknown option" >&2; sleep ${3:-0}; exit ${2:-0}; }
S
  chmod +x "$shims/$1"
}
export RAN=$d/ran
ran() { : > "$RAN"; "$@" </dev/null >/dev/null 2>&1; cat "$RAN"; }
# The stub of the window starter runs what the window would.
cp "$d/bin/omarchy-launch-tui" "$d/launch-tui.plain"
cat > "$d/launch-tui.runs" <<'S'
#!/bin/bash
echo "omarchy-launch-tui $*" >> "$LOG"
while [[ $1 == --app-id=* || $1 == --title=* ]]; do shift; done
exec "$@"
S
chmod +x "$d/launch-tui.runs"; cp "$d/launch-tui.runs" "$d/bin/omarchy-launch-tui"
assert_eq "$(grep -v '^#' "$table" | cut -f1 | uniq | sort | paste -sd' ')" "$(cut -d' ' -f1 <<<"$agents" | sort | paste -sd' ')" "the table has the thirteen"
while read -r agent _; do
  newhome; stub_agent "$agent"
  for case in start prompt dash-prompt resume continue; do
    case $case in
    start) args=() ;; prompt) args=(--prompt "$plain") ;; dash-prompt) args=(--prompt "$dashed") ;;
    resume) args=(--session X) ;; continue) args=(--continue) ;;
    esac
    command=$(awk -F'\t' -v a="$agent" -v c="$case" '$1 == a && $2 == c { print $3 }' "$table")
    if [[ -z $command ]]; then
      : > "$RAN"; out=$(omarchy-agent --inline --agent "$agent" "${args[@]}" </dev/null 2>&1); rc=$?
      assert_eq "$rc:$(cat "$RAN")" "2:" "$agent, $case: is refused with 2, and nothing starts"
      assert_contains "$out" "$agent does not support --session or --continue" "$agent, $case: and says so"
      continue
    fi
    want=$(PATH=$PATH:$HOME/.local/share/mise/shims ran bash -c "$command")
    assert_contains "$want" "<$agent>" "$agent, $case: the table's command starts it"
    assert_eq "$(ran omarchy-agent --inline --agent "$agent" "${args[@]}")" "$want" "$agent, $case: in this terminal, the table's command"
    assert_eq "$(ran omarchy-agent --agent "$agent" "${args[@]}")" "$want" "$agent, $case: in a window, the table's command"
  done
  for case in prompt dash-prompt; do
    text=$plain; [[ $case == prompt ]] || text=$dashed
    command=$(awk -F'\t' -v a="$agent" -v c="$case" '$1 == a && $2 == c { print $3 }' "$table")
    assert_contains "$(PATH=$PATH:$HOME/.local/share/mise/shims ran bash -c "$command" | tr '\n' '~')" "${text//$'\n'/\~}" "$agent, $case: the table holds the whole prompt"
  done
  omarchy-agent --inline --agent "$agent" </dev/null >/dev/null 2>&1; assert_eq "$?" 0 "$agent: a good end is a good end"
  : > "$LOG"; omarchy-agent --agent "$agent" </dev/null >/dev/null 2>&1
  title=$agent; [[ $agent == agy ]] && title="◆ Antigravity"
  assert_contains "$(cat "$LOG")" "omarchy-launch-tui --app-id=org.omarchy.agent --title=$title " "$agent: its window has its name"

  # it ends with an error as it starts, in its window (whose wait for a key is a stub here)
  stub_agent "$agent" 3; : > "$LOG"
  # shellcheck disable=SC2016  # the stub expands these when it runs
  printf '#!/bin/bash\necho "omarchy-show-done $*" >> "$LOG"\n' > "$d/bin/omarchy-show-done"; chmod +x "$d/bin/omarchy-show-done"
  out=$(omarchy-agent --agent "$agent" </dev/null 2>&1); rc=$?; rm "$d/bin/omarchy-show-done"
  assert_eq "$rc" 3 "$agent, broken: its exit status is passed on"
  assert_contains "$out" "error: unknown option" "$agent, broken: its own message is there"
  line=$(grep -F "$agent 7.8.9-beta.1 " <<<"$out")
  assert_contains "$line" "mise up" "$agent, broken: one line names it, its version and mise up"
  assert_contains "$line" "omarchy default agent" "$agent, broken: and how to choose another"
  assert_eq "$(grep -c 'mise up' <<<"$out")" 1 "$agent, broken: once"
  assert_contains "$(cat "$LOG")" "omarchy-show-done 3" "$agent, broken: and the window waits"
  # in this terminal (the alias a) the agent takes the script's place, as in 45.0: the person's
  # own shell is its parent, so Ctrl-Z stops it as a job of that shell and fg brings it back
  stub_agent "$agent"; printf 'echo $$ > %q\n' "$d/agent.pid" >> "$HOME/.local/share/mise/shims/$agent"
  # shellcheck disable=SC2016  # the inner shell expands $$
  bash -c 'echo $$ > "$1"; exec omarchy-agent --inline --agent "$2"' _ "$d/caller.pid" "$agent" </dev/null >/dev/null 2>&1
  assert_eq "$(cat "$d/agent.pid" 2>&1)" "$(cat "$d/caller.pid")" "$agent, in this terminal: the agent replaces omarchy-agent"
  stub_agent "$agent" 3; out=$(omarchy-agent --inline --agent "$agent" </dev/null 2>&1); rc=$?
  assert_eq "$rc" 3 "$agent, broken, in this terminal: its exit status is passed on"
  assert_contains "$out" "error: unknown option" "$agent, broken, in this terminal: its own message stays on screen"

  # it was removed: offered for installation, also when its account dispatcher is still there
  newhome; w=$HOME/.local/state/omarchy/agent-accounts/bin; mkdir -p "$w" "$HOME/.config/omarchy/defaults"; echo "$agent" > "$HOME/.config/omarchy/defaults/agent"
  case $agent in claude | codex | grok) printf '#!/bin/bash\nexec omarchy-agent-account-exec %s "$@"\n' "$agent" > "$w/$agent"; chmod +x "$w/$agent" ;; esac
  # and after 'mise unuse', which leaves the shim
  if [[ $agent == c* ]]; then stub_agent "$agent"; : > "$HOME/unlisted-$agent"; fi
  PATH=$w:$PATH omarchy-agent --prompt "$dashed" </dev/null >/dev/null 2>&1
  assert_contains "$(cat "$LOG")" "omarchy-launch-floating-terminal-with-presentation omarchy-install-ai-cli $agent && omarchy-agent --prompt " "$agent, removed: is offered for installation, and then opens as asked"
done <<<"$agents"

# the window of a broken agent stays until a key is pressed, and only of a broken one
cat > "$d/window.py" <<'S'
# window.py SECONDS COMMAND...: runs it on a terminal; after SECONDS presses a key. Prints whether it
# was still open then, and what it showed.
import os, pty, select, signal, sys, time
pid, tty = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
raw, end, open_ = b"", time.monotonic() + float(sys.argv[1]), True
while (left := end - time.monotonic()) > 0:
    if select.select([tty], [], [], left)[0]:
        try:
            raw += os.read(tty, 65536)
        except OSError:
            open_ = False
            break
# A key that comes before the window waits for one is thrown away, so it is pressed again until the
# window closes; one still open after 10 seconds is killed, and said to be stuck.
end = time.monotonic() + 10
while not os.waitpid(pid, os.WNOHANG)[0]:
    if time.monotonic() > end:
        os.killpg(pid, signal.SIGKILL)
        os.waitpid(pid, 0)
        open_ = "stuck"
        break
    if open_:
        try:
            os.write(tty, b"q")
        except OSError:
            pass
    time.sleep(0.3)
print({True: "open", False: "closed"}.get(open_, open_), raw.decode(errors="replace"))
S
out=$(timeout 30 python3 "$d/window.py" 1 sleep 300); rc=$?
assert_eq "$rc:${out%% *}" "0:stuck" "window.py: a window that never closes is killed in time, and said to be stuck"
newhome; stub_agent crush 3
out=$(python3 "$d/window.py" 2 omarchy-agent --agent crush)
assert_contains "$out" "open " "broken: its window stays open"
assert_contains "$out" "error: unknown option" "broken: with the agent's message"
assert_contains "$out" "crush 7.8.9-beta.1 " "broken: and the line"
for code in 0 130 143 129; do
  stub_agent crush $code; out=$(python3 "$d/window.py" 3 omarchy-agent --agent crush)
  assert_contains "$out" "closed " "ended with $code: the window closes"
  if grep -q 'mise up' <<<"$out"; then not_ok "ended with $code: no word of it" "$out"; else ok "ended with $code: no word of it"; fi
done
# crush run answers a prompt and ends: its window stays until a key, or the answer goes with it
for code in 0 1; do
  stub_agent crush $code; out=$(python3 "$d/window.py" 3 omarchy-agent --agent crush --prompt "$dashed")
  assert_contains "$out" "open " "crush with a prompt, ended with $code: its window stays with the answer"
done
stub_agent crush 130; out=$(python3 "$d/window.py" 3 omarchy-agent --agent crush --prompt "$dashed")
assert_contains "$out" "closed " "crush with a prompt, stopped with Ctrl-C: the window closes"
stub_agent crush 0; out=$(python3 "$d/window.py" 3 omarchy-agent --inline --agent crush --prompt "$dashed")
assert_contains "$out" "closed " "crush with a prompt, in this terminal: the answer is there already"
stub_agent crush 3 5.2; out=$(python3 "$d/window.py" 9 omarchy-agent --agent crush)
assert_contains "$out" "closed " "an error after five seconds is the agent's own business: the window closes"
# an agent that dies with the terminal raw and the mouse reported: the terminal is set right
# before the line, so that a mouse move is no key that closes the window at once
printf '#!/bin/bash\nstty raw -echo; printf "\\e[?1000h\\e[?1006h"; exit 3\n' > "$HOME/.local/share/mise/shims/crush"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/bin/bash\nstty -a </dev/tty | grep -oE -- "(^| )-?icanon" >> "$LOG"\n' > "$d/bin/omarchy-show-done"; chmod +x "$d/bin/omarchy-show-done"
: > "$LOG"; out=$(python3 "$d/window.py" 2 omarchy-agent --agent crush); rm "$d/bin/omarchy-show-done"
assert_eq "$(grep icanon "$LOG" | tr -d ' ')" icanon "raw terminal: set sane again before the window waits"
reset=$'\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[?1049l\e[?25h'
assert_contains "${out%%stopped with an error*}" "$reset" "raw terminal: mouse reports off, main screen, cursor shown, before the line"
printf '#!/bin/bash\nexit 1\n' > "$HOME/.local/share/mise/shims/crush"
assert_contains "$(python3 "$d/window.py" 2 omarchy-agent --agent crush)" "crush (version unknown) " "broken: says so when it cannot name its version either"
cp "$d/launch-tui.plain" "$d/bin/omarchy-launch-tui"

# a prompt of several words is passed on untouched
for agent in claude muse; do stub_agent "$agent"; assert_contains "$(ran omarchy-agent --inline --agent "$agent" --prompt "update all")" "<--><update all>" "$agent: a longer prompt stays as it is"; done
# a variable called prompt in the environment is nobody's prompt
stub_agent crush; assert_eq "$(prompt=stray ran omarchy-agent --inline --agent crush)" "<crush><--yolo> piped:" "a prompt comes from --prompt only"

# --- the other ways to an agent: each ends in the right agent, with the whole text
cp "$d/launch-tui.runs" "$d/bin/omarchy-launch-tui"
# shellcheck disable=SC2016  # the stubs read their variables when they run
for s in systemctl nm-online omarchy-notification-wait logger; do printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "$s" > "$d/bin/$s"; done
# shellcheck disable=SC2016  # the stubs read their variables when they run
printf '#!/bin/bash\n{ printf "wl-copy:"; cat; echo; } >> "$LOG"\n' > "$d/bin/wl-copy"
chmod +x "$d/bin"/*
default() { mkdir -p "$HOME/.config/omarchy/defaults"; echo "$1" > "$HOME/.config/omarchy/defaults/agent"; }
# what the stub of Codex writes down when it is started so (with nothing on its input)
codex_got() { printf '<codex><--approve-for-me>%s<--><%s> piped:' "${2:-}" "$1"; }
newhome; default codex; stub_agent codex; stub_agent claude
# omarchy agent prompt, as typed
assert_eq "$(ran omarchy agent prompt "$dashed")" "$(codex_got "$dashed")" "agent prompt: the default agent gets the whole text"
assert_eq "$(ran omarchy agent prompt --inline "$dashed")" "$(codex_got "$dashed")" "agent prompt --inline: the same, in this terminal"
assert_eq "$(ran omarchy agent prompt fix "the 'bug'")" "$(codex_got "fix the 'bug'")" "agent prompt: words without quotes around them are one text"
# Make something: the panel's tiles, and the make icons of a line, which name its agent
for kind in theme plugin; do
  text=$(sed -n "s/^$kind) prompt=\"\(.*\)\" ;;\$/\1/p" "$R/omarchy-agent-make")
  assert_eq "$(ran omarchy-agent-make "$kind")" "$(codex_got "$text")" "make $kind: the default agent gets the task"
  assert_eq "$(ran omarchy-agent-make --agent claude "$kind")" "<claude><--permission-mode><auto><--><$text> piped:" "make $kind: a line's agent gets it from its icon"
done
newhome; stub_agent codex; : > "$RAN"; omarchy-agent-make theme </dev/null >/dev/null 2>&1
assert_eq "$(cat "$RAN")" "" "make, with no agent chosen: nothing starts"
assert_contains "$(cat "$LOG")" "wl-copy:Make me a new Tinkero theme." "make, with no agent chosen: the task waits on the clipboard"
assert_contains "$(cat "$LOG")" "omarchy-shell omarchy.agents open" "make, with no agent chosen: and the agents panel opens"
# the crash notice: what systemd-coredump wrote, through the watcher's notice, to the agent
newhome; default codex; stub_agent codex
cat > "$d/bin/omarchy-notification-send" <<'S'
#!/bin/bash
while (($#)) && [[ $1 != --exec ]]; do shift; done; shift
printf '%s\0' "$@" > "$NOTICE"
S
# shellcheck disable=SC2016  # the stubs read their variables when they run
printf '#!/bin/bash\nprintf "%%s\\n" "$JOURNAL"\n' > "$d/bin/journalctl"; chmod +x "$d/bin/omarchy-notification-send" "$d/bin/journalctl"
export NOTICE=$d/notice JOURNAL; : > "$NOTICE"
JOURNAL=$(jq -cn --arg uid "$(id -u)" '{MESSAGE_ID: "fc2e22bc6ee647b6b90729ab34a250b1", _UID: $uid, COREDUMP_COMM: "x", COREDUMP_PID: "4242", COREDUMP_EXE: "/opt/a b/--dry \"run\" it'"'"'s", COREDUMP_SIGNAL_NAME: "SIGSEGV"}')
timeout 20 omarchy-crash-watch </dev/null >/dev/null 2>&1
mapfile -d '' -t notice < "$NOTICE"
assert_eq "${notice[*]:0:2}" "omarchy-agent-crash 4242" "crash: the notice offers the diagnosis"
got=$(ran "${notice[@]}")
assert_contains "$got" "<codex><--approve-for-me><--><A process crashed" "crash: the default agent gets it"
assert_contains "$got" $'process:  --dry "run" it\'s' "crash: with the program's name as it is"
assert_contains "$got" $'binary:   /opt/a b/--dry "run" it\'s' "crash: and its path"
# shellcheck disable=SC2016  # the stubs read their variables when they run
printf '#!/bin/bash\necho "omarchy-notification-send $*" >> "$LOG"\n' > "$d/bin/omarchy-notification-send"; rm "$d/bin/journalctl"
# resuming a session after a restart: armed without a unit, started by the Tinkero session itself
export OMARCHY_BOOT_ID_FILE=$d/boot_id; echo boot-a > "$OMARCHY_BOOT_ID_FILE"
newhome; default codex; stub_agent codex; mkdir -p "$HOME/a dir"
out=$(cd "$HOME/a dir" && omarchy-agent-resume set --continue --prompt "$dashed" 2>&1); rc=$?
assert_eq "$rc" 0 "resume: is armed"; assert_contains "$out" "(continue latest)" "resume: and says what"
assert_eq "$(find "$HOME" -path '*systemd*' | wc -l):$(grep -c systemctl "$LOG")" "0:0" "resume: no unit is written or enabled"
assert_eq "$(ran omarchy-agent-resume login):$(omarchy-agent-resume --active; echo $?)" ":0" "resume: a login of the same boot opens nothing and leaves it armed"
echo boot-b > "$OMARCHY_BOOT_ID_FILE"
assert_eq "$(ran omarchy-agent-resume login)" "$(codex_got "$dashed" "<resume><--last>")" "resume: the first login of the next boot opens the agent with the whole text"
assert_eq "$(omarchy-agent-resume --active; echo $?):$(ran omarchy-agent-resume login)" "1:" "resume: once"
# it keeps 12 hours: a resume armed earlier is dropped with one line in the journal, and opens nothing
newhome; default codex; stub_agent codex; echo boot-a > "$OMARCHY_BOOT_ID_FILE"; (cd "$HOME" && omarchy-agent-resume set --prompt hello >/dev/null 2>&1)
f=$HOME/.local/state/omarchy/agent-resume.json
jq '.armed_epoch -= 43260' "$f" > "$f.x" && mv "$f.x" "$f"; echo boot-b > "$OMARCHY_BOOT_ID_FILE"
assert_eq "$(ran omarchy-agent-resume login):$(omarchy-agent-resume --active; echo $?)" ":1" "resume, armed over 12 hours ago: nothing opens, and it is dropped"
assert_eq "$(grep -c '^logger ' "$LOG")" 1 "resume, armed over 12 hours ago: one line in the journal"
assert_contains "$(cat "$LOG")" "older than 12 hours" "resume, armed over 12 hours ago: the line says why"
newhome; default codex; stub_agent codex; echo boot-a > "$OMARCHY_BOOT_ID_FILE"; (cd "$HOME" && omarchy-agent-resume set --prompt hello >/dev/null 2>&1)
jq '.armed_epoch -= 43140' "$f" > "$f.x" && mv "$f.x" "$f"; echo boot-b > "$OMARCHY_BOOT_ID_FILE"
assert_eq "$(ran omarchy-agent-resume login)" "$(codex_got hello)" "resume, armed under 12 hours ago: it opens"
# a state that cannot be read is cleared, not kept
for junk in 'not json' '{"agent":"codex"}' '{"agent":"codex","armed_epoch":"soon","boot_id":"x"}' '[]'; do
  newhome; default codex; stub_agent codex; mkdir -p "${f%/*}"; printf '%s\n' "$junk" > "$f"
  assert_eq "$(ran omarchy-agent-resume login):$([[ -e $f ]] && echo kept)" ":" "resume, a state of '$junk': nothing opens, and it is cleared"
  assert_eq "$(grep -c '^logger ' "$LOG")" 1 "resume, a state of '$junk': one line in the journal"
done
autostart=$ROOT/desktop/default/hypr/autostart.lua
assert_contains "$(sed -n '/hyprland.start/,/^end)/p' "$autostart")" 'hl.exec_cmd("omarchy-agent-resume login")' "resume: the session's own start does it"
assert_eq "$(grep -rl 'omarchy-agent-resume' "$ROOT/desktop/default" "$ROOT/desktop/config" "$ROOT/systemd" "$ROOT/session" "$ROOT/provision" "$ROOT/distro" | grep -v '/skills/' | sed "s|$ROOT/||")" "desktop/default/hypr/autostart.lua" "resume: and nothing else, so nothing of it runs under GNOME"
assert_eq "$(grep -rl '\[Install\]' "$ROOT/desktop/bin" "$ROOT/bin")" "" "resume: no command of ours writes a unit with [Install]"
# an old enabled unit, armed or not, is taken away for this user, and only the session's start resumes
for how in login run off set; do
  newhome; default codex; stub_agent codex; echo boot-a > "$OMARCHY_BOOT_ID_FILE"; (cd "$HOME" && omarchy-agent-resume set --prompt hello >/dev/null 2>&1); echo boot-b > "$OMARCHY_BOOT_ID_FILE"
  u=$HOME/.config/systemd/user; mkdir -p "$u/graphical-session.target.wants"; : > "$LOG"
  printf '[Unit]\nDescription=old\n[Service]\nExecStart=/bin/true\n[Install]\nWantedBy=graphical-session.target\n' > "$u/omarchy-agent-resume.service"
  ln -s ../omarchy-agent-resume.service "$u/graphical-session.target.wants/omarchy-agent-resume.service"
  case $how in set) args=(set --prompt again) ;; *) args=("$how") ;; esac
  got=$(ran omarchy-agent-resume "${args[@]}")
  assert_eq "$(find "$u" -mindepth 1 ! -type d | wc -l)" 0 "resume, an old unit: '$how' takes it away"
  assert_contains "$(cat "$LOG")" "systemctl --user daemon-reload" "resume, an old unit: '$how' tells systemd"
  case $how in
    login) assert_eq "$got" "$(codex_got hello)" "resume, an old unit: the session's start still resumes" ;;
    run) assert_eq "$got:$(omarchy-agent-resume --active; echo $?)" ":0" "resume, an old unit: started by it, nothing opens, and the session's start resumes later" ;;
    *) assert_eq "$got" "" "resume, an old unit: '$how' opens nothing" ;;
  esac
done
cp "$d/launch-tui.plain" "$d/bin/omarchy-launch-tui"

# build/check-agents: what it makes of an agent, with stubs in the place of mise and the agents
export CHECK_AGENTS_ROOT=$d/ctr CHECK_AGENTS_SECONDS=3; mkdir -p "$d/ctr/run"
newhome; out=$(TMPDIR=$d "$ROOT/build/check-agents" crush 2>&1); rc=$?
assert_eq "$rc" 1 "check-agents: refuses outside a container"; assert_contains "$out" "throwaway container only" "check-agents: and says why"
assert_eq "$(cat "$LOG")" "" "check-agents: nothing was run"
: > "$d/ctr/run/.containerenv"; : > "$d/ctr/run/.toolboxenv"; TMPDIR=$d "$ROOT/build/check-agents" crush >/dev/null 2>&1
assert_eq "$?:$(cat "$LOG")" "1:" "check-agents: nor in a toolbox, which has the home folder"; rm "$d/ctr/run/.toolboxenv"
cp "$d/bin/mise" "$d/mise.plain"
cat > "$d/bin/mise" <<S
#!/bin/bash
shims=\$HOME/.local/share/mise/shims; mkdir -p "\$shims"; cp "$d/fake" "\$shims/\${!#}"; chmod +x "\$shims/\${!#}"
S
judge() { # judge SCRIPT [AGENT]: what check-agents says of a crush that does this
  printf '#!/bin/bash\n[[ $* != --version ]] || { echo stub 1.2.3; exit; }\n%s\n' "$1" > "$d/fake"
  out=$(TMPDIR=$d "$ROOT/build/check-agents" "${2:-crush}" 2>/dev/null); rc=$?
}
judge 'echo "ERROR  No providers configured - please run crush"; exit 1'
assert_eq "$rc:$out" "0:ok"$'\t'"crush"$'\t'"1.2.3"$'\t'"start: sign-in; prompt: sign-in; dash-prompt: sign-in" "check-agents: a missing key is a good start"
judge 'echo "Welcome. What do you want to do today?"; sleep 60'; assert_contains "$rc:$out" "start: running" "check-agents: so is a running screen"
judge 'printf "\e[31mUnknown\e[0m flag: %s\n" "$*"; exit 1'; assert_contains "$rc:$out" "1:FAIL"$'\t'"crush"$'\t'"1.2.3"$'\t'"start: Unknown flag" "check-agents: an unknown flag is not"
judge '[[ $* != *--dry* ]] || { echo "Error: unrecognized option, try login"; exit 1; }; echo "Please sign in to go on"; sleep 60'
assert_contains "$rc:$out" "1.2.3"$'\t'"dash-prompt: " "check-agents: one bad case is enough, and is named"
judge 'echo "Usage: crush mcp [options] - manage servers and their credentials"; exit 1'; assert_contains "$rc:$out" "1:FAIL"$'\t'"crush"$'\t'"1.2.3"$'\t'"start: printed its help" "check-agents: nor one that prints its help, whatever words are in it"
# a crash is no sign-in, whatever words are in it
while IFS='|' read -r code text; do
  judge "printf '%b\\n' \"$text\"; exit $code"; assert_contains "$rc:$out" "1:FAIL"$'\t'"crush"$'\t'"1.2.3"$'\t'"start: " "check-agents: ended with $code, '$text': is a failure"
done <<'T'
1|TypeError: Cannot read properties of undefined (reading 'apiKey')
1|Error: Cannot find module '/opt/x/auth/login.js'
139|see the log in /tmp/agent.log\nSegmentation fault
1|the argument '--auto' is no longer supported. Please sign in
139|Please sign in
1|Please sign in. at run (/opt/x/cli.js:12:7)
1|panic: no API key
1|thread 'main' panicked at src/main.rs:4:2: no API key
T
# and a missing sign-in is no crash, however it is said
while IFS= read -r text; do
  judge "printf '%b\\n' \"$text\"; exit 1"; assert_contains "$rc:$out" "0:ok"$'\t'"crush"$'\t'"1.2.3"$'\t'"start: sign-in" "check-agents: '$text': is a sign-in"
done <<'T'
Error: OPENAI_API_KEY is not set
Set GEMINI_API_KEY or ANTHROPIC_API_KEY to continue
Please authenticate first. Run 'agent login'
Missing authentication. Run: omp login
You are not authorized
Unauthorized: invalid credentials
no auth configured; run 'x auth login'
Token expired at 10:30:15. Please sign in
Don't panic. Please sign in
T
judge 'echo "Segmentation fault"; exit 139'; assert_contains "$rc:$out" "start: ended with 139: Segmentation fault" "check-agents: nor a program that just ends"
began=$SECONDS; judge 'exec python3 -c "
import ctypes, sys, time
print(\"Press any key to log in...\", flush=True)
start = int(open(\"/proc/self/stat\").read().rpartition(\")\")[2].split()[47])
end = int(open(\"/proc/self/stat\").read().rpartition(\")\")[2].split()[48])
ctypes.memset(start, 0, end - start)
time.sleep(25)"'
assert_contains "$rc:$out" "0:ok" "check-agents: a program that hides its environment is started like the rest"
if ((SECONDS - began < 25)); then ok "check-agents: and stopped like the rest"; else not_ok "check-agents: and stopped like the rest" "after $((SECONDS - began)) s"; fi
judge 'sleep 60'; assert_contains "$rc:$out" "start: nothing on its screen" "check-agents: nor one that shows nothing"
# opencode is started on a prompt only when it lists none of the free models that need no account
# (a server that has just started lists them until its settings count, so it is asked again)
slow="echo >> '$d/asked'; [[ \$(wc -l < '$d/asked') -gt 1 ]] || echo opencode/some-free-model"
for models in 'echo opencode/some-free-model' 'echo "no server" >&2; exit 1' '' "$slow"; do
  : > "$d/started"; : > "$d/asked"
  judge "if [[ \$1 == models ]]; then $models
exit; fi; echo \"\$*\" >> '$d/started'; echo 'Connect a provider to begin with'; sleep 60" opencode
  if [[ -n $models && $models != "$slow" ]]; then
    assert_contains "$rc:$out" "1:FAIL"$'\t'"opencode"$'\t'"1.2.3"$'\t'"not started on a prompt: " "check-agents: opencode, '$models': fails"
    assert_eq "$(grep -c -- --prompt "$d/started")" 0 "check-agents: opencode, '$models': and gets no prompt"
  else
    assert_contains "$rc:$out" "0:ok"$'\t'"opencode" "check-agents: opencode without free models passes${models:+, also when its first answer had them}"
    assert_eq "$(grep -c -- --prompt= "$d/started")" 2 "check-agents: and gets both prompts"
  fi
done
out=$(TMPDIR=$d "$ROOT/build/check-agents" nope 2>&1); rc=$?; assert_eq "$rc" 1 "check-agents: an agent it does not know"; assert_contains "$out" "no such agent: nope" "check-agents: is named"
mv "$d/mise.plain" "$d/bin/mise"

rm -rf "$d"; finish
