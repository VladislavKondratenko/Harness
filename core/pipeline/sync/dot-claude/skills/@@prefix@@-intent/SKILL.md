---
name: @@prefix@@-intent
description: Capture and structure a feature intent — turn what a participant said in chat into a feature folder docs/intent/NN-<slug>/ with the main spec 00-spec.md and detail files F-NNN-<slug>.md (problem, users, scenarios, behaviour, data, out of scope, success criteria, open questions), update the feature map docs/intent/README.md and the glossary. First stage of the documentation pipeline. Use whenever the user describes a feature, an idea or a change of how the product should work, or asks to refine an existing intent.
argument-hint: "What we describe, e.g. 'нова фіча: повернення товару' or 'уточнити F-003'"
user-invocable: true
---

# Feature intent (pipeline stage 1)

Managed Harness file. First read the supplement `docs/engineering/local/skill-intent.md`, if present; it wins on
conflict.

## Input

```text
$ARGUMENTS
```

Pipeline rules: `docs/engineering/documentation.md` (`DOC*`). This stage records **what** the user wants and **why**,
without **how** it will be done (that is stage 2, `@@prefix@@-architecture`).

## 1. Main chat: collect raw material

1. Write down the participant's words verbatim, the author and date. Infer nothing.
2. From `docs/intent/README.md` determine where this belongs: a refinement of an existing `F-NNN`, a new detail
   document in an existing folder, or (rarely) a new main feature (DOC2).
3. Thin material (no scenario and no result for the end user): first 3–5 short questions in chat, not an agent on
   nothing.
4. The new document's number is the next free `F-NNN` from the map; a new folder takes the next `NN`.

## 2. `@@prefix@@-intent-writer` agent

One agent, one file. Several independent features: several agents in parallel; the main chat updates the feature map and
glossary after them in one commit (DOC5).

Brief: feature number and name, author and date, verbatim quotes, what is already decided in chat, related `F-NNN`, mode
(`нова` / `уточнення`).

## 3. Main spec `docs/intent/NN-<slug>/00-spec.md`

Brings together all detail documents of the folder: briefly, with references to `F-NNN` and the numbers of their rules
and questions. The details remain the source; after each change of them the spec is updated. The document is written in
Ukrainian.

```markdown
# FG-NN. <Назва основної фічі>

> Статус: чернетка. Автор: … Оновлено: РРРР-ММ-ДД. Погоджено: —.
> Документи деталей: F-…, F-… Межує з: FG-…

## Суть
## Навіщо
## Хто користується
## Головні сценарії          — combined, each with a reference to F-NNN
## Ключові правила           — combined, «F-NNN п. N»; mark «сказав учасник» / «пропозиція»
## Роль AI                   — if present
## Дані
## Платформи
## Межі з іншими фічами
## Поза межами
## Критерії успіху
## Відкриті питання          — combined list «F-NNN п. N» by topic, in the order to ask them
## Документи деталей         — table: F-NNN, про що, статус
## Джерела                   — participants' quotes about the feature as a whole
```

## 4. Detail document `docs/intent/NN-<slug>/F-NNN-<slug>.md`

The document is written in Ukrainian.

```markdown
# F-NNN. <Назва фічі>

> Статус: чернетка. Автор: <хто>, РРРР-ММ-ДД. Погоджено: —.
> Пов'язані: F-…, залежить від: F-…

## Суть
1–3 sentences: what the end user gets.

## Навіщо
Which end-user problem it solves; what happens without the feature.

## Хто користується
Roles: only those named.

## Сценарії
Numbered "Користувач … → система … → результат". The main scenario first.

## Поведінка і правила
Rules said by the participant, each with a reference to a quote. No invented numbers.

## Роль AI
Only if present: what it generates, evaluates, advises; what it must not do; where a human is needed.

## Дані
What the feature knows about the end user (input) and what it stores (output), in domain terms, without a DB schema.

## Платформи
What must be where: web on a computer, web on a phone, mobile app.

## Поза межами
What is deliberately not included (and where it is deferred: `docs/deferred.md`).

## Критерії успіху
How the participant will know the feature works: observable signs, no invented metrics.

## Відкриті питання
Numbered: question → options → recommendation → whom to ask.

## Джерела
Verbatim quotes with date and author.
```

## 5. After the agent (main chat)

1. Read the report, selectively the file (essence, behavior, open questions).
2. Update `docs/intent/README.md` (a row in the feature map) and `docs/intent/glossary.md` (new `G-*` terms).
3. Deferred items go to `docs/deferred.md` with a reference to `F-NNN`.
4. `python tools/check_markdown.py docs/intent`: 0 findings.
5. To the user: the essence of the feature in one paragraph and the open questions as a list. Status `узгоджено` only
   after their "yes".
