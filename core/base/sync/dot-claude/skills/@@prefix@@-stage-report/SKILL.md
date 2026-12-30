---
name: @@prefix@@-stage-report
description: Close a roadmap stage with documentation — check the stage result (and every parallel track, if any) against ROADMAP.md, refresh the per-step descriptions, write the short stage report docs/NN-<stage>.md (what was built, what was learned, numbers, deviations from the plan, readiness for the next stage) and update the "Current state" section of CLAUDE.md. Use when a stage is finished or when asked for the status or readiness of a stage.
argument-hint: "Stage number, e.g. '2'"
user-invocable: true
---

# Stage report

Managed Harness file. First read the supplement `docs/engineering/local/skill-stage-report.md`, if present; it wins on
conflict.

## Input

```text
$ARGUMENTS
```

## 1. Gather facts (physically, not from memory)

1. `ROADMAP.md`: the stage section: items, «Результат», «Що вивчаємо»; if there are tracks: owners, inputs, outputs,
   "done" criteria.
2. Code and artifacts of the stage: `Glob` over the matching folders, `git log --oneline` for the stage period (by
   tracks, if present).
3. Full gates: `sh tools/gates.sh --full`; the result goes into the report. What the script skipped is «пропущено»
   (SKIPPED) with a reason, not «пройдено» (passed).
4. Step descriptions `docs/NN-<stage>/*.md`, if present.

Delegate gathering of facts and numbers (`Explore`, `model: sonnet`). Comparison with the plan, conclusions and
«Готовність до етапу N+1» write yourself: this is L3 (O3).

## 2. Compare with the plan

A table "ROADMAP item → state (done / partly / no) → evidence (file, command, number)". "Done" without evidence is not
written. Deviations from the plan go in a separate list with a reason.

If there are parallel tracks, also a table "track → owner → state → evidence → contracts (fulfilled / diverging)".
Judge another's track only by artifacts in the repository; no evidence: "state unknown, clarify with the owner".

## 3. Update step descriptions

Where code diverged from a description: the `@@prefix@@-describe-step` skill (status «проєкт» → «реалізовано»). Steps
are independent: they can be given to subagents, one per file.

## 4. Write the report `docs/NN-<stage>.md`

The report is written in Ukrainian.

```markdown
# Етап N. <Назва> — звіт

## Що зроблено            — 5–10 рядків, із посиланнями на файли
## Звірка з ROADMAP       — таблиця з п. 2
## Стан по треках         — лише якщо вони є: власник, стан, контракти, що блокує сусідній трек
## Числа                  — обсяги коду й даних, тести, час прогону (лише виміряне)
## Що вивчили             — відповідь на «Що вивчаємо» з ROADMAP своїми словами
## Відхилення і борги     — що свідомо відкладено і куди
## Готовність до етапу N+1 — що наступний етап отримує на вхід і чого йому ще бракує
```

Size: 1–2 pages. The report is always a separate file `docs/NN-<stage>.md`; descriptions, decisions and reference
documents of the stage are in the folder `docs/NN-<stage>/`.

## 5. Update the project state

- `CLAUDE.md`, "Current state" («Поточний стан» in older files): stage mark, 2–4 lines on what exists and what does
  not yet. Details are in the report.
- `ROADMAP.md`: mark what is done; fix outdated facts. Several people work: as a small separate commit (O11).
- `README.md`: new launch commands and what the stage gave the user (what to run, what appears, how to read it).

At the end: `python tools/check_markdown.py`, 0 findings.

## 6. Report to the user

Briefly: stage state in one sentence, track states (if any), what is not done, which decisions are needed before the
next stage.
