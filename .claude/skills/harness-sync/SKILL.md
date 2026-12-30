---
name: harness-sync
description: Roll the current core out to all connected projects, each on its own branch in a separate worktree, run the project's gates and report. Use when the user says "онови проєкти", "синхронізуй", "рознеси зміни", or after core/ changed and the projects should receive it.
---

# Roll the core out to the projects

Needs the user's word for the update. That word does not allow merging or pushing in the projects.

## 1. Before you start

- The core is committed, the gates are green.
- `python tools/harness.py news`: something is not collected — `harness-collect` first, otherwise projects receive a version
  older than their own.
- `python tools/harness.py status -v`: `modified`, `diverged`, `removed-modified` — also `harness-collect`.

## 2. Each project in its own worktree

Do not touch the main folder: someone else's work may be there.

```sh
git -C <folder> worktree add <temporary folder> -b harness/sync-<date> <working branch>
python tools/harness.py apply <project> --into <temporary folder> --dry-run
python tools/harness.py apply <project> --into <temporary folder>
```

Exit code 2 — something was skipped: name the files in the report, never use `--take-core` without the user's consent.

Then in the same folder:

1. Read the diff. If a rule's number or content changed, check references in `CLAUDE.md` and `docs/engineering/local/`.
2. The project's gates. If a new rule breaks old code, do not rewrite the code: count the violations and come back with a question.
3. Commit `Update harness` to the branch. Commit and branch names follow the project's rules if they differ.

You create the worktrees; for two or more projects give the steps inside them to `harness-syncer`, one per project. Still, never
run builds of several projects at the same time: they overload one machine.

## 3. Report to the user

For each project: branch, how many files, gates (or why they were not run), what was skipped, what needs a decision. Ask which
branches to merge. After the merge remove the worktree and branch, having checked with `git merge-base --is-ancestor` that
everything is merged.
