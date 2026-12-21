# Agents

One bar icon and one panel for every AI coding subscription on the machine.
The panel is strictly a display: it watches the usage records that
`omarchy-agent-usage-update` writes to `~/.local/state/omarchy/agents/usage/`
and draws whatever appears there. `Panel.qml` owns the bar button and the
popup; `Main.qml` discovers and watches the records (and handles the optional
cross-device aggregation); `Agent.qml` is the per-record file watcher.

## Panel

Every agent you use on one page, as one list of lines in the order you drag
them into: a line per subscription account and per pay-as-you-go provider.

- **Hero** — the agents robot, and a line that rotates through what the
  token counts add up to across every agent: tokens this week and today, the
  most used model, the busiest day, and today's prompts and sessions. Its
  corner has + to add a subscription and >_ to start the default agent.
- **One line per subscription** — an agent with limits, a balance, a plan,
  or accounts to show gets one; local history alone only feeds the hero's
  line. Its mark, name, and plan (the account name or email on hover when known), then a compact line
  per limit window: its meter and the time until it resets (the exact percentage
  on hover). A model-scoped allowance on the same clock (Claude's Fable weekly
  limit) is a tick on that window's meter rather than a line of its own; the
  row's tooltip names it. A lapsed or missing sign-in of an agent the panel
  can add (see Adding a subscription; all but Copilot, whose limits are asked
  with `gh`'s sign-in)
  shows a _Sign-in required_ link that signs that account in again from the
  panel. Any other trouble — a paused token, another agent's sign-in, an
  endpoint that didn't answer — leaves the last known limits on show, with a
  small info mark whose tooltip says why they aren't current and what to do:
  in the first limit row's empty time-left slot when it has no time to show,
  else beside the name. Each meter's tooltip says how old it is. The name,
  account, and plan stop short of the line's controls and shorten to fit.
- **Accounts** — an agent with more than one subscription account (see
  `omarchy agent account`) gets a line for each, read as the agent's name and
  then the account's beside its plan, Claude Work · Max 20x (the email on
  hover), with its own limits. `Main.qml`'s `accountLines` splits the record
  into these; each is keyed by the account's email, or its id without one,
  so a renamed account keeps its place. Click an account's name to rename it
  in place. Only the account in use can turn the bar icon urgent.
- **Default** — each line that can be the default carries a star, filled on
  the default agent (`omarchy default agent`) and, for an agent with several
  accounts, on the account in use. Any other line's star shows while the line
  is hovered or the keyboard is on it, and makes it the default without
  opening it, through `omarchy default agent --select`: starring an account
  also switches to it.
- **Make icons** — the line in use also shows a sparkles icon beside its
  terminal button, which opens into a theme and a plugin icon that start
  that line's agent on the task through `omarchy agent make`, as the
  starter tiles do with the default. They fold back when the line is left.
- **Balance** — prepaid agents show a credit ledger instead of limits: a
  meter that fills as the funded credit is spent, and the remaining credit.
- **Terminal button** — at the end of a line, it opens the harness made for
  that subscription, switching to an account first when it isn't the one in
  use.
- **Desktop app** — on the line in use, a monitor icon beside the terminal
  button opens the subscription's desktop app when it's installed (Claude,
  ChatGPT for Codex, Antigravity, Cursor, OpenCode),
  focusing its window when one is already open. The app keeps its own
  sign-in.
- **Spend** — pay-as-you-go agents show what the account spent in the last
  30 days, a bar a day, or, against a monthly cap when there is one, this
  month's spend as a meter. Hovering a bar lights it up and names its day,
  what it cost, and the tokens it took when they're among the last week's the
  record keeps. Days are the ones the record dates them by (`spend.through`);
  UTC days (`spend.utc`) aren't paired with the local days tokens are counted
  in. An amount added up from this machine's sessions is marked ≈ as an
  estimate.
  A section with a balance shows the balance alone, without the spend.
- **Make something cool** — starter prompts (a new theme or plugin),
  two across, that start the default agent on the task through `omarchy agent make`.
- **Adding a subscription** — the + in the hero's corner swaps the page for
  two blocks, each a large mark four across: _Use a subscription_ (Claude,
  Codex, Grok, Gemini, signed in through Antigravity, Muse, Cursor, Copilot)
  and _Use pay as you go_ (OpenCode, whose one sign-in covers Zen and Go, then
  Amp, Crush, Oh My Pi, Pi, and Qwen Code). The last five sign in inside their
  own CLI: choosing one opens a terminal that installs it, makes it the default
  when there is none, and starts it, and no usage is shown for it beyond what
  its sessions add to the hero's line. The first choice is focused and the hero
  reads Add an agent. The + becomes
  the X that goes back. A further Claude, Codex, or Grok account asks for a
  name first, and Enter signs it in; the others keep one sign-in each, which
  signing in again replaces. The
  panel then runs `omarchy-agent-account-add --events` and follows it: the
  status, the code Grok, Muse, or OpenCode asks you to confirm in the browser,
  a field to paste back the code Gemini's page shows (or Claude's, if its
  page shows one instead of finishing), and a link to
  reopen the sign-in page. Esc or the X stops the login. The browser taking focus may close the panel; the sign-in
  carries on and its result arrives as a notification. Signing in to an
  agent that was hidden from the panel shows it again.
- **Deleting** — Delete (or X) on a line forgets its sign-in through `omarchy agent account remove`, then hides the agent, so a key it still reads from the environment, pi, or omp doesn't bring it back. One of several Claude, Codex, or Grok accounts is only forgotten, its sessions moving to another account first when it's the one in use. Gemini's sign-in is cleared from the keyring and agy's token file, Cursor and Muse run their own logout, and Copilot opens a terminal on its own `/logout`. An agent with no sign-in of its own is only hidden.

The icon is always in the bar. On a machine with no agent yet, the panel is
the blank slate for setting one up: it opens on the same choice of agents,
and the first one signed in that has a harness of its own becomes the default agent if
none was picked. An agent appears once it is enabled in settings and has
recorded usage, on this machine or a synced one; a CLI installed
mid-session shows up at the next refresh. Drop the widget with
`omarchy plugin disable omarchy.agents`.

## Data

Each agent is one JSON record in `~/.local/state/omarchy/agents/usage/`,
written by `omarchy-agent-usage-update`. That command runs one
`omarchy-agent-usage-<agent>` collector per agent; the widget invokes it
on its refresh timer and whenever you ask for a refresh, and picks up any
record that lands in the directory regardless of who wrote it.

Adding an agent needs no QML changes: ship a collector that prints a record of the same shape (the `claude` collector is the reference), built on the plumbing the collectors share in `collectors.py` beside this README, and the panel gains a section. An `assets/<id>.svg` mark is optional, with an `assets/<id>-light.svg` twin if the mark needs a dark variant for light surfaces; the bar glyph stands in when there is none.

| Collector | Limits | Local stats |
|---|---|---|
| `claude` | Anthropic's OAuth usage endpoint (5-hour session, 7-day weekly, and any model-scoped windows) | `~/.claude/projects` transcripts, pi/omp sessions and opencode sessions on an Anthropic provider, plus `stats-cache.json` and `history.jsonl` as fallback |
| `codex` | The Codex app-server's `account/rateLimits/read`, every bucket (general windows plus any model's own), plus an individual spend cap and its reported reset time when present | native Codex CLI session files on the built-in `openai` provider, pi/omp sessions on `openai-codex`, and opencode sessions on the `openai` provider |
| `grok` | The credits endpoint behind Grok's `/usage` view (the billing period's included usage), plus the monthly included quota of a unified-billing account | Each session's `usage.json` (the ledger `grok usage` prints: tokens by model per finished turn, one turn per typed prompt, a fork's copied turns counted once), plus `summary.json` for sessions |
| `cursor` | Cursor's dashboard RPCs: the included total for the billing month, with the auto-model, named-model, and on-demand meters attached to it | the same dashboard RPCs, one call per day for the last week |
| `copilot` | Account-wide AI credit allowance (GitHub quota endpoint, or estimated locally) | the Copilot CLI session store's `assistant_usage_events`, with `~/.copilot/session-state` transcripts as fallback |
| `muse` | The client's key endpoint (session + weekly percents), else local metering only — never estimated | native `muse` CLI session files, with prompt and session counts from its `session-index.db`, plus pi/omp and opencode sessions on the `meta` provider and omp's `muse-code` |
| `agy` | `agy -p /usage --output-format json` when the `agy` CLI is installed and signed in (5-hour and weekly Gemini windows plus any touched Claude/GPT allowance); otherwise Google's Cloud Code API (`loadCodeAssist` and `retrieveUserQuotaSummary`), asked with the sign-in omp, pi, or opencode's Antigravity plugin keeps | `history.jsonl`, `conversation_summaries.db`, and each conversation's `transcript.jsonl` under `~/.gemini/antigravity-cli/` (`AGY_DIR`), plus pi, omp, and OpenClaw sessions on the `google-antigravity` provider and opencode's `antigravity-` models |
| `qwen` | None (neither Qwen Code nor Alibaba publishes a way to read a Coding Plan or Token Plan quota) | Session transcripts under `~/.qwen/projects/*/chats` (`QWEN_HOME`, `QWEN_RUNTIME_DIR`, `advanced.runtimeOutputDir`): billed API responses on Alibaba's routes and typed prompts, plus pi, omp, and opencode sessions on Alibaba's Coding Plan, Token Plan, and Qwen OAuth providers |
| `opencode` | OpenCode Go's usage endpoint (rolling + weekly + monthly), with an API key or the Console session; a key without a Go plan shows local usage alone | pi and omp sessions (profiles included) on the Zen and Go providers, plus opencode's own `message` and `session_message` stores |

Every collector follows the same rules, so the same situation reads the same for every agent: a recent answer is reused for 15 seconds unless refresh is pressed, each credential or account keeps its own last good answer, a failed check keeps it with its age on hover and windows that have since reset back at zero, an answer with a number that cannot be read, or without a limit that the last one had, is such a failed check, an endpoint that can't be reached is retried soon, a collector that breaks leaves the last record marked as old, and an agent the machine doesn't use stays out of the panel. Tokens are counted once, under the provider that bills them: pi, omp, and opencode sessions are split by provider into the matching collector. A pi compaction's usage counts, but omp records only the context's size before and after one, not what its summary request used, so omp's compactions are missing from the tokens. pi and omp sessions are read from every profile, and from `PI_CODING_AGENT_DIR`, `PI_CODING_AGENT_SESSION_DIR`, and a `settings.json` `sessionDir` as well as the defaults when set, a forked session's copied messages once; opencode is read from both its `message` and V2 `session_message` stores in the database `OPENCODE_DB` names, a message migrated into both once and a fork's copied history not at all. A machine with none of an agent's home, CLI, or usage prints an empty record the panel skips; one that has them but no sign-in says it is waiting for one. The sections below cover where each agent's sign-in and data come from.

When `~/.local/state/omarchy/agents/accounts/<claude|codex|grok>.json` registers more than one account, the `claude`, `codex`, and `grok` records also carry `accounts: [{ id, label, email, plan, active, primary, limits, stale, fetchedAt, retryAdvised, usageStatusText, authHelpText }]`, each account probed with its own sign-in (each account caches its own last limits; Codex runs one app-server per account home), and `accountSwitch: { threshold }`. The record's top-level `limits` and `tierLabel` keep describing the active account, and local stats stay one set, since every account shares the primary home's history. After each run, `omarchy-agent-usage-update` hands the fresh limits to `omarchy-agent-account-state alert`, which notifies when the active account crosses its threshold and offers the switch as the notification's click.

### Claude Code

Limits come from Anthropic's OAuth usage endpoint, asked with the access token the Claude Code CLI keeps in `.credentials.json` under `CLAUDE_CONFIG_DIR` (default `~/.claude`); the plan comes from the CLI's profile, else the credentials. Only the CLI refreshes that token, so one left to lapse reads "Limits paused" and keeps the last numbers until Claude Code runs again; a lapsed refresh token reads "Sign-in expired". Without credentials the panel says so and falls back to local stats only.

Local stats come from the CLI's transcripts under `projects/`, falling back to `stats-cache.json` and `history.jsonl` (the cache's days are UTC dates that stop at yesterday, so its daily tokens are approximate and rarely cover today), plus pi and omp sessions (honouring `PI_CODING_AGENT_DIR` and `PI_CODING_AGENT_SESSION_DIR`) and opencode sessions on the `anthropic` provider.

Only what Anthropic served counts here, and the collector that bills the rest counts it by the same rule (`claude_code_owner` in `collectors.py`), with the prompts it answered. Claude Code sends to whatever `ANTHROPIC_BASE_URL` names, and Z.ai, Ollama, MiniMax, DeepSeek, Kimi, OpenRouter, Alibaba's Model Studio ([Qwen](#qwen-code)), Synthetic and Kimchi (`kimchi claudecode`) document pointing it at their own APIs. A transcript doesn't record where it was sent, so while the `env` in `settings.json` (else the environment) points `ANTHROPIC_BASE_URL` at one of those providers' hosts, every reply is that provider's, earlier ones included. Otherwise the model that answered decides: a Claude model is Claude's (through a proxy or a local gateway too), an Ollama `:cloud` tag is Ollama Cloud's, a self-hosted base URL (Ollama's `localhost:11434`) keeps any other model out of every record, and with no override `glm-*` is Z.ai's, `MiniMax-*` MiniMax's, `deepseek-*` DeepSeek's, `kimi-*` and `moonshot*` Kimi's, and `hf:*` and `syn:*` Synthetic's. Any other model with no override (`qwen3-coder`), and any non-Claude model behind a host that can't be placed, counts nowhere. The `stats-cache.json` fallback drops non-Claude models the same way; the other collectors read only the transcripts.

A reply counts once by its message and request ids, across the transcripts a resume or fork copies it into; a `/btw` side question's sidechain replay of its parent's message, a whole copy under a new request id, counts under the parent, while a subagent's own reply counts even when a gateway gave it its parent's message id. A prompt is one a person sent: a main-thread user line that isn't a tool's result, Claude Code's own meta line, a compaction summary, a task notification, a local command's output, or a built-in that runs locally (`/model`, `/clear`, `/compact`, `/exit`, any command Claude Code answers with a `local-command-stdout` or `-stderr` line), plus a prompt typed mid-turn, which Claude Code queues as a `queued_command` attachment; a custom slash command or skill asks the model, and counts. Each counts once by its uuid, which a resumed or forked transcript keeps, so a tool loop's API requests are tokens, not prompts. Some requests have no reply line: a compaction (a `compact_boundary` line records only the context's size), the session title, and side queries such as Haiku's. Some replies are understated: a subagent's reply can be written with only its `message_start` usage (`stop_reason` null, a few output tokens), and its real output never is. Claude Code 2.1.278 and later write `cost-state` lines in some sessions, not all, the running totals per model of a process's cost lineage (its `startTime`, which a resume or `--fork-session` carries on), and what those hold beyond the replies of the lineage's sessions (subagents included) counts too, once per lineage, under the collector that bills that model, on the day of the cost-state that first holds it, not the day of the requests it makes up for. A process still running counts that usage when it next saves its cost, and a session with no cost-state, as every one before 2.1.278 is, has its compactions and understated subagent replies missing from the tokens.

Every collector reading the transcripts shares one index of them, which one brings up to date at a time while the others wait for it and then read it; an index that already holds every transcript as it is is read without waiting.

### Codex

Limits and the plan come from the Codex CLI's own app-server (`codex app-server`, `account/rateLimits/read`), started in each account's home (`CODEX_HOME`, default `~/.codex`) so it answers for that login and refreshes its tokens there. Every rate-limit bucket is read: the general windows, and any model's own allowance shown beside the window of the same span. An individual spend cap, such as a Business seat's, is its own "Spend limit" meter, the share of the cap spent with the reset time the app-server reports, since it names no period; it can come without any rate window. The plan reads as Codex's own `/status` names it (`pro` is Pro 200, `promax` Pro 500, `team` Business), and a plan newer than that table keeps its wire name. A home with no `auth.json` under the file store and no `CODEX_ACCESS_TOKEN` reads "Waiting for auth" without starting the app-server. An API-key login (`auth_mode` `apikey` in `auth.json`, or, with no `auth_mode`, an `OPENAI_API_KEY` there, ChatGPT tokens beside it or not, as Codex itself reads it) has no plan limits to read, so it starts no app-server either and shows local stats alone, with nothing to sign in to.

Each login keeps its last good limits, keyed by the workspace and user in `auth.json` (or the access token); a keyring login can't be told apart and keeps none. A stalled app-server, or one that couldn't reach OpenAI, is retried soon.

Local stats come from native session files on the built-in `openai` provider, pi and omp sessions on `openai-codex` (honouring `PI_CODING_AGENT_DIR` and `PI_CODING_AGENT_SESSION_DIR`), and opencode sessions on `openai`, from both of opencode's message stores and the database `OPENCODE_DB` names. A native session's tokens are its responses: one `token_usage_record` line each from Codex 0.163 on, a remote compaction's included, and before that each `token_count` event's last request. The thread-title requests interactive Codex sends are written to no rollout, so their (small) tokens are missing; `codex exec` sends none. A native session's prompts are the ones typed (a `UserMessage` item, or a legacy rollout's `user_message` event), not the requests that answered them, and a subagent's or guardian's thread types none and starts no session: its tokens count under the session that started it (its `session_id`, else its `parent_thread_id`).

Codex CLI will front any OpenAI-compatible backend — `--oss`, or a custom `model_provider` in `config.toml` aimed at Ollama, LM Studio, or a gateway — and those rollouts sit in the same sessions directory as OpenAI-backed ones. The Codex collector skips a rollout whose first `session_meta.model_provider` names anything but the built-in `openai` provider. Rollouts written before Codex recorded that field carry no provider and still count. A skipped rollout on a `model_providers` entry whose `base_url` is a provider's API (Z.ai, OpenRouter, DeepSeek, Moonshot or Kimi, Alibaba's Model Studio, MiniMax, ollama.com, Synthetic, Kimchi's gateway as `kimchi codex` sets it up) counts under that provider's collector, whatever the entry's id; one on your own hardware nowhere; and one behind a gateway nothing can place nowhere.

Codex also sends the built-in `openai` provider wherever `openai_base_url` in `/etc/codex/config.toml` or `config.toml` says (`OPENAI_BASE_URL` in the environment does nothing), and those rollouts still name only `openai`. While that `openai_base_url` names a provider's API, every built-in rollout counts under that provider's collector instead, earlier ones included. A profile's `<name>.config.toml` applies only to a run given `--profile`, so its `openai_base_url` decides only for the model it sets, when that is neither an OpenAI model nor the one `config.toml` sets: a profile naming a provider's API moves only that model's rollouts. Behind any other base URL OpenAI's own models (`gpt-*` but `gpt-oss`, `*codex*`, `o3`) still count here, since a proxy may forward them to OpenAI; any other model counts nowhere. The current config decides; once the key goes, every built-in rollout is Codex's again.

### Grok

The plan comes from the settings Grok caches in its home (`GROK_HOME`, default `~/.grok`), and the limit from the credits endpoint its own `/usage` view reads, asked with each account's sign-in from `auth.json`. A lapsed access token with a live refresh token is routine: Grok renews it when it starts, so until then the limits read "Limits paused" with the last credits kept stale. A refused sign-in, or one past Grok's 30 days, reads "Sign-in expired". Local stats come from each session's `usage.json` and `summary.json`: a turn is a typed prompt, except in a subagent's session, and the turns a fork copies from its source count once; sessions on disk count Grok as in use even without a sign-in.

### Cursor

Cursor keeps no token counts on disk, so everything comes from the dashboard RPCs the Cursor CLI itself calls, asked with `CURSOR_AUTH_TOKEN`, else, with `CURSOR_API_KEY` exported, the access token the CLI traded that key for (the key itself is never sent), else the sign-in `cursor-agent login` stores in `~/.config/cursor/auth.json`, else the editor's in `~/.config/Cursor/User/globalStorage/state.vscdb` (read-only). A sign-in that has lapsed gives way to the next one that hasn't; with all of them lapsed the limits read "Limits paused" until the CLI or editor renews its token. A machine with Cursor installed but signed in nowhere says it is waiting for a sign-in; one without Cursor stays out of the panel.

The week of tokens is reused for 20 seconds (15 minutes on a near-limit refresh). A failed check keeps the account's last good meters, plan, and week of tokens. Tokens by day and by model cover the last seven local days, one aggregation call per day.

The meters are Cursor's own percentages, so they always agree with the Cursor dashboard. The included total is the Monthly row; the auto-bucket and named model meters and the on-demand budget run on the same billing cycle and show in its tooltip. Spend is never divided into an allowance here: bonus usage the model providers hand out is spend with no allowance behind it, so dollars over the plan limit read far past 100% while Cursor's own meters do not. The on-demand meter is the exception and is a real ratio: dollars spent against the on-demand limit the account sets.

### Copilot

GitHub exposes no supported personal-account usage API — its Copilot REST endpoints are organization- or enterprise-scoped — so the token sections come from what the Copilot CLI keeps under `~/.copilot` (or `COPILOT_HOME`). Its session store (`session-store.db`) records every billed request in an `assistant_usage_events` table: day, model, session, the token split, and the cost in nano AI units (1e9 nano units = 1 AI credit ≈ $0.01). A row is a billed request rather than a prompt; a current CLI marks the ones a typed prompt started (`initiator` "user", the agent's own follow-up calls "agent"), and those are the prompts, while an older store's counts stay out of the panel's prompt totals. A request sent to a custom provider (BYOK, `COPILOT_PROVIDER_BASE_URL`) carries no GitHub usage report and isn't Copilot's to count; the store doesn't say where it went, so it counts nowhere. CLI versions whose store predates it are served by the session transcripts under `session-state` instead, whose `session.shutdown` events carry the same per-model token split and cost.

The monthly meter is the account-wide allowance of AI credits from GitHub's internal quota endpoint (the same one the editor plugins ask), which counts every machine, IDE, and agent on the entitlement and names the plan and the reset date. It needs a token from `COPILOT_QUOTA_TOKEN`, `GH_TOKEN`, `GITHUB_TOKEN`, or `gh auth token`, and only runs where the Copilot CLI has been used, so a machine with `gh` signed in but no Copilot stays out of the panel. Each account keeps its own last answer, `gh`'s keyed by the user its `hosts.yml` names, so a reused answer doesn't run `gh` at all. Without any token the section says it is waiting for a sign-in. When the endpoint can't be asked at all, a budget in `~/.config/omarchy/agents/copilot.json` gives a meter labeled "(est.)" from this machine's CLI spend alone:

```json
{
  "monthlyCredits": 1500,
  "remote": true
}
```

`remote` set to `false` turns the quota probe off (and the sign-in reminder with it), and `true` runs it even without a Copilot CLI home. The estimated window resets on the 1st of each month at 00:00 UTC, GitHub's own boundary.

### Muse

Muse reads native CLI sessions from `$XDG_DATA_HOME/muse/sessions` (defaulting to `~/.local/share/muse/sessions`, and overridable via `MUSE_DATA_DIR`), with the real prompt and session counts from the CLI's `session-index.db` beside them (completions stand in when it is missing, and for a session it has no row for yet; since the index keeps each session's running prompt count, today's prompts are what each count grew by since the last scan before today), plus pi, omp, and opencode sessions on the `meta` provider and omp's `muse-code` (its Muse Code sign-in). Muse Spark through the OpenCode Zen gateway counts in the `opencode` record instead. The OAuth token comes from `MUSE_AUTH_PATH` when set, otherwise from `~/.config/muse/auth.json` (which `muse login` creates); the file is only ever read, never refreshed or rewritten. A Muse CLI set up on the machine without a login waits for one.

A session's subagent logs roll up into it. Every billed call a child agent made counts too: most children keep a log of their own, and one that doesn't (a skill reminder) is counted from the `goal_usage_attribution` record the session's log keeps for it, on the session's model, answering no prompt.

The collector asks the client's own key endpoint for the subscription's session and weekly percents with reset times — the same figures the TUI's `/usage` overlay shows. Minting is idempotent (the same Model API key comes back every call), so polling is safe; the token travels only in the `Authorization` header and neither it nor the returned key is persisted. Pay-as-you-go accounts have no subscription windows and no plan name, so the tab shows measured local usage with no meters — never estimated, never zeroed. An active plan that returns no `subs_usage` (Muse Code Power Usage answers this way on every probe) behaves the same way, except the tab keeps the plan name.

### Gemini

The panel names the section for the subscription, Gemini; Antigravity is the harness that codes on it. The record's id is `agy`, the name the default agent knows it by. When the `agy` CLI is installed and signed in (its sign-in kept in the Secret Service keyring under service `gemini`, username `antigravity`, or in `antigravity-oauth-token` under `AGY_DIR`), limits are asked through `agy -p /usage --output-format json` so the official CLI handles auth, token refresh, and Google's API itself. For omp (`~/.omp/agent/agent.db`), pi (`auth.json` under `PI_CODING_AGENT_DIR` when set), and opencode's Antigravity plugin (`google` sign-in when `antigravity-accounts.json` is present), or when `agy` is absent, the plan and limits are asked of Google's Cloud Code API with the token refreshed most recently asked first and a lapsed omp sign-in renewed through `omp usage`. Those credential stores are only ever read. Each Google account keeps its own last answer, so another account's limits never stand in.

Local stats count `agy`'s history prompts, its conversations (a subagent's conversation counts toward the one that spawned it), and the tokens each transcript step reports, under the model the step or the last Model Selection names. Antigravity answers that pi, omp, OpenClaw (`OPENCLAW_STATE_DIR`), and opencode's plugin recorded count too, a forked copy once. No other collector counts these.

### Qwen Code

Qwen Code writes each session to `projects/<project>/chats/<session>.jsonl` under `~/.qwen` (`QWEN_HOME`), or under `QWEN_RUNTIME_DIR` or the `advanced.runtimeOutputDir` setting when either moves it. Every billed API response is a telemetry line there with the model and the provider's token counts, the same lines Qwen Code's own usage statistics are rebuilt from, read by the same rules: the prompt count includes its cached part, and thinking is added to output only where the provider counts it apart. Typed prompts come from the user lines, and a branched session's repeated lines count once. A reply counts here when Alibaba billed it: Qwen Code records only its auth type, so its model's `baseUrl` in `settings.json`'s `modelProviders` says where it went, else the base URL Qwen Code resolves from the environment (`OPENAI_BASE_URL`, or `ANTHROPIC_BASE_URL` for its Anthropic auth type, read from `QWEN_HOME/.env`, `~/.qwen/.env` or `~/.env` and `settings.json`'s `env`, a project's own `.env` and the `--openai-base-url` flag being out of reach), Alibaba's hosts (`*.aliyuncs.com`, `*.alibabacloud.com`, `qwen.ai`) and a Qwen OAuth reply being Qwen's. A reply on a server you run counts nowhere; one on Anthropic's, Gemini's or Vertex AI's API, another provider's host or a gateway counts nowhere, and so does an OpenAI-compatible reply with no base URL in reach, which Qwen Code sends to OpenAI's API by default: an `OPENAI_BASE_URL` exported only from a shell profile is out of reach, so set it in one of those files for its replies to count. Each prompt goes with the next request sent for it, answered or not, else with the model `settings.json` selects (`security.auth.selectedType` and `model.name`), so a prompt a server you run refused counts nowhere either. The current settings and `.env` files decide for every earlier reply too.

pi, omp, and opencode turns that Alibaba's Qwen plans bill count here too, on exact provider ids: the Model Studio Coding Plan as `alibaba-coding-plan` (opencode and omp) and `alibaba-coding-plan-cn` (opencode's mainland-China one), the Token Plan as `alibaba-token-plan` (opencode and omp), `alibaba-token-plan-cn` (opencode), or `qwen-token-plan`, `qwen-token-plan-cn`, and `qwen-token-plan-individual` (pi), and omp's Qwen OAuth sign-in as `qwen-portal`. Alibaba's pay-as-you-go `alibaba` and `alibaba-cn` keys carry no plan and stay out. Claude Code sent to Model Studio's Anthropic-compatible endpoint (an Alibaba host in `ANTHROPIC_BASE_URL`) counts here as well, by the [Claude Code](#claude-code) rule.

There is no meter. Alibaba shows a Coding Plan's 5-hour, weekly, and monthly request quotas only on its console page and documents no API to read them, and Qwen Code reads none of its own, so nothing waits on a credential and the tab shows sessions and tokens alone.

### OpenCode

One record covers the OpenCode subscription, Zen and Go together: usage on the `opencode` and `opencode-go` providers. opencode sessions on an Anthropic or OpenAI provider stay in the `claude` and `codex` records, so nothing counts twice. Both of opencode's message stores are read (`message` and V2's `session_message`, deduplicated by message id, leaving out the copies a fork makes), from the database `OPENCODE_DB` names when set.

The Go meters read `OPENCODE_API_KEY` or `OPENCODE_GO_API_KEY` first, then the keys opencode keeps in its database and `auth.json`, then pi's (under `PI_CODING_AGENT_DIR` when set), then omp's, and last the OpenCode Console session, which asks Console's own endpoint with its workspace id. A refused credential hands over to the next one, and when every one is refused the record asks for a new sign-in. A rate-limited window reads as full. A key without a Go plan (Zen pay-as-you-go) is no trouble: the panel shows local token usage alone, and that key isn't asked again for an hour. Without any key, local usage shows the same way.

### A limit that is gone

`require_known()` in `collectors.py` fails a check whose answer lacks a limit that the same account had, because a provider that renames a field looks the same as one that drops a limit. All of the account's numbers then stay as they were, marked old. It is skipped when the sign-in does not say whose it is (Claude without an account file, Grok without a user id), because it may be somebody else's by then. This ends by itself when the missing limit's window resets: at most five hours later for a session, a week for a weekly one, the rest of the billing period for a monthly one. Without a reset time it is a week after the last good answer, and never more than 32 days. To end it at once, delete that agent's files `~/.cache/omarchy/agent-usage/<id>-limits*.json` and refresh the panel. The panel's message names the file of that account.

### Tests

`OMARCHY_AGENT_USAGE_TEST_URL` puts a test's server in the place of every provider that a collector asks by itself. It counts only as `http://`, a loopback address in numbers and a port (`http://127.0.0.1:8000`); any other value is ignored, so a sign-in never goes anywhere but to its own provider. `tests/test_agent_usage.py` uses it.

## Interactions

- Bar icon: left = panel, right = launch agent, middle = refresh. It turns
  urgent when any account new sessions use is at 90% of one of its rows, or
  a prepaid balance is down to its last 10%. A model-scoped allowance drawn
  as a tick on a row (Antigravity's Claude/GPT Weekly) never lights it.
- Panel: the arrows (or `h`/`j`/`k`/`l`) walk a cursor over everything that
  does something, row by row: the hero's button, each line's star, sparkles
  (or make icons once opened), desktop app, and terminal button, and the
  starter tiles, or the agents to add.
  Up and Down land on a line's terminal button, so Down then Enter starts the
  next one. Ctrl+Up/Down (or Ctrl+`k`/`j`) moves the line the cursor is in up
  or down the page; dragging a line by its mark does the same, lighting the
  line it will land on. The order is kept by line in
  `~/.local/state/omarchy/agents/order.json`. Hovering moves the same cursor.
  Enter acts on it, or refreshes when nothing is lit; `1`–`9` jump to that
  line, `r` refreshes, Tab moves to the neighboring bar panel, Esc closes.
- Accounts: while an agent with several accounts has its active one within
  15 points of its alert threshold (80% at the default), the limits refresh
  every three minutes.
- IPC: `omarchy-shell omarchy.agents <open|close|toggle|refresh>`.

## Settings

Settings live in the widget's entry in `~/.config/omarchy/shell.json`. The
top-level keys can be set with
`omarchy bar set omarchy.agents <key> <value>`:

| Key | Default | What it does |
|---|---|---|
| `refreshIntervalSec` | `900` | How often the usage records regenerate |
| `syncMode` | `"Off"` | `"On"` writes this machine's snapshot and merges the others |
| `syncDir` | `""` | A folder synced by Syncthing, Dropbox, rsync, … |
| `syncFileName` | `<hostname>.json` | This machine's snapshot file |
| `syncDeviceId` | hostname | Stable device name inside the snapshot |

Numbers need `--json`, or they land in `shell.json` as strings:

```bash
omarchy bar set omarchy.agents refreshIntervalSec 300 --json
omarchy bar set omarchy.agents syncDir '~/Sync/agent-usage'
```

Per-agent enablement is nested, and `set` writes its key literally rather
than walking a dotted path — so pass the whole `providers` object as JSON (or
edit `shell.json` directly):

```bash
omarchy bar set omarchy.agents providers '{
  "claude": { "enabled": true },
  "codex": { "enabled": false }
}' --json
```

`enabled` defaults to `true` for every discovered agent; set it to `false` to
hide a subscription that is installed. Disabled agents are also skipped when
the records regenerate.

With `syncMode` on, every `*.json` snapshot in `syncDir` is merged, so today,
the last 7 days, and the all-time totals cover every machine you code on —
active days are unioned by date rather than summed. Rate limits stay
per-account and are never merged. A record may declare `"scope": "account"`
when its stats are account-global rather than machine-local; those merge by taking the widest value instead of summing, so
the same account synced from two machines is not counted twice.

One caveat on "all-time": the Codex collector only reads native session files
touched in the last 30 days, so its totals and day counts cover that window.
Claude's and Muse's cover every session still on disk.
