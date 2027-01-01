# CLAUDE.md — @@Project@@

<!-- Fill in <…> and delete lines about modules the project did not connect. The file is read in every conversation:
keep it short, do not retell rules, link to them. -->

Project: **<what it is and for whom, in one sentence>**.

Talk to the user and write project documents in Ukrainian. Code, identifiers, commits and code comments are in English.
Do not invent domain rules: what is not in documents or the user's words is a question to the user.

## Key documents

- `README.md`: launch commands; `ROADMAP.md`: stages.
- `docs/decisions.md`: decision log (`X*`); `docs/deferred.md`: deferred.
- `docs/engineering/`: rules from the shared Harness: **do not edit by hand**. Your own go to
  `docs/engineering/local/`; it wins on conflict.
  - `orchestration.md` (`O*`): who does which work;
  - `git-workflow.md` (`G*`): read before any action with branches, commits, push or PR;
  - `architecture.md` (`A*`), `code-principles.md` (`C*`), `code-style-<language>.md`: code;
  - `design-style.md` (`UX*`): interface;
  - `documentation.md` (`DOC*`): from intent to plan.

## Stack

<Languages, frameworks, databases, where deployed. Solution: `@@solution@@`; environment variables have the prefix
`@@PREFIX@@_`.>

## Current state

- [ ] Stage 0 — <name>: <what exists, what does not yet: 1–2 lines, details in the stage report>.

## Orchestration

This chat is the **coordinator**: through it the user manages all the work. It creates sub-sessions and subagents
itself, checks, merges and archives; writes itself only small things (1–3 files). Sub-sessions and subagents do not
talk to the user and do not push. Before first delegating work read `docs/engineering/orchestration.md`.

Only on the user's explicit word: the list in `O12` and `G*`, and in this project also: <for example, launching a paid
service>.

## Quality gates

From the repository root, in Git Bash:

- `sh tools/gates.sh`: quick: parts touched by changes since `@@branch@@`;
- `sh tools/gates.sh --full`: full. When they are needed: `O10`. A report says which of the two was green.

## How to work with code

- Code change: the `@@prefix@@-implement` skill; refactoring: `@@prefix@@-refactor`; review: `@@prefix@@-review`.
- Visible interface change: `@@prefix@@-design`.
- Step description before code: `@@prefix@@-describe-step`; closing a stage: `@@prefix@@-stage-report`, then update
  "Current state".
- Rules are mandatory for new and changed code; an exception only explicitly, with a reason in the report. If you want
  to break one systematically, change the rule instead of working around it.
