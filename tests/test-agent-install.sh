#!/bin/bash
# Installing a coding agent: omarchy-install-ai-cli and the commands that call it, in a scratch
# home, with a stub mise that logs its arguments. PATH holds only links to the tools needed, so
# neither the host's mise nor an agent installed on the host is ever found.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); R=$ROOT/desktop/bin; export LOG=$d/log REGISTRY=$ROOT/tests/fixtures/mise-registry.tsv
mkdir -p "$d/bin" "$d/tools"
for t in awk basename bash cat chmod cmp comm cp cut date dirname env find flock grep head id install jq ln ls mkdir mkfifo mktemp mv paste ps python3 readlink rm sed setsid sleep sort stat tail tee timeout touch tr uname wc xargs; do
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

rm -rf "$d"; finish
