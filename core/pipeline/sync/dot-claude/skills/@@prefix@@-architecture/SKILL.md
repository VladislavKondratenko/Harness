---
name: @@prefix@@-architecture
description: Design or revise the system architecture from agreed feature intents — system context, components and services, data ownership, external integrations, contracts between roadmap tracks (K-NNN), architecture decision records (ADR-NNN) and the traceability matrix F-NNN → components. Second stage of the documentation pipeline; also confirms or replaces the shared baseline in docs/engineering/architecture.md. Use after intents are agreed, when a new intent does not fit the current architecture, or when asked to forecast the architecture.
argument-hint: "Scope, e.g. 'вся система за F-001..F-008' or 'ADR: вибір платіжного провайдера'"
user-invocable: true
---

# Architecture (pipeline stage 2)

Managed Harness file. First read the supplement `docs/engineering/local/skill-architecture.md`, if present; it wins on
conflict.

## Input

```text
$ARGUMENTS
```

Pipeline rules: `docs/engineering/documentation.md` (`DOC*`). The stage input is intents with status `узгоджено`. Code
rules: `docs/engineering/architecture.md` (`A*`), if present: the shared starting baseline. This stage either confirms
its items or replaces them for the project through an ADR.

## 1. Main chat: scope and questions

1. The list of `F-NNN` in scope; intents with status `чернетка` are not taken into scope (or approve them first).
2. Discuss big decisions with the user before launching agents: service boundaries, data model, external vendors
   (including AI models), where personal data lives, authentication, offline and mobile clients, where it is deployed.
3. Split into documents: one agent, one file.

## 2. Documents in `docs/architecture/`

The documents are written in Ukrainian.

| File | Content |
| --- | --- |
| `README.md` | map of documents, statuses, what is confirmed from the shared baseline |
| `00-overview.md` | system context (C4, levels 1–2): users, clients, services, external systems |
| `NN-<topic>.md` | one topic: a service or module, data and privacy, clients and API, authentication … |
| `contracts.md` | register of `K-NNN` contracts: what, owner, consumers, where the artifact lives |
| `traceability.md` | matrix `F-NNN → components → contracts → tracks` |
| `adr/ADR-NNN-<slug>.md` | one decision: context, options, decision, consequences |

Diagrams are Mermaid. Template of a topic document:

```markdown
# <Тема>

> Статус: проєкт | узгоджено. Останнє оновлення: РРРР-ММ-ДД. Фічі: F-…; ADR: ADR-…

## Призначення
## Компоненти і відповідальність
## Дані: що належить кому
## Взаємодії (діаграма + таблиця викликів)
## Контракти (K-NNN)
## Нефункціональні вимоги (лише сказані людьми або позначені «припущення»)
## Ризики
## Відкриті питання
```

ADR template:

```markdown
# ADR-NNN. <Рішення>

> Статус: запропоновано | прийнято | замінено ADR-NNN. Дата. Учасники.

## Контекст
## Варіанти (таблиця: варіант, плюси, мінуси, ціна)
## Рішення
## Наслідки (які правила змінює, які треки зачіпає)
```

## 3. `@@prefix@@-architecture-writer` agents

Brief: file, `F-NNN` scope, decisions already made (describe without alternatives), what to put in «Відкриті питання».
Independent topics in parallel; after them one agent or the main chat compiles `contracts.md` and `traceability.md`
(DOC5).

## 4. After the agents (main chat)

1. Resolve contradictions between topics from the reports: data boundaries, duplicated responsibility, a contract
   without an owner.
2. ADRs with status `запропоновано` go to the user for a decision; if one touches someone else's track, to its owner
   too.
3. An accepted ADR that changes a shared rule: a supplement in `docs/engineering/local/` in the same commit: do not edit
   the managed file.
4. Intents in scope: status `в архітектурі`.
5. `python tools/check_markdown.py docs/architecture`: 0 findings.
