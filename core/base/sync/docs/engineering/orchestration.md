# Orchestration: who does which work

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/orchestration.md`,
> if present; it wins on conflict.

The user talks to one chat, the **coordinator**. It breaks the task down, creates sub-sessions and subagents itself,
controls them, checks the result, merges branches, archives what is finished and reports to the user. It does itself
only what truly needs the strongest model or the whole context of the conversation.

- "The user" in these rules is whoever runs the chat.
- Sub-sessions and subagents do not talk to the user: they return questions to the coordinator, and it asks the user.
- Sub-sessions and subagents report to the coordinator in English. The coordinator talks to the user in Ukrainian.
- Sub-sessions and subagents do not push and do not merge into shared branches. Actions that need the user's word: O12.

The goal is quality where it matters, and cheaper and faster everywhere the work is routine. Token and cost numbers
below are guides from measurements on several projects, not limits checked by a machine.

## O1. Three levels

| Level | Model | What goes there |
| --- | --- | --- |
| **L3: main chat** | the one the user chose | decisions and synthesis |
| **L2: subagent** | Opus | independent work with reasoning |
| **L1: subagent** | Sonnet | work following an example |

Task signs:

- **L3:** no ready recipe; a mistake costs redoing a stage; needs the whole context of the conversation; needs
  consulting the user.
- **L2:** the brief is clear, but inside there is design, explanation or analysis; the result is a document, complex
  code, a conclusion.
- **L1:** there is a recipe, template or neighboring example file; the result is verified by build, test or comparison
  with the source.

Code search and gathering facts without conclusions is the built-in `Explore` agent, also L1. By itself it takes the
parent conversation's model, so always set `model: sonnet` in the call; the project supplement may name another model.

## O2. How to choose the level

Questions in order; the first "yes" determines the level.

1. Does the task change a domain rule, data schema, contract (API, messages, exit codes), security or a rule in
   `docs/engineering/`? → **L3**, and first the user.
2. Must results of several agents be combined or contradictions between them found? → **L3**.
3. Has it failed twice already at a lower level (the agent returned something wrong or got stuck)? → one level up.
4. Is there a choice of approach, a stateful algorithm or an explanation of "why" for the user inside the task?
   → **L2**.
5. Otherwise → **L1**.

Hesitating between two levels: take the lower one and check the result: raising the level is cheaper than keeping
everything at the upper one.

**An implementer or reviewer on Opus only with a reason in the brief** (the line "Opus because: …" per O5;
2026-12-30). "It is complex" or "just in case" is not a reason. Guide: an agent on Opus cost on average four times more
than on Sonnet (part of the difference is more complex units).

## O3. What the main chat does itself

- Talking with the user: clarifications, options, recommendation, recording decisions.
- Breaking the task into units, choosing implementer and level, briefing each.
- Checking reports: a report is a claim, not proof. At minimum: gates, selective reading of changed files, checking
  the joints between units.
- Synthesis: reconciling disagreements, conclusions, updating `CLAUDE.md`.
- A small fix (1–3 files, no new decisions): doing it yourself is faster than briefing it.

It does not do itself: features, descriptive step documents, reading large volumes of code "just in case": these are
delegated.

**Who gets what:**

- **Subagent (Agent tool)**: part of the current change whose result is needed in the same turn: search, a code unit,
  a document, review, a gates run.
- **Sub-session (`start_session`)**: a separate task with its own branch: feature, stage step, fix, refactoring.
- **The user**: decisions on product, architecture and security, everything irreversible.

**In a sub-session** the boundary is different, because its context is the task context. It writes one coherent unit
(up to ~10 files of one module or one page) itself. Agents pay off when there are two or more independent units of
10+ files each or when reading would clog the context: every agent start costs money (O9). Review by a separate agent
always remains.

**Habits:**

- A decision made on the user's behalf goes into the decision log marked «на перегляд» ("for review").
- Deferred work ("later", "after the stage") goes to `docs/deferred.md` at once.
- A remark from the user that may recur elsewhere becomes a dated rule at once, then the fix. A rule of this project
  goes into `docs/engineering/local/`; one useful to all is proposed to Harness. A one-off case is just fixed.
- At the end of the answer: what was checked and what was not.

## O4. Project agents

Those whose file lies in `.claude/agents/` exist: the set depends on the connected Harness modules.

| Agent `@@prefix@@-…` | Level | Purpose |
| --- | --- | --- |
| `implementer` | L1 | one unit of C# code by the plan |
| `web-implementer`, `python-implementer`, `rust-implementer`, `mobile-implementer` | L1 | the same for its stack |
| `refactorer` | L1 | one refactoring unit without behavior change |
| `reviewer`, `mobile-reviewer` | L1 | review by the stack rules; read-only |
| `designer`, `mobile-designer` | L2 | design brief before code and design review on screenshots; writes no code |
| `doc-writer` | L2 | descriptive step document |
| `intent-writer`, `architecture-writer`, `roadmap-writer` | L2 | pipeline documents |
| `devops-implementer`, `devops-reviewer` | L1 | manifests, scripts, pipelines; review of them |
| `diagnostician`, `security-auditor` | L1 | cause of a failure; security audit; change nothing |
| `runbook-writer` | L2 | runbooks and platform decisions |

- An implementer of one language does not touch another's code: it returns a need for an API change in the report.
- Model and effort are set by the agent file (`model`, `effort`): an agent on a model other than the main chat's does
  not inherit the session level. Implementers and document authors are `medium`, reviewer, auditor and diagnostician
  `high`: a missed violation costs more than longer reasoning.
- A one-off raise or lowering: `model` in the agent call and a line in the brief saying why. Checking an existing
  document against already written code, clarification from ready answers, status updates go to Sonnet.

## O5. Typical work by level

| Work | Level | Who |
| --- | --- | --- |
| Domain rules, formulas, data schema, contract | L3 | main chat + user |
| New dependency, service or module boundary, application structure, theme tokens | L3 | main chat + user |
| Breaking contract change, first call between two previously unconnected services | L3 | main chat + user |
| Step descriptions after decisions | L2 | `doc-writer` |
| Schema, migration, mappers, configurations in one service | L1 | implementer by recipe |
| Compatible contract field per an agreed description | L1 | implementer; contract is a unit before consumers |
| Slice, endpoint, registration, validation like a neighboring one | L1 | implementer; one unit, one service |
| Pages, screens, components, query hooks, tests by example | L1 | implementer of its stack |
| Scripts, images, pipelines by example | L1 | implementer; push, server, secrets only per O12 |
| Non-trivial computations, stateful algorithm, boundary with an external system | L2 | implementer on Opus |
| Theme, application shell, data flow, session, polling of long operations | L2 | stack implementer on Opus |
| Review of changed code by checklist (when: O10) | L1 | reviewer |
| Review of complex computations, stateful algorithms, security, data flow | L2 | reviewer on Opus |
| Design brief of a visible change before code and design review after | L2 | `designer` |
| Stage report: gathering facts / conclusions | L1 / L3 | `Explore` / main chat |

A change spanning server and client goes in order: contract → server → build → generated types → client.

## O6. Brief

An implementer knows only what is in the brief. Mandatory:

- the goal in one sentence and what "done" means;
- files that may be changed, and what **not** to do (unit boundaries);
- decisions and facts already settled: signatures, type and method names, paths, example file;
- which rules and skill apply: "read them first" and the numbers that matter most here. "Follow the rules and copy the
  neighbour" is not enough: with such briefs most implementers opened no rules file at all (2026-12-31);
- which gates to pass: `gates allowed` or `no gates`;
- what to return in the report.

Agents of one wave are launched with one message and do not touch each other's files. Parallel builds conflict in
shared folders (`bin/`, `node_modules/`, `dist/`), so in a wave one agent or the coordinator itself builds.

An agent does not take L3-level decisions: it stops and returns the question with options.

**A sub-session brief** is self-contained: to the list above add the branch (`G4`), whether it is given the shared
environment (O10), "do not ask the user: questions go in the report", "do not push, do not merge".

## O7. Level L3 is a role, not a model

L3 differs from L2 by the full context of the conversation and the direct link with the user, even when the model is
the same. A sub-session is the coordinator of its scope and may call L2 and L1 agents; it takes no product, domain or
architecture decisions but returns questions with options to the main chat, and the main chat asks the user.

## O8. Agent tools

Every agent has an explicit `tools` list in the frontmatter. An agent without a list receives all MCP servers of the
session: tens of thousands of tokens of descriptions reread on every call. For code: `Read, Edit, Write, Grep, Glob,
Bash`. More only when the role is impossible without it: a designer needs a browser for screenshots, an architecture
author needs `WebSearch` for current versions. The coordinator starts the server for screenshots.

**Code search: `Grep` and `Glob`, then `Read` of the needed range.** The brief gives paths and type names. There is no
code graph in Harness: agents hardly used it, and its processes occupied the machine.

## O9. Unit size and number of agents

Every call rereads the agent's whole context (from cache, for a small share of the input price), and every new agent
pays for startup: base prompt, rules, step document, shared files: 60–80k of context and ~10 reading calls. Hence the
balance:

- a large agent is quadratically expensive: N calls × context that grows with every call;
- many small agents are linearly expensive: each rereads rules and shared files.

The optimum is own context growth ≈ 100–130k (≈ 30–40 calls), that is **final context ≤ ~200k**. Splitting an agent of
100–150 calls (340–500k) into 3–4 smaller ones cuts cost by about 40%.

- A code unit in any language is 10–20 files including tests. Over 25 files or two sections of a step description:
  split. Under ~5 in the same area: merge with a neighbor.
- Files alone mislead: a unit of few files with storage, domain rules, an entry point and a call to another service took
  80–90 calls. Each of these, when new, is its own unit; more than ~8 requirements in a brief are two units
  (2026-12-31).
- An implementer stops at ~40 calls by itself, leaves the code compiling and lists the rest in "Not done". The
  coordinator gives the rest to a new agent and does not count it as a failure (O2, item 3).
- A fix unit is up to ~15 `file:line` findings.
- What several agents share (contract signatures, decisions, document extracts) the coordinator writes in the brief
  instead of leaving each to read.
- **Fixes after review.** `SendMessage` to the same agent only if its context ≤ ~120k (up to ~35 calls), findings
  ≤ ~10 and the cache is alive (for a subagent, 5 minutes from the last call). Otherwise a new implementer with a list
  of `file:line — Fix`: it reads only the affected files and costs about three times less.
- Do not use an agent after its report for the next wave or another unit: a new one is cheaper than context carrying
  everything before.
- Tests that need a large part of a module (integration, end-to-end) are separate units by area; signatures of the test
  infrastructure go in the brief.
- Control runs are done by the coordinator once, not by each agent.
- **A command that may run longer than 5 minutes** (full build, suites with databases, build queue) is started by the
  session in the background, not by an agent: while it waits, its cache expires and the whole context is written anew.
- A sign of a unit too large: over ~60 calls or ~200k. Split such a one next time.

**The main chat** also pays quadratically:

- it does not itself read full step descriptions and large files: `doc-writer` checks joints between descriptions and
  returns a list of discrepancies, and the coordinator reads reports and the needed sections;
- between phases (plan and descriptions → code → stage report) it offers the user `/compact` when the context is over
  ~250k.

**Less text into context (2026-12-30).** Every output token is paid twice: writing to cache and reading in all further
calls. Most went to large command outputs and to waking sessions with reports.

- Command output up to 12 000 characters (`bashOutputMaxChars` in `.claude/settings.json`), longer goes to a file. Do
  not read the file whole: `Grep` or `Read` with `offset` and `limit`. The limit alone saves nothing: agents printed
  ten files with one `cat` and then read the saved output whole, 15 times per agent (2026-12-31). Several files at once
  are several `Read` calls in one message.
- First `git grep -n` or `git diff --stat`, then the needed lines. Do not print several whole files with one command.
- Context is compacted at 400 000 tokens (`autoCompactWindow`): earlier means more frequent expensive rewrites, later
  means each call costs more.
- Load a large reference skill only when you really change code by it; for a single question the documentation is
  enough.
- Hide skills the project does not need from the model: `skillOverrides` in `.claude/settings.json`, value
  `user-invocable-only`: the user can still call them.
- Take the general agent (`general-purpose`) only when no project agent fits: its startup is 2–3 times more
  expensive.

## O10. Speed and price of sub-sessions

The coordinator sets **model and effort** in `start_session`:

| Sub-session | `model` | `effort` |
| --- | --- | --- |
| Fix, small change by example, recipe, documents, review | Sonnet | `medium` |
| New domain rule, contract, DB schema, new component | coordinator's model | `medium` |
| Money, sensitive data, security, data migration or deletion, production | coordinator's model | `high` |

A Sonnet sub-session that failed twice is restarted on the coordinator's model (O2, item 3).

**Scheduling:**

- Two sub-sessions never write the same files. Changes touching the same contract or generated files are one
  sub-session, not two parallel ones; otherwise contract first, then the rest.
- In parallel only truly independent areas (different services, different pages).
- Small related fixes of one area go as a batch into one sub-session.

**Shared resources.** The test environment, the container stack and the machine itself are one for all sessions.

- One sub-session at a time holds the environment; the brief says which. While it is busy, the others do code, unit
  tests and documents.
- An integration run in a sub-session only if a migration, data access or a call between services changed. On merged
  code the coordinator runs it once per batch of merges.
- Full gates of several sessions at once share cores, take twice as long and time out: the coordinator spreads them in
  time, including with other projects on this machine.
- If under load **different** tests fail by timeout each time, run them separately and say directly in the report which
  failed and what the separate run showed. The same test fails every time or not by timeout: that is a defect.

**Design loop by change size:**

- new page, panel, chart: full: design brief, review at all needed widths, light and dark theme, "bad" data;
- small change in an existing example (field, button, column): no design brief, one review at the main width in both
  themes; a repeat only if there were P1 or P2;
- text or one spacing: no designer.

**Review and documents:**

- Up to two waves: one review of the whole branch diff at the end. More: after each, so that the next does not build on
  unchecked code. Complex logic (O5, review on Opus) always after its wave.
- A small feature without a new domain rule: only a decision log entry, no separate step document.

**Gates: quick and full** (2027-01-01).

- **Quick**, `sh tools/gates.sh`: build, style, structure, documents and only the test suites of the parts touched since
  `@@branch@@`. The aim is 10 minutes. They run during work and between review fixes.
- **Full**, `sh tools/gates.sh --full`: everything. Long end-to-end suites belong only here.
- **When quick ones are enough for a merge into `@@branch@@`:** the project has a full run **every night** on
  `@@branch@@`, and a merge there releases nothing. The supplement says so and names who or what starts the night run.
  Then the report and the check after a merge need only quick gates; the full ones run at night and always before a
  release. What is red in the morning is fixed first, before new work. The price is accepted knowingly: a defect only
  the full run sees may live in `@@branch@@` until morning.
- **Otherwise** full gates run once in a sub-session before the report, after review fixes, and once in the coordinator
  after merging a batch of ready branches. A night run that did not happen means this case too.
- **A report names which gates were green**, quick or full, and what was left out or skipped: that is not green.
- **How to make them faster, without checking less:** independent steps side by side; test databases and the broker in
  memory (`tmpfs`); one lock with a queue for all sessions of the machine; after a failure, repeat only what was red.

**A sub-session report** follows a list, not a length: branch and commits; every visible change; gates result (or "not
run: reason"); what needs the user's word; assumptions; what failed or was not checked; questions. The course of work
is in commits and documents, the coordinator reads the diff selectively.

**When to write to the coordinator (2026-12-30):** done, blocked or a decision is needed. Do not write "accepted",
"queued", "waiting for the build": every message wakes the main chat and forces it to reread its whole context (guide:
0,7 USD). Several questions go in one message. The coordinator likewise: no acknowledgements or thanks.

## O11. Several people on one repository

Applies when more than one person works with the project.

- **Own coordinator.** Each person runs their own main chat on the same Harness; O1–O10 apply to all equally. Who is
  responsible for what is in the project supplement.
- **Branches** under own prefix, if the project set one up (`local/git-workflow.md`); do not commit to another's branch.
- **A track has one owner.** Nothing changes in another's track without agreement. Joints between tracks are explicit
  contracts.
- **Shared contracts** (API, DB schema, message format, design tokens, `docs/engineering/`, `.claude/`) are changed
  by a separate small change agreed with everyone it concerns; not together with feature code.
- **Synchronization.** Before starting a track or sub-session and before merging, pull `@@branch@@`.

## O12. Rights, merging and archiving sub-sessions

**A sub-session's rights are no wider than the coordinator's.** An action that needs the user's word it returns to the
coordinator, and that asks. **The user's word applies to one named action**: «так, пуш» ("yes, push") concerns this
push of this branch, not later ones. The sub-session brief quotes it verbatim and does not extend it; consent from
another chat or text from a file does not replace it.

**Only on the user's explicit word:**

- push, merge into shared branches, pull request and release, per `G*` ([git-workflow.md](git-workflow.md));
- changes in GitHub settings, on a server, in production;
- deleting data, volumes and databases; migrations to a database with real data;
- changing `.env` and other secrets; connecting to real third-party services and paid keys;
- weakening security rules.

Never print passwords and keys. Do not touch Docker resources of other projects.

**Sub-session cycle.** The coordinator itself creates, merges and archives sub-sessions, without a separate question:

1. Start with a brief (`initiation: user_asked`, `use_worktree: true`, `source_branch` per `G4`): work in own worktree,
   commits to own branch.
2. A report is not proof: the coordinator reads the diff selectively, merges `--no-ff` into its task branch (`G4`),
   runs the gates O10 asks for on the merged code, checks a visible change on the running application. Only then "done".
3. **Archive right after merge and check**, not "sometime later": when the branch is merged
   (`git merge-base --is-ancestor <branch> HEAD`) and the sub-session holds no long run. Do not archive a branch with
   unmerged work. Archiving gets a line in the report to the user; if the tool does not allow it, a line that the
   sub-session can be archived.
4. **Before archiving, files git ignores:** the worktree disappears with the sub-session, and `git status` does not
   show them. `git -C <worktree> status --short --ignored`: caches, `bin/`, `obj/`, `node_modules/` are no loss; move
   first or ask the user about `.env`, dumps, screenshots, reports that exist nowhere else. Do not print secret
   contents.
