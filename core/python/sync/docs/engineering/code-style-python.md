# Python code style

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/code-style-python.md`,
> if present; it wins on conflict.

Stack: Python 3.14, uv (environment, dependencies, `pyproject.toml` + `uv.lock`), ruff (linter and formatter),
mypy `--strict`, pytest, pydantic at boundaries.

The rules implement the shared principles [code-principles.md](code-principles.md) (`C*`). Numbers `P*` and `PT*` are
stable: reviews refer to them. Some rules are checked by ruff, mypy and `tools/check_python_style.py`, the rest by
review.

Strength of a requirement: **mandatory** — breaking it needs an exception in the report (reason, boundary, removal
condition); the rest is **by default**: you may deviate with an explanation in the report.

---

## Simplicity

- **P1. Smallest complete solution (mandatory).** KISS, YAGNI, DRY — no abstractions "for later". Before a new module,
  class, function or dependency, find the existing one and its consumers; extend a compatible one instead of adding a
  parallel one.
- **P2. Nothing extra (mandatory).** No wrappers that only rename a call, no defensive branches for impossible
  failures, no dead code, commented-out pieces, `TODO` or separator lines (C11). Composition over inheritance; an
  abstract base class or `Protocol` only when there really is more than one implementation or it is a boundary (C15).
  Classes are for models (P9) and where there is state; a set of functions is not wrapped into a class.
- **P3. Change boundaries.** A change stays within the agreed scope; refactoring keeps visible behavior.

## Structure and placement

- **P4. Where Python lives.** Each component is a separate package in `py/<package>/` with its own `pyproject.toml` and
  `uv.lock`. Name it by subject (`py/price_import`), not by technology (`py/ml`). Another location is recorded in the
  project supplement. Folders are created only when needed:

    ```text
    py/<package>/
      pyproject.toml          # dependencies, ruff, mypy, pytest — all configuration is here
      uv.lock                 # committed
      src/<package>/
        __main__.py           # entry point: configuration, logging, wiring dependencies
        config.py             # settings from the environment (P17)
        domain/               # pure models and domain rules, no I/O
        features/<slice>/     # vertical slices: one folder — one action, named by subject
      tests/                  # mirrors src/<package>/
    ```

    No general modules `utils.py`, `helpers.py`, `common.py`, `types.py`, `constants.py`: a function, type or
    constant lives next to its owner or in a module named by subject (C16).
- **P5. Dependency direction (mandatory).** `domain/` does not import `features/`, HTTP, gRPC, DB, model SDKs or the
  file system (C13, C17). A slice does not import another slice; shared knowledge depends on none of them. No import
  cycles. Imports are absolute from the package root; `from ..`, `from .` and `import *` are forbidden. Only
  established aliases (`np`, `pd`, `plt`).
- **P6. Boundary with the rest of the system.** A package talks to other services only through a described contract
  (`.proto` or OpenAPI) — it does not reach into another service's DB schema or files. Generated code lives separately,
  in a `generated/` folder, and is not edited by hand; generated types do not get into `domain/` (C14).
- **P24. One module — one subject (mandatory).** Target is up to 300 lines, over 500 is forbidden. A module over
  250 lines that splits into computation and writing (P26) becomes a package right away: a module per part, shared code
  in a module named by subject.
- **P25. Script separate from logic (mandatory).** A module that is run contains only `main()` and the call under
  `if __name__ == "__main__":` — parsing arguments, reading, calling the logic, writing. Run it as a module:
  `uv run python -m reports.sales`; changing `sys.path` is forbidden. The first docstring line says what the script
  does, how to run it and what it writes. A check script exits with a non-zero code if something does not match.

## Types

- **P7. Annotations everywhere (mandatory).** All functions, methods and class attributes have type annotations, in
  tests too (`-> None`); mypy `--strict` has no errors. Modern syntax: `list[int]`, `X | None`, `type Alias = ...`,
  generics `def f[T]()`; `typing.Optional`, `List`, `Dict` are not used.
- **P8. No bypassing checks (mandatory).** `Any` is forbidden except at the boundary with an untyped library — narrow
  it right there and record the exception in the report. No `cast()` to hide an error, no `# type: ignore` or `# noqa`
  without the rule code and the reason in the same comment.
- **P9. Data model.** Internal models are `@dataclass(frozen=True, slots=True)`; data crossing a boundary (API input,
  model response, file, environment variables) — pydantic models with validation (C14). An unvalidated `dict` or JSON
  does not go past the boundary. A string-keyed dict or a tuple as a domain model is forbidden; a dict remains for real
  "key → value" mappings.
- **P10. No magic values.** Finite sets — `enum.StrEnum` / `enum.IntEnum` or `Literal`; numbers and strings that encode
  a domain rule (threshold, minimum group size) — named `UPPER_SNAKE_CASE` constants in the owner's module, with the
  source in a comment (C7). A string that occurs in one place stays a literal. Mutually exclusive states — separate
  types and an exhaustive `match` with `assert_never` in the default branch.

## Functions and classes

- **P11. Names.** `snake_case` — functions, variables, modules; `PascalCase` — classes; `UPPER_SNAKE_CASE` —
  constants; a leading `_` — private to a module or class; what neighbouring modules import has no `_`. A name is by
  subject and with the unit of measure (`lead_days`, `total_minutes`), a function name has a verb (C1):
  `compute_quantile`, not `q`. No ambiguous abbreviations or names of up to two letters: `order_rows`, not `a` or `tr`;
  `actual_minutes` and `predicted_minutes`, not `y` and `y_hat`. There is no `df` name: a table is named by what its
  rows hold; a function that does not care which table it gets takes `table`. Exceptions: the index `i` in a loop of up
  to three lines and a lambda variable.
- **P12. Small functions (mandatory).** One job at one level of abstraction (C2, C3): target 25–30 lines, over 40 is
  forbidden (the docstring does not count). Nesting no deeper than two levels, early return. No more than three
  positional parameters; more — keyword-only (`*`) or a parameter model (C4). No boolean flags that switch behavior —
  those are separate functions.
- **P13. Either changes or answers (C5).** A function returns a value or changes state. Default values only for
  keyword-only parameters and only immutable ones; `def f(x: list[int] = [])` is forbidden (ruff `B006`).
- **P14. No global state (mandatory).** No mutable module-level variables, singletons or module caches; dependencies
  (clients, storage, clock, random number generator) are passed explicitly — by parameter or constructor — and wired in
  the entry point (C15). Importing a module has no side effects (network, files, reading the environment, printing).
- **P15. Determinism (mandatory).** Time — through a passed clock (`Callable[[], datetime]`), not `datetime.now()`
  inside the logic; dates have a time zone (`UTC`), naive `datetime` is forbidden. Randomness — through a passed
  `random.Random(seed)` or `numpy.random.Generator`, not the module-level `random` or `np.random.seed` (C19); the seed
  is a named constant.
- **P16. Asynchrony.** I/O in a service is `async` by default, with timeouts on every external call. A blocking call in
  `async` code only through `asyncio.to_thread`. Tasks do not get lost: `asyncio.TaskGroup` instead of fire and forget.
- **P26. Computation separate from I/O (mandatory).** A computation function takes data and returns a result: it does
  not read files, print, draw or change its input. What it depends on (path, threshold) comes as a parameter, not from
  a global variable. Reading and writing happen in the entry point or in modules named for it.
- **P31. Logical blocks.** A few lines that together perform one action (setup, check, computation, `return`) stay
  together; one blank line between such sections. Both extremes are violations: a solid body with no breaks and a blank
  line after every line.
- **P32. No more than one action in an argument (mandatory).** A call argument is a simple value or **one** action on
  simple values. The goal is to remove nesting, not every expression: an extra variable is right where its name
  explains something.
  - A simple value is a name, constant, literal, lambda, attribute or column access (`order.id`, `rows[TOTAL]`),
    including arithmetic in an index (`rows[index + 1]`).
  - One action is an operation or comparison (`DATA_DIR / "orders.tsv"`, `count + 1`) or a call with simple arguments
    (`len(rows)`, `rows[column].mean()`).
  - Two actions or more — a call inside a call with an expression, an operation on a call result, a table filter with a
    condition, `and` / `or`, a conditional expression, a comprehension — go into a variable named by meaning first.
  - The same in f-strings: `{len(rows)}` and `{ratio:.3f}` are fine; `{len(rows) - skipped}` — first `checked_count`.

    ```python
    # no
    mae(rows[TOTAL][mask & (rows[STORE] == 9)], model.predict(rows[features][mask]))
    # yes
    mae(actual_total, predicted_total)
    ```

## Configuration, errors, logs

- **P17. Configuration (mandatory).** Settings come only from environment variables with the `@@PREFIX@@_` prefix
  (`pydantic-settings`, `env_prefix="@@PREFIX@@_"`), are read once in the entry point and passed on as an object.
  Secrets (model keys, connection strings) only from the environment, never in code, logs or test data.
- **P18. Errors.** An impossible state raises at once an exception of a specific type with a message in Ukrainian and
  the values that got in the way (C8). Custom domain exceptions derive from one base class of the package. No bare
  `except:` and `except Exception: pass`; catch only where there is something to do, with `raise ... from err`. An
  expected domain refusal is a result type or a custom exception, not `None`. `assert` only in tests.
- **P19. Logging (mandatory).** Structured logs (`structlog` or standard `logging` with a JSON formatter) with keyed
  fields, not f-strings in the message text. No `print` in service code; a command-line script prints only its result.
  Logs contain no secrets, personal data or full prompts. Level and format come from configuration.

## Layout

- **P20. Formatting is the tool's job (C12).** ruff format, line length 120. The ruff rule set is defined in
  `pyproject.toml` (at least `E`, `F`, `W`, `I`, `B`, `UP`, `N`, `SIM`, `RUF`, `PL`, `ANN`, `S`, `DTZ`, `T20`, `PTH`;
  for scripts without `T20`); rules are not switched off to hide a defect.
- **P21. Comments and documentation.** Code, identifiers, comments and docstrings are in English; comments say only
  "why", an invariant or a limit (C10). Old Ukrainian comments are translated only when the code next to them changes.
  A docstring is for public functions and classes of a module, one sentence, when the names are not enough: what it
  returns, units, what it does with missing values.
- **P22. Dependencies (mandatory).** A new dependency comes with a justification and a check of maintenance and
  license, recorded in the report. Only uv: `uv add` / `uv remove`, `uv.lock` is committed; `pip install` and
  `requirements.txt` are not used. Import only what is listed directly in `pyproject.toml`, not what arrived with
  another package. The Python version is pinned there too (`requires-python = ">=3.14,<3.15"`).
- **P23. Not used.** The rule about arguments is P32.
- **P30. Strings and files.** f-strings instead of `+` and `%`. Paths are `pathlib.Path`, not `os.path`, and not
  relative to the current directory. Files are opened with an explicit `encoding="utf-8"`.

## Tables and numbers

Apply where the code works with pandas or a similar library.

- **P27. Columns are not guessed.** The role of a column (feature, target, key) comes from one data description, not
  from a name pattern like `startswith("price_")`. A column name the code mentions explicitly is a named module
  constant.
- **P28. A transformation reads in steps.** A method chain is no longer than 4 links; beyond that, an intermediate
  variable named by what its rows hold (`paid_order_rows`, not `df2`). No `inplace=True` and no chained assignment:
  write through `.loc` or `assign`. A loop over rows (`iterrows`, `apply(axis=1)`) only with a comment explaining why
  it cannot be vectorized.
- **P29. Missing values and order are explicit.** A function says what it does with `NaN`: an error or an explicit
  drop with a count, never silently. `groupby` sets `dropna` and `sort` explicitly; before writing and before picking
  the "first" row, sort explicitly by key.

## Model training and evaluation

Apply where the project trains or compares models.

- **P33. Reproducible result (mandatory).** A rerun of a script produces the same `.md`, `.json`, `.tsv` files byte for
  byte: fixed number format, sorted keys, no run date in the text.
- **P34. Time and splits (mandatory).** Everything that is fitted (coefficient, group median, model) is fitted only on
  train; valid is for selection, test only for the final number. A function takes the sets as separate parameters
  rather than splitting the table itself. Statistics "from the past" are computed by the moment a value became known,
  not by the moment of the event.
- **P35. Ground truth apart (mandatory).** Correct answers the model never sees in real life live separately, and only
  the evaluation modules read them. Features, baseline models and training neither import nor read them.

## Tests

- **PT1. Coverage by risk (mandatory).** New behavior and fixes have pytest tests (C21); a defect gets a test that
  reproduces it. `domain/` is fully covered by unit tests.
- **PT2. Placement and names.** A package's `tests/` mirrors the code folders, the file is `test_<module>.py`.
  The name is `test_<action>_when_<condition>`; the full scenario is a docstring in English.
- **PT3. Arrange / act / assert** — separate blocks divided by a blank line, without label comments. An expected value
  that does not depend on the result goes in arrange; one computed from the result goes in its own paragraph before the
  assert. One test — one scenario; data variants — `pytest.mark.parametrize` with `ids`. In a module tests come first,
  then helpers.
- **PT4. Determinism (mandatory).** Fixed data, a controlled clock and a seeded generator. Network, AI models and
  third-party APIs are stubs only (fake implementations of dependencies, `respx` / `pytest-httpx` for HTTP); tests do
  not reach a live service or spend tokens.
- **PT5. Infrastructure in Docker.** A test that needs a DB or another service starts it in Docker (`testcontainers`)
  and is skipped with a reason that says what to do; `@@PREFIX@@_REQUIRE_SERVICE_TESTS=1` turns such a skip into an
  error.
- **PT6. Fixtures.** Shared fixtures go in the nearest folder's `conftest.py`; no `autouse` that silently changes the
  environment. `monkeypatch` only for boundaries (environment, clock), not to replace the very behavior under test.
- **PT7. Honest tests (mandatory).** Do not weaken assertions, delete red tests, or add `skip`/`xfail` without a
  reason and a removal condition. Tests obey all `P*` rules.
- **PT8. Small tables.** Logic is checked on small tables built in the test, with a result computed by hand. Tests that
  read real datasets are marked `@pytest.mark.dataset` and run separately.
- **PT9. Floating-point numbers** are compared with `pytest.approx` and an explicit tolerance.

## Quality gates (mandatory before "done")

All packages at once — `sh tools/python-gates.sh` from the root; one — `sh tools/python-gates.sh <package folder>`.
Steps in the package folder:

1. `uv sync --locked` — the environment matches `uv.lock`.
2. `uv run ruff format --check .` — formatter, check without changes.
3. `uv run ruff check .` — linter, no findings.
4. `python tools/check_python_style.py --summary` — what ruff does not know: P7, P11, P12, P24, P25, P32, C1, and of P5
   only `import *`. Dependency direction, cycles and `from .` (P5) are checked by review.
5. `uv run mypy` — `--strict` and `files` are set in `[tool.mypy]`; without that section the script says "SKIPPED".
6. `uv run pytest` — green, including the tests in Docker (`@@PREFIX@@_REQUIRE_SERVICE_TESTS=1`).
7. Review — no violations of `C*` / `P*` / `PT*` in the changed code; diff without unrelated changes or dead code.

Gates that did not run or failed are not called passed: the report holds the commands, the result, blockers and
remaining risks. CI repeats steps 1–6.

**Why mypy and not pyright.** mypy is a pure Python package, installs with the same `uv sync` and does not pull Node.js
into the environment; it has a pydantic plugin (`pydantic.mypy`) that checks model constructors at boundaries (P9).
pyright is faster and more precise at inference, but its PyPI wrapper downloads Node on first run.

## Agent work

The implementer is the agent `@@prefix@@-python-implementer`. If a request conflicts with a mandatory rule, name it and
get the user's decision before implementing that part. An existing violation is debt, not a precedent.

## How the principles map to Python

| Principle | Python |
| --- | --- |
| C1 names | P11 |
| C2, C3, C4 one responsibility, small units, parameters | P12, P24, P32 |
| C5 changes or answers | P13 |
| C6 explicit | P7, P8, P17, P29 |
| C7 no magic values | P10 |
| C8 errors | P18 |
| C9 single source of truth | P1, P17, P27 |
| C10 comments | P21 |
| C11 nothing extra | P2 |
| C12 formatting | P20 |
| C13, C17 dependencies inward, pure core | P4, P5, P26 |
| C14, C15 boundaries and abstractions | P6, P9, P14 |
| C16 structure by subject | P4 |
| C19 determinism | P15, P33, PT4 |
| C21 tests | PT1–PT9 |
| C22 gates | "Quality gates" |
