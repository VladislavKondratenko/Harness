---
name: harness-collect
description: Collect new harness edits (rules, skills, agents, check tools) made inside connected projects, merge them into core/ without any project-specific or private content, and resolve files that sync skipped. Use when the user says "збери правки", "підтягни зміни з проєктів", "що нового в проєктах", or when harness status shows modified or diverged files.
---

# Collect edits from the projects

Here the projects are only read. Never switch their branches: another session may be working in the folder.

## 1. What is new

```sh
git -C <folder> fetch origin        # for a source like origin/…
python tools/harness.py news [project…]
python tools/harness.py status -v
```

`news` lists commits to the harness after `collected`. `modified` in `status` means a managed file was edited in the project.
Also look at branches the user mentioned: `git -C <folder> show <branch>:<file>`.

## 2. Where each edit goes

| Edit | Where |
| --- | --- |
| useful for any project with this stack | the core, skill `harness-build` |
| about one project's domain, service or decision | stays there, in `docs/engineering/local/` |
| a mix | the general part into the core, the rest into `local/` |
| two projects changed the same thing differently | the newer and more general one; not obvious — ask the user with both options |

When moving: remove names, entities and decision numbers, rewrite the example to the shop, keep the rule number, write it in
English. A new rule gets the next free core number; a project where it had another number is updated during the sync — write the
mapping to `private/`.

Up to ~10 files — merge them yourself. More — `harness-merger`, one per area (a module or two): the brief names its files,
sources, the user's priorities and the report file `private/merge/<area>.md`. Afterwards `harness-auditor` checks the seams
between areas.

## 3. Finish

1. The gates from `CLAUDE.md`; reread the diff yourself for private content.
2. Decisions on differences — a line `H*` in `docs/decisions.md`, without project names.
3. `collected` in the registry — the commit up to which edits are collected.
4. To the user: what was taken, what stayed in the projects, which decisions are needed. Next — `harness-sync`.
