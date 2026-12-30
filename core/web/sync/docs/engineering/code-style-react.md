# React + TypeScript code style

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/code-style-react.md`,
> if present; it wins on conflict.
>
> Stack: Vite, React 19, TypeScript (strict), CSS Modules, React Router, TanStack Query, `openapi-fetch` + zod, Vitest +
> Testing Library, npm. The application is in `web/`. The supplement names the component library (section below).

Frontend rules that implement the shared principles of [code-principles.md](code-principles.md) (`C*`). Look and
behaviour of screens are in `design-style.md` next to it (`UX*`), if the project has the design module. Numbers `W*` and
`WT*` are stable: reviews refer to them. Some rules are checked by `tsc`, ESLint and `tools/check-web-structure.mjs`,
the rest by review.

Requirement strength: **mandatory** — a violation only with an exception in the report (reason, boundary, removal
condition); **default** — may be departed from with an explanation in the report; **may** — an allowed choice.

---

## Component library

One choice per application, recorded in the project supplement; with no record, Material UI. Two component or icon
libraries are not mixed in one application (W34). The rules are the same, only the names differ:

| What | Material UI | Own design system |
| --- | --- | --- |
| Tokens | theme with `cssVariables` in `src/styles/`, `--mui-*` variables | tokens and CSS variables of the package |
| Components | MUI components and `components/base/` | package components; `components/base/` — only wrappers over them |
| Missing variant | theme `components` (`defaultProps`, `styleOverrides`) | a question to the system owner, not an own copy |
| Select and date fields | `Select`, `Autocomplete`, `@mui/x-date-pickers` inside `components/base/` | package fields |

Several applications: each has its own folder, gates (`--app <folder>`) and, if needed, its own library. The code of one
application does not import another's. Where `web/` is said below, read your application's folder.

## Simplicity

- **W1. Smallest complete solution (mandatory).** KISS, YAGNI, DRY, separation of responsibilities — no abstractions
  "for the future". Before a new component, hook, function, type, constant or dependency, find the existing one and its
  consumers; extend a compatible one rather than start a parallel one. Shared code is extracted when its meaning is
  settled; code alike in form but different in meaning is not merged.
- **W2. Nothing extra (mandatory).** No wrappers or translator hooks, no redundant state, no defensive branches for
  impossible failures, no abstractions that only rename an operation. Code, imports and abstractions the change made
  unneeded are removed after checking all consumers. Composition over inheritance, explicit data flow over hidden
  coupling.
- **W3. Scope of a change.** A change does not go beyond the agreed scope; a refactoring keeps visible behaviour unless
  its change was asked for.

## Structure and dependencies

- **W4. Separate layers.** Route composition, presentation, React logic, pure domain logic and external input/output are
  different modules. Application skeleton (folders are created only when needed):

    ```text
    src/
      app/                  # startup, providers, application configuration
      layouts/              # shared page layouts
      pages/<Area>/         # pages of an area; large ones: subcase folders by subject
      components/base/      # UI primitives with no domain knowledge
      components/<Subject>/ # shared components of a subject (orders table, product card)
      api/<Area>/           # HTTP clients by area, DTOs, response validation
      hooks/                # shared hooks
      format/               # pure date and number formatting functions (no React, UI or api/)
      styles/               # theme or token wiring and global styles
      i18n/                 # translations, if there are several languages (W29)
      test/                 # shared test helpers (render with providers)
    ```

    There are no catch-all folders `utils/`, `helpers/`, `types/`, `constants/`, `services/`, `common/`, `models/`: a
    pure function, type or constant lives next to its owner or in a module named after the subject. A page growing in
    several directions is split into subcase folders named by subject or action (`pages/Orders/Checkout/`); files of one
    subject stay together.

    The structure script sees the names of these folders, except `models/`, and `.js`/`.jsx` files. The `models/`
    folder, the split into layers and the place of a module are checked by review.

- **W5. Dependency direction (mandatory).** `components/base/` does not depend on pages, routing, domain state or
  scenarios. Shared modules do not import page internals. Pure logic does not depend on React or application state.
  `api/` does not import components. No cycles; another module's internals are not imported past its public API. Path
  aliases are the same everywhere: inside `src` import only through `@/`, without `./` and `../` (otherwise folder bans
  are bypassed); re-export index files only as a deliberate public API of a folder.
- **W6. Backend boundary.** The frontend sees only the project's HTTP API, not the database or files. Endpoints, fields
  and response codes are not invented — only those described in the API contract (`openapi/*.json`). What OpenAPI does
  not describe (for example WebSocket) has a written contract in `docs/`. Data not yet on the server: a
  question, not a guess. Only if the brief says so, the screen works on prepared data behind the same `api/<Area>/`
  interface; the build still always takes the server, and the report says so (UX49).

## TypeScript

- **W7. Strict mode (mandatory).** All code is TypeScript, `.tsx` only where there is JSX. `strict`,
  `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes` are enabled.
- **W8. No bypassing the compiler (mandatory).** Explicit or implicit `any` is forbidden; at an untrusted boundary use
  `unknown` and narrowing. No unsafe casts, double `as`, unjustified `!` or `@ts-ignore` / `@ts-expect-error` /
  `eslint-disable` directives to hide errors.
- **W9. States as types.** Absent values, optional fields and errors are modelled precisely. Mutually exclusive states
  (loading / data / empty / error; state of a background operation) are discriminated unions with an exhaustive check.
  Impossible combinations are unrepresentable.
- **W10. Explicit contracts.** Component props, public functions, module boundaries and non-trivial generics have
  explicit types; obvious local values use inference. `interface` — for extensible object contracts, `type` — for unions
  and type expressions. One subject — one type; different meaning — different types, even with the same fields.
  Type-only imports use `import type`.
- **W11. No magic values.** Finite sets are literal unions or typed constant objects; strings and numbers that encode a
  domain rule are named constants. A type or constant that became shared gets a new name and place if the old one
  misleads; all consumers are updated in the same change.
- **W12. Types are not validation (mandatory).** API responses, URL parameters and values from browser storage are
  validated at run time where correctness depends on their shape. Unchecked JSON is not cast to a trusted type. A
  transport DTO and a page model are different types if their meaning differs.

## Components

- **W13. Function components and composition.** Components are `PascalCase`, the rest `camelCase`; a file is named after
  its main export. Named exports; `default` only if a tool requires it.
- **W14. Pure render (mandatory).** Render writes nothing outside, starts no side effects and does not mutate props,
  state, hook inputs or shared objects; only a freshly created value may be mutated. Props and state are immutable
  snapshots; a next value that depends on the previous one goes through an updater function.
- **W15. One responsibility.** A component does one cohesive job; extract by complexity or reuse, not by line count.
  Complex transformations and domain decisions live outside JSX; a short expression or a simple handler may stay in
  place.
- **W16. Markup.** Semantic HTML and declarative JSX. List keys are stable domain identifiers, not indexes or random
  values. Components are defined at module level, not inside another's render. Controlled or uncontrolled is a
  deliberate choice with no switching between them. Only relevant DOM attributes are passed outward; `ref` follows the
  API of the installed React version.

## Hooks and effects

- **W17. Rules of hooks (mandatory).** Hooks are called unconditionally, at the top level of a component or custom hook;
  `use` follows its documented exceptions. A custom hook has the `use` prefix and holds React-dependent behaviour; a
  pure computation is a plain function.
- **W18. An effect only synchronizes with the outside world (mandatory).** A derived value is computed from props and
  state during render; a user action is handled in the event handler, not through an effect. Own state may be reset when
  a prop changes by updating state during render after comparing with the previous value (the React pattern "adjusting
  state when a prop changes"); this does not violate W14, because only the component's own state changes and the
  condition settles in one render. Effect dependencies are complete; `exhaustive-deps` is not disabled — the effect is
  restructured.
- **W19. Cleanup (mandatory).** Subscriptions, timers, listeners and polling are cleaned up; a stale request is
  cancelled and its result does not overwrite newer state. Code survives Strict Mode double invocation; Strict Mode is
  not turned off to hide a defect. `ref` is for values that do not affect render and for imperative handles.

## State

- **W20. One owner.** Each piece of state has one owner as close to its consumers as possible. Props, derived values,
  server cache and URL state are not duplicated into local state. Distinguish: local UI state, form draft, URL state
  (filters, sorting — so a link can be shared), shared client state, server state.
- **W21. Mechanism as needed.** Close coupling — props and composition; a shared topic — context; a store only when
  coordination is really broad. Complex transitions — `useReducer` or an explicit state model. Shared hook logic does
  not mean shared state.

## API and background operations

- **W22. One client (mandatory).** Base URL, serialization and common error handling are in one place in `api/`; no raw
  `fetch` in components. One request and cache mechanism per application — no competing ones.
- **W23. Four states.** Every asynchronous UI defines loading, data, empty and error; cancellation and a stale response
  are not shown as a failure.
- **W24. Mutations (mandatory).** Resubmission of a dangerous action is blocked; retry only for idempotent operations
  and with a limit. A failed mutation is never shown as success. A destructive action (data deletion) only with explicit
  confirmation that names the consequence.
- **W25. Long operations.** Import, export, recalculation: the start returns an operation identifier, the page shows
  progress, log and result. Polling has an interval and stops at a final state, no endless loops; returning to the page
  picks up the operation instead of starting a new one.
- **W26. Errors.** Expected errors are handled at the appropriate boundary, unexpected ones are not swallowed: no empty
  `catch` and no misleading fallback values. An error boundary isolates render failures; asynchronous errors are handled
  separately. The message to the user is clear and shows no server internals; the log has no secrets.

## Forms, accessibility, texts

- **W27. Accessibility.** The goal is WCAG 2.2 AA: keyboard control, visible focus, accessible names, logical order.
  Native elements instead of home-made ones, except the controls of W37. Labels and validation messages are bound to
  fields; do not rely only on placeholder, colour or mouse. A dialog manages focus, closing and focus return.
- **W28. Forms.** Client validation is for convenience, the server validates the same way. Double submission is blocked;
  input is kept after an error that can be fixed.
- **W29. Language.** The project supplement names the UI languages and the default; with no record, Ukrainian only.
  Texts in plain language, without decision numbers. Identifiers and comments are in English (as in C#). Old Ukrainian
  comments are translated only when the code next to them changes.
    - One language: no localization library, texts are constants next to the page.
    - Two or more: texts only through `react-i18next` (`useTranslation`), no text literals in JSX; resources in
      `src/i18n/`, one language is the reference, the others have the same key type, so a missing translation breaks
      `typecheck`. Dates and numbers are formatted by the current language.
- **W37. Shared form controls only (mandatory).** Elements the browser draws its own way do not get into pages: no
  native `select`, `option`, `datalist`, `type="date"` / `datetime-local` / `time` / `month` / `week` or `<details>`;
  the browser arrows in `type="number"` are removed by the theme. ESLint checks the ban (`no-restricted-syntax`).
  Instead:
    - selection — `components/base/SelectField`, including a long list with search (UX33); a text field suggesting
      already used values is a separate shared component in the same place;
    - date — `DateField`, date with time — `DateTimeField`, collapsible block — `Disclosure`, all in `components/base/`;
    - the library components they are made of (in MUI: `Select`, `Autocomplete`, `TextField select`, `Accordion`,
      pickers, `native: true`) are used directly only inside these shared ones. If the design system already has such a
      control, the page takes it straight from the package.

    Size: a form or card field is default, a filter bar field is compact. Tests pick an option and enter a date with
    shared helpers from `src/test/`, not `user.selectOptions`. Values going to the API stay strings (`yyyy-MM-dd`,
    `yyyy-MM-ddTHH:mm`).
- **W38. A free-text field has voice input (mandatory if the application has dictation).** 2026-12-29. All such fields
  are one shared component with a microphone button. Without a microphone: numbers, email, password, key, link. No
  dictation in the application — the rule does not apply.

## Styles and performance

- **W30. One styling strategy: tokens + CSS Modules.** Colours, typography, spacing, radii, shadows and frame sizes
  (menu width and the like) are only theme or design system tokens, in light and dark schemes.
    - No colour literals anywhere outside `styles/` (`#…`, `rgb()`, `hsl()`, colour names).
    - Sizes in `.module.css` go through token variables (`var(…)`, `calc(var(…) * N)`); literals only `0`, `1px` for
      thin borders, relative `%`, `vh`, `vw` and the width in an `@container` condition (it takes no variables). An API
      that accepts only pixel numbers (table column widths) takes them from named constants in `styles/`.
    - Own components and layouts use `<Component>.module.css` next to the component. `styled()` is not used; `sx` and
      `style` only for truly dynamic one-off values.
    - The look of a library component is changed in the theme or the design system itself, not at the place of use.
      First an existing component, then a new variant; states (disabled, hover, focus, selected, loading, error) are
      kept.
    - Material UI: a theme with `cssVariables`; an own token is a separate theme key with the `Theme` type extended, it
      also becomes a `--mui-*` variable; MUI styles are injected first (`StyledEngineProvider injectFirst`) so that
      module classes win at equal specificity.
- **W31. Correctness first.** Optimize by measurement. `memo`, `useMemo`, `useCallback` only for a concrete purpose (an
  expensive computation, identity stability); correctness does not depend on memoization. No extra requests, render
  loops or overly broad subscriptions; pagination, virtualization, code splitting when the volume requires it.

## Security and dependencies

- **W32. No secrets in the client (mandatory).** Client environment variables are public. A database connection string,
  file paths and any keys live only on the server.
- **W33. Untrusted data (mandatory).** No `dangerouslySetInnerHTML`, `eval` or unsafe URLs. Permission checks are on the
  server; in the UI only for convenience. CORS and server policies are not weakened to get around a development error.
- **W34. Dependencies (mandatory).** A new dependency only with the user's agreement: justification and the check of
  compatibility, support and licence are written in the report. One package manager and a committed lock file; no side
  updates.

## Formatting

- **W35. Names and flow.** A name matches the current meaning; no ambiguous abbreviations or one function's name for a
  shared concept. Early return, small cohesive functions, domain names. A comment explains the "why", an invariant or a
  non-obvious limitation (C10).
- **W36. Formatting is the tool's job.** The formatter and ESLint (with the React Hooks rules) come from the project
  configuration; checks are not disabled to hide a defect.

## Tests

- **WT1. Coverage by risk (mandatory).** New behaviour and fixes have automated tests unless there is a recorded
  exception.
- **WT2. Visible behaviour.** Test what the user sees and public contracts, not internals: component tests from the
  user's point of view, unit tests for pure logic, integration tests for the API boundary, end-to-end tests for key
  scenarios when they appear.
- **WT3. Scenarios.** Error, empty, loading, validation, boundaries and concurrency (stale response, double click). A
  defect gets a test that reproduces it.
- **WT4. Determinism.** Fixed data, a controlled clock and network (API stubs). Tests do not change the real database
  and do not call a live service.
- **WT5. Honest tests (mandatory).** Do not weaken assertions, delete failing tests, update snapshots blindly or replace
  the very behaviour under test with a stub. A refactoring keeps the existing tests.
- **WT6. Test structure** — arrange / act / assert as separate blocks; tests obey all `W*` rules.

## Quality gates (mandatory before "done")

All together, from the root: `sh tools/web-gates.sh --full` (another application also takes `--app <folder>`).
Individually, from the `web/` directory:

1. `npm run format:check` — the formatter, check without changes.
2. `npm run lint` — ESLint with `react-hooks`, no warnings. Selective gates use the ESLint cache; it does not see that a
   type change in one file changes a verdict in another, so full gates and CI run without the cache.
3. `npm run typecheck` — no errors.
4. `npm run check:structure` — `node ../tools/check-web-structure.mjs` (W30 and part of W4), no violations.
5. `npm run test` — Vitest, green. A `vmThreads` pool on half of the cores: jsdom is created once per worker, not per
   file. A test that changes process state (`TZ`) runs in a separate process: the first such
   test sets that up in `vite.config.ts`.
6. `npm run build` — successful.
7. `npm run api:check` — types from `openapi/*.json` regenerated, empty diff.
8. `npm run gates:extra` — additional project checks, if there is such a script.
9. Review — no violations of `C*` / `W*` / `WT*` in the changed code; diff without unrelated changes or dead code.

Between fixes, selective: `sh tools/web-gates.sh --changed <ref>` (ESLint with cache, Vitest only for what is affected).
Full gates run once before the report and after a merge; "gates are green" refers only to them (O10). Gates that were
not run or failed are not called passed: the report has the command, result, blockers and remaining risks. CI repeats
steps 1–8.

## Agent work

[orchestration.md](orchestration.md) and CLAUDE.md apply; the implementer is the `@@prefix@@-web-implementer` agent,
review is `@@prefix@@-reviewer` in React mode. The change plan says which `W*` are touched, where violations are
possible and what proves compliance; the review checks the diff against it. A conflict between the request and a
mandatory rule is named and decided by the user before that part is implemented. An existing violation is debt, not a
precedent.
