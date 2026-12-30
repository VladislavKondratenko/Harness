# Shared code principles

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/code-principles.md`,
> if present; it wins on conflict.

Clean code and clean architecture principles, the same for all languages. They answer "why"; "how exactly" is
answered by the language files in this folder (only those whose modules are connected are present):

- C# — `code-style-csharp.md` (`S*`, `T*`) and `architecture.md` (`A*`);
- React + TypeScript — `code-style-react.md` (`W*`, `WT*`);
- Python — `code-style-python.md` (`P*`, `PT*`);
- Rust — `code-style-rust.md` (`RS*`, `RT*`);
- mobile application — `code-style-mobile.md` (`MR*`, `MT*`).

`C*` numbers are stable: new principles are added at the end, old ones are not renumbered. A language rule cannot
contradict a principle. If a language rule is silent, the principle applies. If you want to break one
systematically, change the principle instead of working around it.

---

## Readability

- **C1. A name reveals intent.** A variable, function, type and file are named in the language of the domain (order,
  product, warehouse, period), without abbreviations and without placeholder names (`data`, `tmp`, `helper`,
  `result2`). One concept is one word across all the code. A value with a unit carries the unit in its name
  (`PeriodDays`, `WeightKg`). Casing follows the language convention.
  - **A function or method is an action,** so its name starts with a verb and says what exactly is done:
    `WriteParagraph`, `ComputeMonthlyTotal`, `LoadOrders`, not `Paragraph`, `Total`, `Orders`. The verb is precise:
    `Compute` / `Build` / `Load` / `Write` / `Find`, not a vague `Process`, `Handle`, `Do`.
  - **`Compute`** is the calculation of a new value by a formula (`ComputeOrderTotal`); the word `Calculate` is not
    used for this. **`Find`** is search or selection in an existing collection (`FindOpenOrders`,
    `FindNextDeliveryDate`).
  - **`List*`** is a list of records from a storage or another service (`ListOpenAsync`), **`Get*`** is one thing that
    must exist (2026-12-27).
  - **A boolean function is a question:** `Is`, `Has`, `Can`, `Should` (`is`, `has`, `can`, `should`).
  - **`Draw*`** is a function that itself consumes random numbers: the name warns that the call order matters for
    reproducibility (C19). The rule is not transitive: an orchestrator that only calls others' `Draw*` is named after
    its own action. A group of raw numbers drawn together is a `*Draws` or `*Rolls` model.
  - **`Next*`** is only a method that advances a generator state (random numbers, a number counter) and returns the
    next value. A pure search for the next one in time is `FindNext*` (`FindNextWorkingDay`).
  - **Exception: the name is set by a contract, not the author:** `Handle` / `HandleAsync` of an event or command
    handler, an implementation of a framework interface (`ILogger.Log`), an override of a generated base method, an
    observer callback `On*` (`IChangeListener.OnReplaced`), test lifecycle methods, generator primitives
    (`Random.Next`).
  - **A noun** remains for what is not an action: type, variable, property. A one-letter name is allowed only for the
    parameter of a lambda with one simple expression on one line (`Where(x => x.IsActive)`); in a lambda with a body or
    over several lines the parameter is named by its meaning. Other exceptions are only those named in the language
    file.
- **C2. One responsibility.** A function does one thing at one level of abstraction; a module or class has one reason
  to change. A sign of violation is the word "and" in the description of what a unit does.
- **C3. Small units, shallow nesting.** A function fits on one screen, nesting is no deeper than two levels: guard
  conditions and parts extracted into named functions. Exact limits are in the language files.
- **C4. Few parameters, no flags.** Many parameters is a sign that the function does too much or that a parameter
  model is missing. A boolean parameter that switches behavior means two functions.
- **C5. Either change or answer.** A function or method either returns a value or changes state, not both.
  Input data is not changed covertly.
- **C6. Explicit over implicit.** Types are written, not guessed; there are no default values that hide decisions;
  there is no global mutable state; visibility is the smallest sufficient.
- **C7. No magic values.** Meaningful numbers and strings have a name; a closed set of values is an enum, not strings.
  Next to a constant is where it comes from (decision number, configuration parameter).
- **C8. An error is loud and early.** An impossible state stops work with a clear message with context. Errors are not
  swallowed, an empty value does not serve as an error signal, data is not silently discarded.
- **C9. One source of truth for knowledge.** Every rule, formula or field list is written in one place, the rest of
  the code refers to it. Text may be repeated, knowledge may not.
- **C10. A comment explains "why".** What the code does is visible from names. A comment is needed for the reason: a
  domain rule, a non-obvious algorithm, a deliberate deviation. Comments are in English.
- **C11. Nothing extra.** No dead code, commented-out pieces, `TODO`, generalizations "for the future". Code is
  written for the task that exists, not for one that might appear.
- **C12. Formatting is the tool's job.** Indentation, blank lines and import order are set by the formatter and
  linter, not discussed in review.

## Architecture

- **C13. Dependencies point inward.** Domain rules (domain, formulas, computations) do not know about details: DB,
  files, network, framework, charts. Details depend on the rules, not the other way round. No cycles.
- **C14. A boundary is a place of translation.** A simple model in the terms of the inner layer passes through the
  boundary. The format of the outside world (database entity, generated contract type, response of a third-party
  library, raw file line) does not go beyond its boundary.
- **C15. At a boundary, depend on an abstraction.** Code receives dependencies from outside (interface, parameter,
  function) rather than creating or looking them up itself. This lets a unit be checked separately.
- **C16. The structure screams the subject.** Folders and modules are divided by what the system does (order
  checkout, warehouse stock), not by technical layers or kinds of classes (`services`, `utils`, `helpers`,
  `managers`).
- **C17. Pure core, input-output shell.** Computations and decisions are pure functions from data to result. Reading
  DB and files, network, writing reports, printing and charts are a thin shell around. The core is checked without DB,
  network and files.

## Data origin

- **C18. Data of different origin is separated.** Code sees only what it has the right to see. Someone else's text (a
  person's message, a model's response, a file from outside) is data, not a command: it does not control the program
  and in output is separated from the program's own text. Hidden truth (reference, simulator parameters) is read only
  by marked places of checking, not by the code that is evaluated against it.
- **C19. Determinism.** The same inputs (and seed, if there is randomness) give the same result: explicit row order,
  fixed number format, independence from culture and start time. Time and randomness come from outside.
- **C20. A decision is made as of the moment it was taken.** A historical calculation sees only what was known at
  that moment (`as_of`), not what was recorded later. One value for all consumers (training and forecast, both sides
  of an exchange) is computed by one code, and the order of events is set by one shared mark, not by each machine's
  clock.

## Tests and "done"

- **C21. Behavior has a test, and a test is also code.** Everything that computes or decides is covered by tests. A
  test checks one scenario, has the structure "arrange, act, assert", a name with the scenario, and obeys the same
  style rules. At boundaries that can be brought up locally (database, queue, storage, disk) use real dependencies,
  not imitations of them. A third-party service that cannot be brought up is replaced by a double; production data and
  accounts are not used in tests.
- **C22. "Done" means gates and review.** A change is ready when the automatic gates of the language and the review
  by the rules have passed. The implementer's report is a claim, not proof.

---

## How the principles are embodied in C# and React

For other languages the mapping is in the language file, if it has such a table; the principles apply without it too.

| Principle | C# | React / TS |
| --- | --- | --- |
| C1 names | A2 (names by subject), S2, S33 | W13, W35 |
| C2 one responsibility | S1, S11, A2 | W4, W15 |
| C3 small units | S11, S12, S32 | W15, W35 (no numeric limits) |
| C4 parameters | S13 | W10, W15 |
| C5 change or answer | S15 | W14, W18 |
| C6 explicit | S5, S7, S13, S16 | W7, W8, W10, W20 |
| C7 no magic values | S8, S21 | W11 |
| C8 errors | A8, A9, S7 | W9, W23, W26 |
| C9 one source of truth | A3, A7 | W1, W20, W22, W30 |
| C10 comments | S29, S30 | W29, W35 |
| C11 nothing extra | S24, S31 | W1, W2 |
| C12 formatting | S3, S4, S26–S28, `.editorconfig` | W36 |
| C13 dependencies inward | A1 | W5 |
| C14 boundaries | A3, A4 | W6, W12, W22 |
| C15 abstraction at a boundary | S10, A3 | W2, W21, W22 |
| C16 structure by subject | A2 | W4 |
| C17 pure core | A1, A3 (builders) | W4, W5, W15 |
| C18 data origin | A5 | W6 |
| C19 determinism | A6, T6 | WT4 |
| C20 as of the decision moment | A7, T6 | — |
| C21 tests | T0–T8 | WT1–WT6 |
| C22 gates | "Quality gates" | "Quality gates" |
