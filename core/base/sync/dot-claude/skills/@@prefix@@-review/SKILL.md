---
name: @@prefix@@-review
description: Review code against the project's rules by running @@prefix@@-reviewer agents, one per language — C# (A*, S*, T*), TypeScript/React (W*, WT*), Python (P*, PT*), Rust, mobile (MR*, MT*) — then report or fix the violations. Use when asked to review, check style, or audit a folder or file set in this repository.
argument-hint: "Files or folders to review; add --fix to apply fixes"
user-invocable: true
---

# Review by project rules

> Managed Harness file. First read the supplement `docs/engineering/local/skill-review.md`, if present; it wins on
> conflict.

## Input

```text
$ARGUMENTS
```

## 1. Scope

- Files or folders given: take them. Not given: branch changes: `git diff --name-only $(git merge-base @@branch@@ HEAD)`
  and new files from `git status --porcelain`. No changes: ask what to review.
- Do not mix languages in one reviewer. Over 25 files: split by module; up to 4 reviewers in parallel, in one message.
- A contract change (`.proto`) goes to a reviewer that sees both server and clients, or to a separate one only for A13.
- Mobile code goes to the `@@prefix@@-mobile-reviewer` agent, if present; the rest to `@@prefix@@-reviewer`.

Gates first: the reviewer looks for what the machine does not see. If they have not yet run for this code state, run
selective `sh tools/gates.sh` yourself (no script: "Quality gates" of the language style file), and add red to the
report.

## 2. Launch

```text
Language: C# | React | Python | Rust | Mobile
Files: <paths>
Mode: changed-code | full-audit
Base: <commit or branch to compare with; for changed-code>
Context: <what the change is, 1–2 sentences; "refactoring" if behavior must not change; or "audit of existing code">
Gates: <what passed, what is red, what was not run>
Opus because: <reason>                                        (only if model: opus)
```

By default the reviewer is on Sonnet. `model: opus` only with a reason (O2): non-trivial computations and rounding,
money, session and secrets, data migration, races and stateful algorithms, basic data flow or application theme. Give
only that part to a separate reviewer. Do not pass your own assumptions about violations: it reads the code itself.

## 3. Result

- A report without rules files in "Rules read" is not a review: start it again.
- Group findings by rule and file. First wrong behavior, security, data loss; then architecture and boundaries (`A*`,
  `W6`, `W12`, `W32`, `W33`), tests, the rest.
- Without `--fix`: show the report and ask whether to fix.
- With `--fix`: fix small ones yourself, the rest to a new implementer of the matching language: up to ~15 lines
  `file:line — Fix` per agent, without rereading the module (O9). Selective gates between fixes, `sh tools/gates.sh
  --full` once at the end. Repeat review only of affected files and only if there were findings about architecture,
  security or wrong behavior.
