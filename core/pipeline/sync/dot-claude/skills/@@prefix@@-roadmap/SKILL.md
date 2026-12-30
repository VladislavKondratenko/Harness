---
name: @@prefix@@-roadmap
description: Plan or revise the roadmap — split agreed intents and the architecture into stages, and every stage into parallel tracks with one owner each, explicit inputs (F-NNN, K-NNN), outputs, contract-first dependencies and a definition of done, so tracks can be executed at the same time by different people or subsessions. Third stage of the documentation pipeline. Writes ROADMAP.md and docs/NN-<stage>/README.md. Use when forecasting the roadmap, adding a stage, or re-planning after a change.
argument-hint: "What we plan, e.g. 'перша версія за F-001..F-006' or 'перепланувати етап 2'"
user-invocable: true
---

# Plan (pipeline stage 3)

Managed Harness file. First read the supplement `docs/engineering/local/skill-roadmap.md`, if present; it wins on
conflict.

## Input

```text
$ARGUMENTS
```

Rules: `docs/engineering/documentation.md` (`DOC1`, `DOC6`) and `docs/engineering/orchestration.md` (`O11`). Input:
intents `в архітектурі` and documents in `docs/architecture/` (contracts `K-NNN`, traceability).

## 1. Plan principles

- A **stage** gives a result that can be shown to the end user (a vertical slice), not a layer of code.
- A **track** is an independent part of a stage with one owner; the owner carries it out with their main chat.
- **Contract first.** If track B consumes what track A makes (API, schema, design tokens, mockup), the first step of the
  stage fixes a contract `K-NNN` as a separate small change agreed by both. Then A and B run in parallel, B against a
  mock.
- Tracks of one stage do not write the same files (the «Файли й теки» table is mandatory).
- Design runs one step ahead of screen implementation: the mockup of stage N may go together with the server of stage N
  and the client of stage N−1.
- A stage is up to 2–3 weeks of work; a track is one branch.

## 2. `ROADMAP.md` format

The document is written in Ukrainian.

```markdown
# ROADMAP

> Останнє оновлення: РРРР-ММ-ДД. Конвеєр: docs/engineering/documentation.md.

## Огляд
Table: етап | мета | фічі F-… | статус.

## Етап N. <Назва>
**Мета:** what the end user will get.
**Фічі:** F-…  **Архітектура:** ADR-…, K-…
**Що вивчаємо:** the stage's hypotheses.

### Контракти етапу
Table: K-NNN | що | власник | споживачі | готовність.

### Треки
Table: S<N>.<T> | назва | власник | вхід | вихід | залежить від (only K-…) | статус.

### Файли й теки
Table: трек | the folders and files it writes.

### Готово, коли
List of verifiable criteria of the stage.
```

## 3. Stage folder `docs/NN-<stage>/README.md`

A map of each track's steps: step → description file (`MM-<step>.md`, skill `@@prefix@@-describe-step`) → owner →
status. Next to it: the stage's shared agreements and decisions `00-decisions.md`. The documents are written in
Ukrainian.

## 4. `@@prefix@@-roadmap-writer` agent

One agent writes `ROADMAP.md` (or the section of one stage) and `docs/NN-<stage>/README.md` of the new stage. Brief:
`F-NNN` scope, architecture documents, who takes what (if already said), known time limits.

## 5. After the agent (main chat)

1. Check parallelism: for each pair of tracks in a stage there are no shared files, the dependency is only through
   `K-NNN`, the contract comes first.
2. The distribution of tracks is a proposal: the product owner approves, and each participant their own tracks.
3. Intents in scope: status `в плані`.
4. `python tools/check_markdown.py ROADMAP.md docs`: 0 findings.
5. To the user: a table of stages and tracks with owners; which contracts to agree first.
