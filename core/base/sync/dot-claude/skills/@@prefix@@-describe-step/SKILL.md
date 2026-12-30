---
name: @@prefix@@-describe-step
description: Write or refresh the descriptive (explanatory) document for one process step of a stage — what happens in the step, why, inputs and outputs, rules, formulas and parameters, edge cases, how to verify it, open questions for the user. Use before coding a step (design description to agree on) and after coding it (bring the description in line with the code). One step = one file in docs/NN-<stage>/.
argument-hint: "Stage and step, e.g. 'етап 2, крок: резервування товару'"
user-invocable: true
---

# Descriptive document of a step

Managed Harness file. First read the supplement `docs/engineering/local/skill-describe-step.md`, if present; it wins on
conflict.

## Input

```text
$ARGUMENTS
```

The goal of the document is for the user to **understand the process**, not to document the code. After reading it they
must be able to explain in their own words what happens at this step and why exactly so. The domain is defined by the
user, not the agent.

The implementer is the `@@prefix@@-doc-writer` agent, one per file; Sonnet is enough to check a finished description
against the code. The main chat does not write the document itself: it gives type and method names of the step in the
brief and checks the joints between files by the reports (O9).

## 1. Read before writing

1. `CLAUDE.md`: project principles.
2. `ROADMAP.md`: the stage section. If there is a `docs/engineering/documentation.md` pipeline, also the intents
   `F-NNN` and architecture (`K-NNN`, ADR) the track refers to: only the needed sections.
3. Domain documentation in `docs/` and the step's code (entities, contracts), physically, not from memory.
4. `docs/NN-<stage>/README.md`: shared agreements, step map, boundaries between steps.
5. The step's code already exists: read selectively (`Grep -n` → `Read` of the range). The description must match the
   code, discrepancies named.

## 2. Where to write

`docs/NN-<stage>/MM-<step>.md`. One step, one file. Do not touch files of other steps: a contradiction with a neighbor
goes to «Відкриті питання».

## 3. Document structure (mandatory, exactly in this order)

The document is written in Ukrainian.

```markdown
# Етап N, крок M. <Назва>

> Статус: проєкт | узгоджено | реалізовано. Останнє оновлення: РРРР-ММ-ДД.
> Трек, власник; фічі F-…; контракти K-…; ADR-…  (рядок лише за наявності конвеєра)

## Навіщо цей крок
2–4 речення: яку потребу він закриває і що без нього зламалося б далі.

## Як це відбувається в житті
Коротко, людською мовою: хто що робить і де це зараз фіксується.

## Вхід і вихід
Таблиця: що крок читає (дані, повідомлення, параметри, конфігурація) → що він пише (таблиці й поля, файли, події).

## Алгоритм
Пронумеровані кроки. Формули — у блоках коду, кожна змінна пояснена.
Один наскрізний **приклад**, пройдений вручну від входу до виходу: зі справжніми числами чи текстами.

## Параметри
Таблиця: параметр | значення за замовчуванням | діапазон | чому таке | де живе.

## Крайні випадки
Пропуски, дублікати, помилкові входи, одночасні дії, обрив зв'язку; що відбувається на межах (порожні дані, нульові
й від'ємні значення, кінець періоду, великий обсяг).

## Як перевірити, що крок працює
3–6 конкретних перевірок: інваріанти для тестів і перевірки «очима» (запит, екран) — що має бути завжди.

## Відкриті питання до людини
Нумерований список рішень, які не можна прийняти без неї: варіанти, рекомендація, наслідок.

## Прогалини схеми
Чого бракує в даних чи домені для цього кроку (або «немає»). Лише перелік: схему змінює окрема одиниця роботи.
```

## 4. Writing rules

- In Ukrainian; identifiers as in code.
- Every number has a justification or is marked «припущення» (assumption). Do not invent precision that is not there.
- Explain a special term in one sentence at first use.
- Do not invent domain rules: what the user has not defined yet goes to «Відкриті питання».
- Do not duplicate neighboring steps: link to their files.
- Size: 150–350 lines. More: the step must be split.
- Rules, formulas and formats are project decisions: until agreed with the user the status stays «проєкт».
- In a table cell always write `|` as `\|`, inside `` `code` `` too. A blank line before a table; separator `| --- |`;
  headings without skipping a level; every code block closed.

## 5. After writing

1. Reread the document with a reader's eyes: can the process be explained from it without code?
2. Check names of types, fields, commands and parameters against the code (`Grep`).
3. Add a line about the file to the `README.md` of the stage folder if it is not there. When there are several files at
   once, the main chat does it, so that agents do not write the same file.
4. `python tools/check_markdown.py <file>`: 0 findings. Fix a finding, do not explain it.
5. In the report: path, 3–5 main decisions of the step, open questions, schema gaps.
