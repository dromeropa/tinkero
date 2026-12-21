# The agents

Tinkero offers thirteen coding agents. Each is somebody else's program, with its own account, terms
and prices. mise installs it into your home folder, without root, when you choose it from the menu
(Install > AI > CLI) or run `omarchy install ai cli NAME`. Tinkero comes without one.

## How each one starts, and what it may then do

Tinkero starts an agent so that it works on its own. Most then run commands, change files and use
the network **without asking you**, with everything your user account can reach. What needs the
administrator still asks for your password. This is how they start from the key, the menu and
`omarchy agent`. Type an agent's own name in a terminal to start it with its own settings instead.

| Agent | Command | What that allows |
|---|---|---|
| Pi (`pi`) | `pi` | Everything. Pi has no question to skip: it asks before nothing |
| omp (`omp`) | `omp --auto-approve` | Every tool runs without asking |
| opencode (`opencode`) | `opencode --auto` | Everything that your opencode settings do not forbid |
| Claude Code (`claude`) | `claude --permission-mode auto` | Runs without asking; a safety check at Anthropic looks at its actions and can stop one |
| Codex (`codex`) | `codex --approve-for-me` | Works in Codex's sandbox, which lets it write in the folder it was started in; a reviewer of its own, not you, decides on requests to go beyond it |
| Crush (`crush`) | `crush --yolo`, and `crush run` for a prompt | No questions; Crush still blocks commands it holds for dangerous |
| Grok Build (`grok`) | `grok --permission-mode bypassPermissions` | Everything, without asking |
| Antigravity (`agy`) | `agy --dangerously-skip-permissions` | Every tool runs without asking |
| Copilot (`copilot`) | `copilot --allow-all` | Every tool, every path and every address |
| Muse Code (`muse`) | `muse --approval-mode never` | No questions; Muse's own sandbox stays on |
| Cursor (`cursor-agent`) | `cursor-agent --yolo --trust` | Every command runs without asking, and the folder counts as trusted |
| Qwen Code (`qwen`) | `qwen --yolo` | Every action is accepted |
| Amp (`amp`) | `amp --dangerously-allow-all` | Every command runs without asking |

This is what the programs say of their flags, in the versions of December 2026. The exact commands,
with a prompt and for going on with a session, are in
[`agent-commands.tsv`](../../tests/fixtures/agent-commands.tsv). Pi, opencode, Claude Code, Codex
and Antigravity can go on with a session from `omarchy agent` (`--session ID`, `--continue`); for
the others Tinkero has no such start.

Good to know:

- **Web pages.** Tinkero gives Pi two tools of its own: one fetches the web pages that Pi asks for,
  the other sends Pi's searches to Exa. A page can hold text meant to mislead an agent, and Pi asks
  before nothing. Tinkero itself never puts fetched text into a prompt. Two of its skills do send
  the agent to the web: the one for a theme has it download pictures from Wallhaven, which anybody
  can upload to, and look at them, and the one for a plugin has it read a table of icons from
  GitHub. A picture can hold text meant for the agent too.
- **opencode works without an account.** It then uses free models of its maker, which get what you
  type and the files it reads, and it acts on its own there too.
- **omp finds models on your computer,** such as those of Ollama, and may use them.
- **Amp and Crush need their sign-in first.** Start them once without a prompt. Without a sign-in,
  Amp takes the first line of a prompt for the answer to its question whether to log in.

## Where the sign-in is

Every agent signs in by itself, the first time it starts. It keeps the sign-in, not Tinkero:

| Agent | Where |
|---|---|
| Pi | `~/.pi/agent/auth.json` |
| omp | `~/.omp/agent/agent.db` |
| opencode | `~/.local/share/opencode` |
| Claude Code | `~/.claude/.credentials.json` |
| Codex | `~/.codex/auth.json` |
| Crush | `~/.local/share/crush` |
| Grok Build | `~/.grok/auth.json` |
| Antigravity | the keyring; without one, `~/.gemini/antigravity-cli` |
| Copilot | the keyring; without one it asks before it writes to `~/.copilot` |
| Muse Code | `~/.config/muse/auth.json` |
| Cursor | `~/.config/cursor/auth.json` |
| Qwen Code | `~/.qwen` |
| Amp | `~/.local/share/amp` |

Further accounts of Claude Code, Codex and Grok Build, added in the agents panel, are in
`~/.local/state/omarchy/agents/accounts`. Every file here works like a password: do not copy it
into a repository or a message.

Claude Code's running sessions change to the account you choose with their next message; those of
Codex and Grok Build keep theirs until you start them anew. A sign-in replaces an older one only
when it is complete: one that you cancel, or that fails, changes nothing. Signing in as somebody who
is there already renews that account and adds none.

## The default agent

`omarchy default agent` says which one the key, the console and the menu open, and
`omarchy default agent NAME` chooses another, which it installs first if need be, and opens it. The
star in the agents panel chooses one without opening it. If the default agent was
removed, Tinkero installs it again, in a window you can close.

## When an agent does not start

An agent that ends with an error in its first five seconds leaves its window open, with its own
message and a line from Tinkero that names its version. After an update of the agent, the usual
reason is an option that its maker renamed. `mise up` brings newer versions, and
`omarchy default agent NAME` chooses another agent until then. Started with `a` in a terminal, the
agent runs in place of Tinkero's command, so its message stays in that terminal, without Tinkero's
line.

To see which agents still start as Tinkero starts them, run this, with your checkout of Tinkero in
the place of `~/tinkero`. It needs podman, downloads a few gigabytes and takes about half an hour:

```bash
git -C ~/tinkero archive HEAD desktop build/check-agents tests/fixtures/agent-commands.tsv |
podman run --rm -i --add-host opencode.ai:127.0.0.1 registry.fedoraproject.org/fedora:45 bash -c '
  mkdir /src && tar -x -C /src &&
  dnf -y -q install dnf5-plugins && dnf -y copr enable dromero/tinkero &&
  dnf -y -q install mise libatomic git-core jq python3 procps-ng util-linux && useradd -m agents &&
  runuser -u agents -- env HOME=/home/agents /src/build/check-agents'
```

Names after `check-agents` check only those, for example `check-agents claude codex`. It prints one
line per agent: `ok` or `FAIL`, the agent, its version and the reason. Nobody is signed in and
nothing is accepted: every start ends at a sign-in, a missing key or a running screen.

The programs run there without asking and with the network, and what they can read they can send. So
the container gets a copy of the three things the check needs, as last committed, and nothing else:
do not mount the checkout, which holds its history and your own notes, or your home folder. Do not
add `--network=host` either: omp would find the models on your computer. opencode has free models
that need no account, so the check switches them off and gives opencode no prompt while it still
lists one, and `--add-host` keeps it from reaching them.

After a `FAIL`, correct the row in `tests/fixtures/agent-commands.tsv`, then
`desktop/bin/omarchy-agent` until `tests/test-agent-install.sh` passes, and run the check again.
