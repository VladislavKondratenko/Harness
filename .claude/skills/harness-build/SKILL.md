---
name: harness-build
description: Write or change a rule, skill, agent, check tool or module in core/. Use when the user gives a remark that should become a shared rule, asks for a new agent or skill for the projects, or says "додай правило", "зроби агента", "новий модуль".
---

# Build a part of the harness

Core format, language, variables and numbers: `docs/harness-format.md`. Read a neighboring file of the same kind and
keep to
its structure.

## What to create

Take the first that is enough:

1. **Check** (`.editorconfig`, linter, script) — when a machine can see the violation. More reliable than text and
   costs no context.
2. **Rule** in `docs/engineering/` — a decision checked by the user or a reviewer.
3. **Skill** — a repeated sequence of actions; loaded only when needed.
4. **Agent** — the same work many times, with its own context and a clear report.
5. **Line in the project's `CLAUDE.md`** — only what every conversation needs.

A one-off case does not become a rule.

You and the user decide whether a part is needed and which kind. Write small ones yourself; give a large part or several
independent ones to `harness-writer`.

## How to write

- **Rule**: number, name as a requirement, boundary, date if it came from a remark. The reason in one sentence when it
  is not
  obvious. An example when the rule could be read two ways without it. A rule lives in one place, others refer to its
  number.
- **Skill**: `description` in English says *what* it does and *when* to call it, with the words the user says, in
  Ukrainian.
  The body holds steps, decisions, commands; reference material goes to a separate file next to it.
- **Agent**: one role; `model`, `effort` and explicit `tools` in the frontmatter. In the text: what to read, limits,
  when to
  stop and return a question, gates, report format. An agent does not see the conversation: everything it needs is in
  it or
  in the brief.
- **Tool**: no dependencies outside the module's stack, project specifics through a variable or a `*.local.*` file,
  with a test.
- Core skills and agents start by telling to read the project supplement, if present.

`sync` or `seed`: if the project will inevitably edit the file, `seed`; otherwise `sync`.

A new module is a folder `core/<name>/` and a line in `CLAUDE.md`, when not every project with an existing module
needs the part.

## Check

The gates from `CLAUDE.md`. Try a skill or agent on a real task in one project before rolling it out; if you did not,
say so in
the report. Then `harness-sync`.
