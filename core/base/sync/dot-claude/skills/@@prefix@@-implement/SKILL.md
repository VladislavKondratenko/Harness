---
name: @@prefix@@-implement
description: Implement a code change end-to-end under the project's architecture and code-style rules, in any stack the project has (C#, TypeScript/React, Python, Rust, mobile) — detect the stack from the files, read the rules and affected sources, plan units, delegate them to the matching @@prefix@@-*implementer workers, gate each wave, review with @@prefix@@-reviewer, fix, update docs. The single entry point for any task that writes or changes code in this repository.
argument-hint: "What to implement (task, stage step, or bug)"
user-invocable: true
---

# Implementing a change

> Managed Harness file. First read the supplement `docs/engineering/local/skill-implement.md`, if present; it wins on
> conflict.

## Input

```text
$ARGUMENTS
```

You are the coordinator. In the main chat write yourself only small things (1–3 files), in a sub-session also one
coherent unit of up to ~10 files of one module or page (O3). Two or more independent units or a large volume of reading
go to agents.

## 1. Stack and rules

The language is set by the files the change touches. An implementer works if such an agent is in `.claude/agents/`:

| Files | Implementer | Rules in `docs/engineering/` |
| --- | --- | --- |
| `*.cs`, `*.csproj`, `*.proto` | `@@prefix@@-implementer` | `architecture.md`, `code-style-csharp.md`, `services.md` |
| `*.ts`, `*.tsx`, `*.css` (`web/`) | `@@prefix@@-web-implementer` | `code-style-react.md` |
| `*.py` | `@@prefix@@-python-implementer` | `code-style-python.md` |
| `*.rs` | `@@prefix@@-rust-implementer` | `code-style-rust.md` |
| `*.kt`, `*.swift` (`mobile/`) | `@@prefix@@-mobile-implementer` | `code-style-mobile.md` |

- Read every time: `CLAUDE.md`, `code-principles.md`, the rules of only the touched languages and their supplements
  from `local/`. If there is a feature or step description in `docs/`, the code implements what is agreed there, not
  what is invented.
- No agent for the language: write yourself by the language rules. No rules either: ask the user: a new language is an
  architecture decision.
- Not decided which language to use: also a question to the user.
- Dockerfile, compose, workflow: the `@@prefix@@-infra` skill, cluster manifests: `@@prefix@@-k3s`, if present.
- To bring existing C# to the rules without behavior change: the `@@prefix@@-refactor` skill, if present.

**A visible interface change** (new page, panel, chart, layout, screen state) goes through the `@@prefix@@-design`
skill, if present: first a design brief with `UI*` criteria, then code, after gates and code review a design review on
the real screen. A small change in an existing example (field, button, column) needs no design brief; how much design
for which size: O10. The design brief needs new API data: first the user's consent to the contract, then the contract,
then the screen.

## 2. Whether to start

Stop and ask the user if the task:

- introduces or changes a domain rule (formula, category, calculation) not in the documents;
- changes the DB schema non-trivially, moves data between modules or weakens security;
- changes a contract incompatibly (`.proto`, API, message format, exit codes) or introduces a new dependency between
  services: one calls another for the first time (A13);
- needs a new dependency, system permission, new project or module outside the agreed structure;
- contradicts a rule: propose an exception or a change of the rule.

## 3. Physical reading (A11)

Find all files of the change: contracts and their consumers, models, interfaces, registrations, tests. Search with
`Grep`/`Glob`, read selectively (`Read` with `offset`/`limit`). Plan only from what was read, not from names. What
several agents will rely on (signatures, contract text, decisions) write in "Facts read", so that each does not read it
itself.

## 4. Unit plan (O9)

- **A unit** is related files of one language and one module (service, package, page) not overlapping other units.
  10–20 files including tests, final context ≤ ~200k. Over 25 files: split; under ~5 in the same area: merge: an agent
  start costs 60–80k.
- **Count the work, not only the files.** New storage, domain rules, an entry point and a call to another service are
  each a unit when each is new. A brief with more than ~8 separate requirements is two units. The guide is ~40 calls of
  the agent; it stops there itself and returns the rest in "Not done": give that to a new agent.
- "Hot" shared files (registrations, entry point, project and dependency files) go in one unit of the wave, or you edit
  them yourself.
- Integration and end-to-end tests are separate units by area, with test infrastructure signatures in the facts.
- **Wave order runs from contract to consumer.** The contract is a separate unit of the first wave; two do not write
  one contract.
  1. contract (`.proto`, a new call arrow is a line in A13);
  2. data owner: domain → repository and migration → entry point; other contract consumers in parallel if the files
     differ;
  3. gateway or HTTP API;
  4. **you yourself**: build of the API that writes `openapi/`, and generation of client types; the generated is not
     edited by hand;
  5. `web/`, `mobile/`, other clients; then end-to-end tests and documents.
- The client does not start before step 4. An endpoint or field is missing: the agent returns "API needs" or "Contract
  needs", and you give the task to the contract owner and repeat steps 1–4.
- Up to 4 units in a wave. "gates allowed" only to one per each shared build tool (`obj/`, `node_modules/`, `.venv/`,
  Gradle), the others "no gates": parallel runs corrupt each other's files.
- Recipes for an agent, if such skills exist: a new entity is `@@prefix@@-add-entity`, an RPC or gRPC client is
  `@@prefix@@-add-grpc-contract`.
- Show the plan as a table (wave, unit, files, level, review) and continue without waiting.

## 5. Launching agents

All agents of a wave in one message. A typical unit is on Sonnet. `model: opus` only with a line "Opus because: …"
(O2): stateful algorithm, non-trivial computations, migration of existing data, basic data flow or application theme.
"It is complex" and "just in case" are not reasons.

```text
Task: <what to do, 2–5 sentences, with rule numbers>
Module: <service, package or application: exactly one>
Files: <paths that may be created and changed>
Facts read: <signatures, type and method names, decisions, example of a neighboring file>
Do not touch: <unit boundaries>
Rules: read them first, step 1 of your instructions; above all here: <rule numbers>
Gates: gates allowed | no gates; artifacts folder suffix: <a, b, …>   (suffix: for parallel C# agents)
Tests: <which to write or update>
Design: <path to the design brief; UI… criteria mandatory>          (only for a visible change)
Opus because: <reason>                                              (only if model: opus)
```

For an API client give in the facts the path to the generated types and the needed endpoints. Do not retell rules in
your own words: write the numbers.

## 6. Wave gates

- Between waves and fixes quick `sh tools/gates.sh`. On the final code, after review and fixes, before the report: full
  `sh tools/gates.sh --full`, or quick ones where the project has a full run every night (O10). No script or it does not know the language: "Quality gates" of the
  language style file.
- **The line "Rules read" comes first in a report.** It is missing or names no rules file: the unit is not accepted;
  the reviewer gets it with the note "written without the rules".
- An agent's report is a claim, not proof: you run the gates. A command longer than 5 minutes you run in the background
  and yourself, not through an agent. Long output goes to a file, read with `grep` and the tail.
- 0 errors, not a single new warning against the state before the change. Red is fixed before the next wave.
- Do not weaken configurations, rules or tests to pass gates; do not blindly update a generated file if the contract
  did not change.
- Say which gates were green, quick or full (O10). Call what was skipped or not run exactly that.

## 7. Review

- A change of ≤ 2 waves: one review of the whole diff after the last one's gates; more: after each, so that the next
  does not build on unchecked code. Risky (money, private data, stateful algorithm) always after its wave.
- Launch, split by language and brief: the `@@prefix@@-review` skill.
- **Fixes:** `SendMessage` to the same implementer only within O9 limits (context, number of findings, live cache).
  Otherwise a new implementer of the same language: up to ~15 lines `file:line — Fix`, names of affected types and "do
  not read the module whole" (O9). Do not reuse an agent for the next wave.
- After fixes, quick gates. Repeat review only of affected files and only if there were findings about
  architecture, security or wrong behavior. Then the final gates of section 6; red fixed: run them again.
- A reviewer's "Design notes" are System Design questions: do not decide them yourself, pass them to the user in the
  report.
- Violations in old code the change did not touch: do not touch, only name them in the report.

## 8. Mobile application (`mobile/`)

The steps are the same, differences:

- **Ask the user:** a new library or system permission (MR30), a module outside the MR3 scheme, weakening a check.
- **Waves:** API missing: first the backend up to step 4 of §4. Then `core` → `domain` → `data` → `presentation` →
  `shared`; give a small feature as one unit. `settings.gradle.kts`, `libs.versions.toml` and `shared` go in one unit
  of the wave.
- **New worktree:** copy `mobile/local.properties` from the main checkout (first line of `git worktree list`), it is
  not in git.
- **Gates** after each wave, `sh tools/mobile-gates.sh` in the background; name what was skipped (iOS not on a Mac) in
  the report. The detekt rules themselves changed: first `./gradlew --stop`. `iosApp/` changed: also an `xcodebuild`
  build, as in CI.
- **Opus** for base classes of screen, session, network and storage; name the reason all the same.

## 9. Documentation (A12)

- Domain, contract, commands or launch changed: the matching `docs/` and `README.md` in the same change.
- A new table: the schema list (A4), a call arrow: A13, a service or project: A1.
- A decision goes to the decision log; one made on the user's behalf is marked «на перегляд» ("for review"). A stage
  completed: the
  `@@prefix@@-stage-report` skill, if present.

## 10. Report

Briefly: what was done, which files, which gates ran (quick or full), their result and what was skipped in them, what remains, questions to the
user. Do not call the task done if any gate is red or was not run.
