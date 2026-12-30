# CLAUDE.md — Harness

A shared harness for several projects: rules, code styles, agents, skills and check tools. A general change is made
**here, once**,
and rolled out to all connected projects.

Talk to the user in Ukrainian. Everything agents read, code, comments and commits are in English; what stays Ukrainian
is listed in
`docs/harness-format.md`, section "Language". `README.md` and `docs/decisions.md` are for people, in Ukrainian.

## The repository is public

- Only `projects.local.json` (ignored by git) knows the connected projects. Commits, branches, documents and examples
  contain none of
  their names, domains, entities, paths, addresses, people or decision numbers. Examples use a fictional shop:
  `Orders`, `Catalog`.
- Working notes about projects live only in `private/` (also ignored).
- `tools/private_scan.py` checks files, commit messages and history; git hooks run it. A finding is fixed, not
  bypassed: `--no-verify`
  is forbidden, `scan:allow` is only for fictional data in tests.
- The scanner knows only listed words. Before a commit reread the diff yourself: could it reveal a project?

## Where things are

| Path | What is there |
| --- | --- |
| `core/<module>/sync/` | managed files that projects receive whole |
| `core/<module>/seed/` | starter files for a new project, installed once |
| `docs/harness-format.md` | core format, language, variables, `local/` supplements, file states |
| `docs/decisions.md` | decisions about the harness itself (`H*`) |
| `tools/harness.py` | `status`, `news`, `diff`, `apply`, `seed` |
| `tools/session_usage.py` | tokens, context and MCP from session logs |
| `tools/private_scan.py` | search for private content |
| `projects.local.json` | project registry; the sample is in the skill `harness-connect-project` |

Modules: `base` (for all), `pipeline`, `csharp`, `services`, `web`, `design`, `python`, `rust`, `mobile`, `devops`.

## Skills

| Task | Skill |
| --- | --- |
| Build a harness for a project and connect it | `harness-connect-project` |
| Collect new edits from projects into the core | `harness-collect` |
| Roll the core out to the projects | `harness-sync` |
| Write or change a rule, skill, agent, module | `harness-build` |
| Measure cost, make it cheaper, configure MCP, remove duplicates | `harness-optimize` |

Agents live in `.claude/agents/`; the coordinator calls them from the skills:

| Agent | What it does | Skill |
| --- | --- | --- |
| `harness-merger` | merges edits from projects into one area of the core | `harness-collect`, `harness-connect-project` |
| `harness-syncer` | updates one project in its worktree, runs the gates | `harness-sync` |
| `harness-writer` | writes a rule, skill, agent or tool | `harness-build` |
| `harness-auditor` | read-only: contradictions, duplicates, stale, private | `harness-optimize`, before publishing |

The coordinator keeps: talking to the user, choosing a project's harness, MCP approval, decisions on contradictions,
checking reports.

Usual order: `harness-collect` → the user's decisions on differences → commit here → `harness-sync`.

## Orchestration

Full rules: `core/base/sync/docs/engineering/orchestration.md` (`O*`); they apply here too.

- **One coordinator — the chat where the user writes.** It creates sub-sessions and subagents, briefs them, checks
  results, merges and
  archives. Sub-sessions do not talk to the user: they return questions to the coordinator.
- It makes a coherent change of up to ~10 files itself. It calls subagents for two or more independent parts; each
  gets its own files.
- A report is a claim, not proof: check the diff and the gates before saying "done".

## Only on the user's word

- a push and anything on GitHub;
- writing to a connected project (`apply`, `seed`, branch, commit). "Update the projects" allows a branch and a commit
  in each, but not a
  merge or a push;
- the list of MCP servers and tools for each project;
- `--take-core`: it replaces the project's version. First show what disappears;
- a contradiction between projects where no version is clearly newer or more general.

## Gates

```sh
python -m unittest discover -s tests
python core/base/sync/tools/check_markdown.py --summary
python tools/private_scan.py
```

If `core/csharp/` changed, also `python tools/render_example.py <empty folder>` and in it `dotnet test
tools/CSharpStyleCheck.Tests`:
the project does not build inside `core/` itself. If `*.sh` changed, `sh -n`.
At the end of the reply say what was checked and what was not.
