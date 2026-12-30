# Core format

How `core/` is built and how shared files coexist with each project's own.

## Modules

`core/<module>/sync/` — managed files: a project receives them whole and does not edit them by hand.
`core/<module>/seed/` — starter files: created once if missing, then owned by the project.

A project lists its modules in the registry `projects.local.json`. The path after `sync/` or `seed/` is the path in the
project; a leading `dot-` in a name becomes a dot (`dot-claude/` → `.claude/`), because Claude Code would read a real
`.claude/` in a subfolder as this repository's own skills. A file belongs to one module only.

## Variables

Substituted in text and in paths:

| Variable | Meaning | Example |
| --- | --- | --- |
| `prefix` | prefix of skills and agents | `shop` |
| `Project` | root C# namespace | `Shop` |
| `PREFIX` | prefix of environment variables | `SHOP` |
| `solution` | solution file | `Shop.slnx` |
| `branch` | branch that work starts from | `main` |

In a core file a variable is written between double `@`. An unknown variable is an error, not an empty string.

## Language

- Everything agents read is English: rules, skills, agents, `CLAUDE.md`, comments in code, tool messages, agent reports.
- Ukrainian: conversation with the user, UI texts, exception messages shown to people, documents people read (intent,
  roadmap, architecture, runbooks, stage reports, step descriptions, design briefs, decision log) and their templates.
- `description` of a skill keeps the phrases the user says, in Ukrainian: they trigger it.

## What belongs to a project

A managed file says nothing about a specific project. Differences live next to it, in `docs/engineering/local/`:

| Managed file | Project supplement |
| --- | --- |
| `docs/engineering/<name>.md` | `docs/engineering/local/<name>.md` |
| `.claude/skills/<prefix>-<skill>/SKILL.md` | `docs/engineering/local/skill-<skill>.md` |
| `.claude/agents/<prefix>-<agent>.md` | `docs/engineering/local/agent-<agent>.md` |

- A supplement refers to a rule number (`S13`): it refines the rule or says plainly that it does not apply here, and
  why.
- On conflict the supplement wins. No supplement — only the core applies.
- A project's own rule has a number with the prefix `L` (`LS1`, `LA1`), so it never collides with a future core number.
- Every managed skill and agent starts by telling to read its supplement, if present.

## Rule numbers

`A*` architecture, `C*` principles, `S*`/`T*` C# and tests, `W*`/`WT*` React, `P*`/`PT*` Python, `RS*`/`RT*` Rust,
`MR*`/`MT*` mobile app, `PB*` Protobuf, `UX*` design, `O*` orchestration, `G*` Git, `DOC*` documentation, `CI*`
pipelines, `K*` cluster. A number is never changed or reused: projects refer to it. A cancelled rule leaves a line
"cancelled".

## Lock

`.claude/harness.lock.json` in a project is committed and stores the hash of every managed file at update time:

| State | What happened | What `apply` does |
| --- | --- | --- |
| `current` | matches the core | nothing |
| `new`, `deleted` | the project has no such file | creates |
| `outdated` | the core changed | updates |
| `modified` | the file was changed in the project | skips |
| `diverged` | the file existed before connecting and differs | skips |
| `removed` | the core dropped the file | deletes |
| `removed-modified` | the core dropped it, the project had edited it | skips |

Merge what was skipped first (skill `harness-collect`), then hand it over with `--take-core <path>`.
