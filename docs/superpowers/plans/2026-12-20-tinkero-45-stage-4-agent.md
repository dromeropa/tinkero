# Tinkero 45 stage 4: the agent

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every agent Tinkero offers installs, starts unattended and keeps its sign-ins safely; the console and the agents panel work; and an agent that is asked in plain words can build a widget and install a package the way Tinkero intends, so that all that is left for Diego is to sign in.

**Architecture:** The code came in with stage 2. This stage proves it against the real command-line programs, which can be installed and started without an account, and against a small pretend provider on the same machine for everything that needs an answer from a model. Faults found are fixed where they are, each with a test.

**Tech Stack:** bash, Python standard library, QML (Quickshell), mise, podman, libvirt/QEMU.

**Spec:** `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md` (3.1 "Agent", 3.4, section 7's security rules, section 8's acceptance) and `docs/superpowers/specs/2026-09-17-tinkero-design.md` (section 5; section 8, milestones A and C).

## Choices made here

1. **No real account is used or created.** The last step of the acceptance, a real model asked by Diego, is a short list for Diego (Task 6). Everything up to the sign-in page is checked here.
2. **A pretend provider** (`tests/vm/fake-provider`, Python standard library) answers the one protocol that Claude Code speaks, with a fixed script of replies, on `127.0.0.1` only. It proves that skills are found, commands run and the password dialog appears. It proves nothing about how clever a model is, and it does not exercise Tinkero's start flag: Claude Code's auto mode asks a safety check on Anthropic's server, so with a pretend provider Claude is started by hand in its mode without questions, inside the VM only. It stays under 100 lines, outside CI, and names the Claude Code version it was written against.
3. **The unattended start stays**, as the master spec accepts (section 5). What each agent's flag allows is written in the README, so that the choice is an informed one.
4. **Local models stay out** (design 3.4), and so does the fourteenth agent somebody may miss: a new one comes as a feature.
5. **Publishing:** Tinkero 45.1 is published at the end (Task 7), by the same steps as 45.0.

## Global Constraints

- Nothing Tinkero builds passes fetched content into an agent prompt (master spec, section 5, rule 1). Pi's own web tools, which Tinkero ships, fetch what Pi asks for; `docs/guides/agents.md` says so, and that Pi asks before nothing.
- A sign-in, token or key is never on a command line, in a log, in a notification, in a world-readable file, or sent anywhere but to its own provider.
- No SELinux policy, sudoers, polkit or setuid additions. Packages are installed through the password dialog.
- Nothing of this changes GNOME beyond the list in the README ("What Tinkero shares with GNOME"), which does not grow.
- The README says what contacts the network (Stage 3, Task 4); every change here keeps that section true.
- Agents are installed with mise, in the user's home, without root. An agent that cannot be installed so is not offered.
- Names stay (`omarchy-*`); nothing on screen says Omarchy apart from the attribution; at most 292 commands; allowlists only shrink; a deleted imported file takes its `origin.tsv` row with it.
- Tinkero's own bash uses `set -euo pipefail` and is ShellCheck clean; Python standard library only; no em dashes in prose.
- Tests never touch the network. The desktop's commands, the shell and the agents never run on the host: tests with stubs, containers or the VM only.
- The steps of `ci.yml`, ShellCheck included, pass in a `fedora:45` container before a package goes into a VM, so that no VM round is spent on a package that cannot be merged.
- One issue per task, landed in order, each a squash PR with `Closes #N` and green CI. Only Task 7 triggers `copr-build`, for `tinkero` on `fedora-45-x86_64`.

## Review Focus

1. An agent renames the flag that Tinkero starts it with: the person sees what happened and how to go on, not a terminal that closes at once (Task 1).
2. A sign-in is cancelled, the browser is closed, or the network goes away in the middle: no half-made account stays, and the old one still works (Task 2).
3. Two accounts are switched at the same time, from the panel and a terminal: one whole sign-in file is left (Task 2). A renewal by the provider's own program at that moment is outside Tinkero's reach and goes on Diego's list.
4. A provider answers slowly, with an error page, or in a new shape: the panel keeps the last known numbers, says that they are old, and the shell does not stutter (Task 3).
5. The default agent was removed by hand, or `mise up` broke it: the console and the key say so and offer the way back (Tasks 1 and 5).

## File structure

| Path | Holds |
|---|---|
| `build/check-agents` | Tinkero's own maintenance tool: installs the thirteen agents in a container and checks their names, versions and flags |
| `tests/fixtures/agent-commands.tsv` | agent, case, the full command `omarchy-agent` runs; read by the test and by `build/check-agents` |
| `tests/vm/fake-provider` | the pretend provider for the VM |
| `docs/research/tinkero-45-stage-4-vm-check.md` | the results, with Diego's list |

---

### Task 1: The thirteen agents start as intended

**Files:**
- Create: `build/check-agents`, `tests/fixtures/agent-commands.tsv`, `docs/guides/agents.md`
- Modify: `desktop/bin/omarchy-agent`, `desktop/bin/omarchy-install-ai-cli`, `README.md`
- Test: `tests/test-agent-install.sh`

**Interfaces:**
- Produces: `build/check-agents [AGENT...]` prints one line per agent, `ok|FAIL<TAB>agent<TAB>version<TAB>reason`, and exits 1 if one fails. It runs inside a container and refuses to run outside one.
- Produces: `agent-commands.tsv`, columns `agent`, `case` (`start`, `prompt`, `dash-prompt`, `resume`, `continue`), `command` (the whole command line as the shell would read it, amp's pipe and `crush run` included). What a flag allows is in `docs/guides/agents.md`.

- [ ] **Step 1: Write the failing tests.** For each of the thirteen, with stub programs: a plain start, a start with a prompt that begins with a dash, has spaces, quotes and a line break, `--session X` and `--continue` give exactly the command of `agent-commands.tsv`; an agent without resume says so and exits 2. An agent that ends with an error within five seconds of its start leaves its terminal open with the message and one line that names the agent, its version and `mise up` or `omarchy default agent`. A default agent that is not installed any more is offered for installation, as today.
- [ ] **Step 2: Run them, see them fail. Implement.**
- [ ] **Step 3: Check against the real programs.** In a `fedora:45` container, `build/check-agents` installs each agent with mise as `omarchy-install-ai-cli` does, reads its version, and starts every case of the table without an account. The check is the start, not the help (amp does not list its flag): a case passes when it ends at a sign-in, a missing key or a running screen, and fails at "unknown option" or the like. Known to fail today with a prompt that begins with a dash: `opencode --prompt`, `copilot --interactive`, `crush run` and `pi`; `--prompt=`, `--interactive=`, `crush run --` and `pi --` work. Correct them in `omarchy-agent`. All thirteen installed on Fedora 45 when this plan was reviewed; if one no longer does, stop and report it.
- [ ] **Step 4: `docs/guides/agents.md`**: for each agent how it starts, what that allows, where it keeps its sign-in, how to change the default, how to run `build/check-agents` after a complaint. The README links to it.
- [ ] **Step 5: Run** `./dev check` and `./dev gates`. Expected: exit 0. **Commit.**

### Task 2: Accounts and sign-ins

**Files:**
- Modify: `desktop/bin/omarchy-agent-account-*`, `desktop/shell/plugins/agents/Panel.qml` where a fault is found
- Test: create `tests/test-agent-accounts.sh`

**Interfaces:**
- Consumes: the roster of Task 1.
- Produces: `omarchy-agent-account-{add,use,rename,remove,list,threshold}` behave as their help says, shown by tests; the panel uses only these.

- [ ] **Step 1: Read all of it first**, as someone who wants the tokens: every place a credential is read, written, copied, moved between accounts or handed to a program. Write the list in the report. Cut `omarchy-agent-account-copy` and `-transfer`, which send sign-ins to another machine over SSH, with their `origin.tsv` rows and every mention: nothing in the menu, the panel or the skills calls them.
- [ ] **Step 2: Write the failing tests**, in a scratch home with stub agents that write the files the real ones write:
  - a first, a second and a third account for Claude, Codex and Grok; switching changes what a new session uses; a running Claude session follows with its next message (its sign-in is moved into `~/.claude`), a running Codex or Grok session keeps its own; renaming and removing;
  - a sign-in that is cancelled, fails, or is killed leaves the accounts as they were and no folder behind;
  - a sign-in repeated for the same person replaces the old one and makes no second;
  - every file with a credential that Tinkero writes or moves is 0600, and the account homes it creates are 0700, also after a switch, with `umask 022`. The agents' own folders (`~/.claude` and others, 0755) stay as their programs make them;
  - Gemini's sign-in lies in the keyring that GNOME shares: with a stub `secret-tool`, removing it touches that one entry and nothing else. The README says which agents use the keyring;
  - no credential appears in the arguments of any program started, in standard output or error, in a notification or in the usage records; the stubs record all of these, and the test looks for the secret strings;
  - two switches at the same time leave one whole file and a registry that agrees with it.
- [ ] **Step 3: Run, see which fail, fix.** A test that passes at once stays, marked as describing what was there.
- [ ] **Step 4: With the real programs** in a container, as far as it goes without an account: each `add` reaches the provider's sign-in page address or code, and cancelling there leaves nothing. If starting a sign-in is refused to the one who does this task, it goes on Diego's list; it is not worked around.
- [ ] **Step 5: Run** `./dev check` and `./dev gates`. **Commit.**

### Task 3: The agents panel and the usage readers

**Files:**
- Modify: `desktop/bin/omarchy-agent-usage-*`, `desktop/shell/plugins/agents/{collectors.py,Main.qml,Panel.qml}`, `README.md`
- Test: create `tests/test_agent_usage.py`

**Interfaces:**
- Consumes: accounts from Task 2.
- Produces: the README's section on what contacts the network, extended with every address the readers ask and what is sent; also that Pi downloads `fd` at its first start.

- [ ] **Step 1: Write the failing tests**, with a local HTTP server in the test in place of each provider and small invented session files in place of real ones. The whole range once, on `collectors.open_json`, through which every request goes: a good answer; 401; 429; 500 with an HTML page; another shape; no answer within the time limit; no network; a redirect to another host, which must not take the token along. For each of the nine readers: no sign-in, a good answer, 500, a time-out; Codex and Gemini ask through their own programs, so stub programs stand in. Each time one whole JSON record, a reason where the numbers are old, exit 0 unless the reader itself is broken, and an end within its limit.
- [ ] **Step 2: Run, see which fail, fix.** Where an address cannot be set from a test, give the reader one variable for it, read only for addresses on the same machine.
- [ ] **Step 3: Nothing is asked for an agent nobody uses**: with no sign-in and no installed agent, a refresh sends nothing. Test it.
- [ ] **Step 4: The panel**, in the VM with invented records: no agent, one, three accounts, limits nearly used up, a lapsed sign-in, an unreadable record. Pictures of each; nothing cut off at 1280x800 and at 2x scaling.
- [ ] **Step 5: Run** `./dev check` and `./dev gates`. **Commit.**

### Task 4: Skills, and building a plugin

**Files:**
- Create: `tests/test_skills.py`
- Modify: `desktop/default/agents/skills/**`, `distro/fedora/skills/host.md`, `desktop/bin/omarchy-agent-{make,look-plugin,look-theme}`, `distro/fedora/lib/pkg.sh` (`elevate`)

**Interfaces:**
- Produces: the skill texts that Task 6 follows; `elevate` tells the password dialog what it is for.

- [ ] **Step 1: The skills say only what is true here.** `tests/test_skills.py`, against `desktop/`, `distro/` and `bin/` (the tests have no payload): every `omarchy ...` command in them exists and takes the arguments shown; every path under `/usr/share/omarchy` and every link between the guides exists in what is installed; every Fedora package and tool they name is on a checked-in list, made in a container. Read them once from start to end as an agent would, for advice that fits Arch, names something Tinkero left out, or sends the reader to GNOME's files.
- [ ] **Step 2: The password dialog says why.** Test first: `omarchy pkg add`, `remove` and `update` tell the dialog which packages they are for, as other commands do with `omarchy.polkit expect`, before `pkexec` starts. Without a running shell nothing is delayed and the dialog appears as before.
- [ ] **Step 3: The make-a-plugin path.** Follow `omarchy-make-plugin` to the letter, by script, in the VM: the widget appears in the bar, survives a shell restart, is removed again, and nothing under `/usr` changed. `omarchy plugin clone` of a built-in widget, an edit and enabling it works, and so does `omarchy plugin add` from a local git repository (milestone C). A plugin with a fault in it does not take the bar or the lock down.
- [ ] **Step 4: Run** `./dev check` and `./dev gates`. Expected: exit 0. **Commit.**

### Task 5: The console, and the ways to an agent

**Files:**
- Modify: `desktop/default/hypr/qconsole.lua`, `desktop/bin/omarchy-agent-{prompt,crash,resume}`, `desktop/bin/omarchy-agent`, where a fault is found; `bin/tinkero-provision` (Step 4)
- Test: `tests/test-agent-install.sh`, `tests/test-desktop-commands.sh`, `tests/test-provision.sh`

**Interfaces:**
- Consumes: the start commands of Task 1.

- [ ] **Step 1: `omarchy-agent-resume` enables no unit.** It writes a user unit with an `[Install]` section and enables it for `graphical-session.target`, which GNOME reaches too. Test first: resuming after a restart works from the Tinkero session's own start, no unit of ours has `[Install]`, nothing of it runs under GNOME, and an old enabled unit is taken away.
- [ ] **Step 2: The console**, in the VM, from key, menu and panel: with no agent chosen it leads to the agents panel; an agent installed from there stays in the console; it opens the default agent; opens again where it was; two windows; on the second screen; while a window is full screen; the agent ended inside it; the default agent removed by hand.
- [ ] **Step 3: The other ways.** `omarchy agent prompt`, "Make something", the crash notice and resuming a session each end in the right agent with the right text, also with quotes, line breaks and a leading dash in it. herdr and tmux as the menu offers them. Tests with stubs first, then once in the VM.
- [ ] **Step 4: One provisioning at a time.** Found while 45.0 was checked: two runs of `tinkero-provision` that overlap (one by hand during a login) can lose records, and rarely leave an unreadable `seeded.tsv`, which stops every later run. Test first: a second run waits for the first with `flock`, at login for no longer than the login's own limit, and a lock left by a killed run does not count; an unreadable `seeded.tsv` is set aside with a message instead of stopping; `--remove` also takes a `*.tinkero-tmp` file that a killed run left.
- [ ] **Step 5: Run** `./dev check` and `./dev gates`. Expected: exit 0. **Commit.**

### Task 6: The check, and Diego's list

**Files:**
- Create: `tests/vm/fake-provider`, `docs/research/tinkero-45-stage-4-vm-check.md`
- Modify: whatever fails, with a test

**Interfaces:**
- Produces: `fake-provider --port P --script FILE`, on `127.0.0.1` only. It chooses its reply by the number of tool results in the request, since Claude Code sends helper requests in between.

- [ ] **Step 1: Asking in plain words, with the pretend provider.** In a clean VM (stage 3's checkpoint) with the packaged Tinkero, Claude Code installed from the menu. Its home is prepared so that its first-start questions do not lead to a sign-in: `~/.claude.json` with `hasCompletedOnboarding` and the invented key's last 20 characters under `customApiKeyResponses.approved`; "Yes, I trust this folder" chosen by hand. It is started by hand with `--permission-mode bypassPermissions` and `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`. The replies make it read the `omarchy` skill, build the widget of Task 4 and run `omarchy pkg add` for a package that is not installed. Checked: the skill is found and read without anyone naming its path; the widget appears; the password dialog names the program and why; "cancel" reaches the agent as a refusal; the right password installs through dnf.
- [ ] **Step 2: Milestones A and C** of the master spec otherwise: key, picker, installation, skills found by each installed agent. SELinux enforcing, no denial.
- [ ] **Step 3: GNOME comparison** with three agents installed, a plugin, a package and a resumed session. Same rule as in stage 3.
- [ ] **Step 4: Updates.** `mise up` with the agents running, then a start of each. In a VM with the published 45.0: `dnf upgrade` to a local 45.1 inside a running session; the session goes on, the lock still locks and unlocks, the next login provisions 45.1, and the user's files are kept.
- [ ] **Step 5: Diego's list**, at most ten lines, each one action and what should be seen: sign in to the real agent; a second account, and switching while a session runs; the console from its key, where a command runs without asking; "build me a bar widget that shows ..."; "install ...", which auto mode must not refuse; the usage numbers against the provider's own page; an agent that keeps its sign-in in the keyring.
- [ ] **Step 6: Write the results, commit.** Stage 4 is done when every line passes but Diego's.

### Task 7: Publish 45.1

This task triggers `copr-build` for `tinkero`, Fedora 45 only, and for another package only if this stage changed its spec. It starts only when Task 6 is merged and passed.

**Files:** `versions.lock`, `install.sh`, `README.md` (its addresses name the tag), `docs/guides/workflow.md`, the design's status line

- [ ] **Step 1:** Through a PR: `version=45.1`, `release=1`, and the tag in `install.sh` and the README. The diff against the commit that Task 6 tested holds nothing but these and documents.
- [ ] **Step 2:** The steps of stage 3's Task 6. The tag `v45.1` is pushed as soon as the build has succeeded, because until then the install command on `master` finds nothing.
- [ ] **Step 3:** In VMs: install as a stranger would, and update from the published 45.0 with the published 45.1.
- [ ] **Step 4: Documents**, through a PR with `Closes #N`.

## Deviations

- Task 1: `pi --` and the like were not enough for Claude Code and Muse, which take a prompt of one word that names a command of theirs (`update`, `doctor`) for that command, also behind `--`. Such a prompt gets a space at its end. The table's plain prompt is therefore the word `mcp`, which both have as a command.
- Task 1: `build/check-agents` also passes "no such session" for `--session X` and `--continue`, since without an account there is no session to open.
- Task 1: `build/check-agents` switches opencode's free models off. They need no account, so opencode went to work on the prompts by itself.
- Task 1: what each flag allows is in `docs/guides/agents.md`, not in the README (choice 3), as the task says; the README links to it.
- Task 1: from issue #115, the README and `tinkero-provision --remove` name where mise keeps the agents' commands and its list of them.
- Task 2: signing in again for Codex and Grok goes through a folder of its own, as it did for Claude. The real Codex deletes the old sign-in before the new one is there, so a cancelled one lost the account.
- Task 2: adding somebody who is there already renews that account's sign-in, and still says that no account was added. It replaces nothing when only the account number is the same (a colleague in one ChatGPT workspace, another Claude organization).
- Task 2: a command that was killed leaves what only the next check, at most 15 minutes later, can finish or clean up: half-made sign-ins, drafts, and folders of removed accounts.
- Task 3: one variable, `OMARCHY_AGENT_USAGE_TEST_URL`, points all readers at a test address, not one each, and only at a loopback address written as a number. The three older variables and one option that took any https address are gone, since they could send a token anywhere.
- Task 3: when a reader itself breaks, `omarchy-agent-usage-update` keeps its last numbers and marks them old. Before, they went on looking fresh.
- Task 3: in the VM a small server on its own loopback stands for the providers, and the firewall drops everything else, so that the panel is seen with what the readers really write.
- Task 3: an answer that lacks a limit which the same account had is a failed check, and the last numbers stay, marked old, until that limit's window resets (a week without a reset time, 32 days at most). A renamed field and a dropped limit look the same.
- Task 4: the dialog names packages for `omarchy pkg add` and `omarchy pkg drop` (there is no `remove`). There is no `omarchy pkg update`: `tinkero-update` asks with sudo in a terminal, so it has no dialog to tell.
- Task 4: `omarchy-agent-look-plugin` turns on Qt's debug messages for its preview. Fedora's Qt drops them, so the command waited 25 seconds and never said what was wrong with a widget.
- Task 4: the skills no longer say that saving a plugin file reloads it on the bar, or that `hyprctl configerrors` lists errors: in the VM neither held. They name `omarchy restart shell` and `luac -p`.
- Task 5: the Tinkero session's start (autostart) runs `omarchy-agent-resume login`; `run` is left only so that an old enabled unit, when it starts, takes itself away and opens nothing. GNOME reaches graphical-session.target too, so a unit could not be the way.
- Task 5: the provisioning lock is a file in the runtime folder. A login waits 30 s (its limit is 60), a session start 60 s and then still starts its units; a run by hand waits as long as it takes.
- Task 5: an unreadable `seeded.tsv` is copied aside and its good rows are kept, rather than all of it set aside, so files already seeded are not taken for the user's own.
- Task 5: `crush run` holds its window like a failed start does, since it ends after its answer; Ctrl-C and a closed window still close it.
- Task 6: the firewall was opened only while something was installed: for dnf, root's HTTP(S) and the system's DNS; for mise, also the addresses of the hosts it downloads from. Agents started from the picker start right after their installation, in that window.
- Task 6: all three agents were at their newest, so for `mise up` with the agents running each was first put one version back and started.
- Task 6: the GNOME comparison has one record before Tinkero and one control (a logout and login), as the noise of stage 3's controls is already in `cmp`.
- Task 6: opencode's "1 plugin failed" (herdr's plugin in the shape opencode 2.6 no longer loads): by ruling, Tinkero no longer installs herdr's opencode integration, and `tinkero-provision --session` takes out one 45.0 noted at the first login after the upgrade (`omarchy-agent-integrate-herdr --drop opencode`); herdr is not rebuilt.
- Final review: Diego's list has eleven lines, not ten. The review asked for two more: the 45.0 home with opencode upgraded on the laptop, and a cancelled second sign-in for the five agents whose own login Tinkero runs.
