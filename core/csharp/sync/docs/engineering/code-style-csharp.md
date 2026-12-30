# C# code style

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/code-style-csharp.md`,
> if present; it wins on conflict.

C# rules that implement the shared principles [code-principles.md](code-principles.md) (`C*`; the "principle → rules"
mapping is in the table at the end of that file). Architecture is in [architecture.md](architecture.md) (`A*`). The `S*`
and `T*` numbers are stable, reviews refer to them. Part of the rules is checked by the compiler through `.editorconfig`
(`EnforceCodeStyleInBuild`, a violation is a build error), part by the `tools/` utilities, the rest by review: the "Who
checks" table in the gates below.
Rules about EF Core, SQL, gRPC and web applications apply where the project has them.

---

## File structure

- **S1. One type — one file**, named after the type. Nested types and several types in a file are forbidden: a class,
  record, struct, interface, enum or delegate inside another type is a violation, even a private one and even in tests.
  Checked by `CSharpStyleCheck` (2026-12-27).
  `partial` — only when a generator requires it (`[GeneratedRegex]`, `[LoggerMessage]`, `JsonSerializerContext`).
- **S2. Explicit `using`** for types of the solution and third-party libraries. `ImplicitUsings` — system ones only.
  Aliases (`using X = ...;`), own `global using`, `global::` and full names in code are forbidden — collisions are
  resolved by different type names (`OrderEntity` / `Order` / `OrderResponse`).
- **S3. File-scoped namespace** matching the folder path: the project root (`RootNamespace`, otherwise the `.csproj`
  name) and the folders in it. Folders above the project (`src/Services/`) are not part of the namespace.
- **S4. An empty line at the end** of every `.cs`, `.csproj`, `.json`, `.md`, `.yml` file.

## Types and access

- **S5. Minimal access**: types are `internal` by default. `public` — only what other projects of the solution use
  (domain models, boundary interfaces, `Add*()` extensions) and what the framework requires (controllers).
  Methods are `private` unless an interface or another class requires more. For tests — `InternalsVisibleTo` in
  `.csproj`.
- **S6. Models** are `record class` with a property block `{ get; init; }`, not positional records.
  Mandatory non-empty ones are `required`. EF entities (`*Entity`) are `sealed class` with `{ get; set; }` on all fields
  (EF materializes and updates them); immutability is guaranteed by the domain `record`, not by the entity.
- **S7. No `null!`**: `required`, an explicit `?` or a real default value (`[]`).
  EF navigations: not `public OrderEntity Order { get; set; } = null!;` but `public OrderEntity? Order { get; set; }` —
  the relationship being mandatory is set by a non-nullable FK (`int OrderId`) and configuration.
- **S8. Enums** instead of magic numbers and strings (units, statuses, types). Every enum has `None = 0`
  (or `Unknown = 0`), the other values have explicit numbers. In the database, file and message an enum goes as a
  string; `None` is never written — validators and the boundary guarantee this, no check constraint in the database is
  needed.
- **S9. Constructors**: every class except exception classes has an ordinary constructor (including `DbContext`,
  factories, client wrappers, configurations with dependencies). Dependencies are assigned to `private readonly` fields.
  Primary constructors — only in exception classes. The compiler does not catch this — review checks it.
- **S10. DI through an interface**: every service, repository, adapter, builder has its own interface and is registered
  through it. Exceptions (2026-12-27) — where there is nothing to substitute and tests run against a real database:
  `DbContext`; a class that only holds the tables or collections of a database or only opens a connection for Dapper; a
  class of one operation that the repository itself creates via `new` with the data of that operation.

## Methods

- **S11. Size**: a method — target 20–25 lines, more than 30 is forbidden. A class — target up to 150, more than 200 is
  forbidden.
- **S12. Nesting** — no more than 2 levels; guard conditions and extraction into private methods.
- **S13. Parameters** — no more than 3, `CancellationToken` counts. More — a parameter model in its own file.
  Default parameter values are forbidden.
  The limit of 3 parameters **does not apply** to constructors with dependencies. But the number of dependencies must be
  reasonable: the guideline is up to 5; a class with 8 or more dependencies has too many responsibilities and must be
  split (separate services by responsibility, strategy, factory), not have its dependencies "packed" into one object.
  Exceptions — the signature is not set by the author: `override` of a method of a framework or generated base class,
  implementation of a framework interface, a lambda whose shape is dictated by a library (Dapper multi-mapping).
- **S14. Asynchrony**: the `Async` suffix; every async method takes `CancellationToken cancellationToken`
  and passes it on (in a gRPC service method the token is `context.CancellationToken`); returns
  `ValueTask`/`ValueTask<T>` (`Task` — only where the framework requires it: `Main`, controller actions, gRPC service
  methods, `BackgroundService`, interceptors).
- **S15. CQS**: `Set...`/`Add...`/`Update...` methods return nothing but `ValueTask`
  (exceptions — `Add...` returning a generated identifier, and `Add*()` DI extensions returning `IServiceCollection`
  for chaining).
- **S32. No methods inside methods** (2026-12-27). We write no local functions anywhere, tests included: work passed to
  a transaction or a wait is a separate `private` method of the class, and the argument holds only a short call:
  `_transaction.RunAsync((session, token) => RemoveWithFilesAsync(session, filter, token), cancellationToken)`.
  Name the method after what it does, not `…CoreAsync` (exception — the body under a boundary `try-catch`, A8); it gets
  everything it needs through parameters. Does not fit into three (S13) — a model in its own file. Replacing a nested
  method with a lambda with a body is the same violation. Checked by `CSharpStyleCheck`.
- **S33. Single-letter names** (C1) are allowed, besides a lambda, for two more: a `for` loop variable and the `x` / `y`
  parameters of the `Compare` method in a type that implements `IComparer<T>`.
- **S34. Shape of names** (2026-12-30) is checked by the build, `IDE1006`:
  - `PascalCase` — types, methods, properties, events, `const` and `static readonly` fields: `DefaultTimeout`;
  - `_camelCase` — other private fields: `_orders`; `camelCase` — parameters, local variables and local
    constants;
  - `I…` — interfaces, `T…` — type parameters, `…Async` — async methods (S14). In `*.Tests` projects the suffix is not
    required: the test name is set by T3.

## Expressions

- **S16. No `var`** — always an explicit type, in tests too. For `new` — target-typed `new()`.
- **S17. `is false` / `is true` / `is null` / `is not null`** instead of `!`, `== null`, `!= null`, `as`, casts.
  Exception — tests: an `internal` enum cannot be passed as a parameter of a `public` test method (CS0051), so in
  `[InlineData]` it goes as a number (`(int)SortKind.Descending`) and is cast back in the test body (`(SortKind)kind`).
- **S18. Switch expressions only**; `switch-case` is forbidden.
- **S19. Collections** — `[]` and `..` instead of `new List<T>()`, `new T[] { }`, `Array.Empty<T>()`.
- **S20. Strings** — interpolation or raw strings `"""..."""`; no `+`, `+=`, `string.Concat`. SQL — raw strings.
  A collection is joined by `string.Join`, long text in a loop — `StringBuilder`.
- **S21. No magic literals**: named constants or explicitly typed local variables before use (in tests too). A constant
  is named by meaning, not by value: `NextDay = 1`, `MinimumBatchSize = 5`, not `OneDay`, `Five`. `nameof` — when the
  key is a member name (option sections, argument names).
  In EF configurations: string lengths are shared named constants (class `FieldLength`), check constraint names and
  precision are `private const` of the configuration class. SQL check is a raw string (S20).
  Exception — the fixture of an end-to-end example from `docs/` (`tests/**/Mocks/**/*Example.cs`): the numbers of the
  document's table may be written as literals in initializers and fixture factory arguments, if the XML comment of the
  class names the document and section. The exception does not cover ordinal numbers, identifiers and expected values in
  the tests themselves.
- **S22. No more than one action per argument.** A call argument is a simple value (variable, field, constant, literal
  per S21, member or index access: `order.Id`, `rows[index + 1]`) or **one** action on simple values: one operation or
  comparison (`count + 1`, `index == last`) or one call with simple arguments (`start.AddDays(shift)`,
  `PeriodEnd(options)`). Two actions or more — a call within a call with an expression, an operation on a call result, a
  conditional expression, a LINQ method chain — first go into an explicitly typed local variable named by meaning.
  `new ...{ }` with an initializer is never passed as an argument.
  The goal is to remove nesting, not every expression: an extra variable fits where its name explains something.
  Not `Reserve(FindSlot(store, start.AddDays(shift)), order)`, but
  `DateTime ready = start.AddDays(shift); Slot slot = FindSlot(store, ready); Reserve(slot, order);`.
  - The same for string interpolation: a hole holds a simple value or one action with a format (`{periodEnd:O}`,
    `{order.Number}`, `{PeriodEnd(options):O}`, `{rows.Count - 1}`), without nested calls and conditions.
  - A lambda as a direct LINQ argument (`Where(x => x.IsActive)`) is allowed. But a call with a lambda or tuple that
    itself sits in an argument of another call is already two actions: not `names.AddRange(goods.Select(item =>
    item.Name))` and not `Assert.True(map.TryGet((a, b), out _))`, but named `goodsNames` and `isKnown`.
  - Nesting stays only where it is a technical limitation: (1) an EF query — a nested chain inside the query lambda
    (`orders.Where(order => order.Lines.Any(line => line.IsActive))`), because the expression tree cannot be broken;
    (2) library builder lambdas in setup files (`Registrations.cs`, `Program.cs`, `*Extensions.cs`, EF configurations) —
    there a block lambda with a body is the norm; (3) lambdas of composite EF keys and indexes
    (`HasKey(x => new { x.OrderId, x.GoodsId })`).
  - There are no anonymous types for data.
- **S23. The result of `await` goes into a local variable** before accessing a member:
  not `(await GetAsync(...)).Name`. `return await ...` is allowed.
- **S24. No intermediate variables** that are only returned on the next line. This does not concern variables for
  arguments (S22).
- **S25. Regular expressions** — only `[GeneratedRegex]`.
- **S35. LINQ — method chains only** (2026-12-30): `Where`, `Select`, `Join`, `GroupBy`. There is no query syntax
  (`from … in … select`) either in code or in tests, and for EF too. A method chain longer than a line is wrapped before
  every dot. Checked by `CSharpStyleCheck`.

## Layout

- **S26. Logical blocks**: a method body is divided into sections by meaning. Several lines that together do one action
  (preparation, guard, operation, `return`) stand together without breaks; between sections — one empty line.
  Both extremes are violations: a solid body without a single break, and an empty line after every line.
  Homogeneous lines (registrations, mapper assignments) are one block without breaks.
- **S27. Fields and constructor**: the `const` block, then the `readonly` block, one empty line between them;
  in a constructor that assigns dependencies there are no empty lines.
- **S28. No empty lines** between one-line properties of models/entities, between `DbSet`, between interface
  members, between adjacent one-line methods. Grouping (FK next to its navigation) is only by proximity, without empty
  lines and without heading comments. This item takes priority over S26 for property lists.

## Comments

- **S29. Comments are in English and only say "why"**: business reason, a peculiarity of the domain, a non-obvious
  algorithm, a deliberate deviation. No "what it does", no separators (`// --- Helpers ---`), `#region`, `TODO`.
  Old Ukrainian comments are translated only when the code next to them changes.
- **S30. XML documentation** (`/// <summary>`, in English) — on interfaces, domain models, entities and
  `*Request`/`*Response`. Not on service implementations.
- **S31. Dead code** is deleted: unused classes, methods, `using`. Exception — entity ↔ record mappers (A3).
  Own reflection in application code is forbidden. Allowed: assembly scanning by a framework API
  (`ApplyConfigurationsFromAssembly`); the entry assembly name (`Assembly.GetEntryAssembly()`) to recognize generation
  of the OpenAPI document during the build (`GetDocument.Insider`, the established ASP.NET Core way); reading an
  embedded resource of its own assembly (`GetManifestResourceStream`).

## Tests

- **T0.** Tests are mandatory for behaviour: domain rules, services, repositories and adapters, validators, builders.
  Models, entities, EF configurations and mappers are not tested separately — the tests of their users cover them.
- **T1.** xUnit, project `tests/{Project}.Tests/`, the folder structure mirrors `src/`.
- **T2.** Test doubles — NSubstitute (`Substitute.For<T>()`), data — AutoFixture (`[AutoData]`, `[InlineAutoData]`).
  Moq is forbidden. Mocks and fixtures are in `tests/{Project}.Tests/Mocks/`, never in `src/`.
  - Infrastructure needed by several test projects (temporary database, repository root) is in the library
    `tests/@@Project@@.Testing` (not a test project, types are `public`, it does not reference `src/`), not in copies.
  - A test that needs something external (database, queue, Docker, model) is skipped without it, with a reason that says
    what to do; the variable `@@PREFIX@@_REQUIRE_SERVICE_TESTS=1` turns such a skip into an error (it is set in CI).
  - Exception — reconciliation with local data outside git: a test that reads such a file is always skipped without the
    file, with a reason that names the file; `@@PREFIX@@_REQUIRE_SERVICE_TESTS` does not affect it, because CI never has
    that data.
- **T3.** The method name is short (`ComputeTotal_WhenOrderIsEmpty`), the full scenario is in
  `[Fact(DisplayName = "...")]` in English.
- **T4.** Arrange / Act / Assert are separate blocks, without label comments. The expected part that does not depend on
  the result (values, `Arg.Is` predicates) is in Arrange. Variables computed from the Act result (extracted from
  `Assert` per S22) are a separate paragraph between Act and Assert. A variable extracted from one Act line
  (`string text = FindDocument(...).Text`) stays in the Act block; an action on a just created Arrange variable
  (`Shuffle`) is part of Arrange. In a test class the tests come first, then the private helpers.
- **T5.** Repositories, queue and adapters are tested against the real thing: PostgreSQL, MongoDB, RabbitMQ, an
  S3-compatible store, files in a unique temporary folder — not EF InMemory, not an SDK mock and not imitations.
  - The test takes the address from the environment (`@@PREFIX@@_TEST_POSTGRES`, `@@PREFIX@@_TEST_RABBITMQ`,
    `@@PREFIX@@_TEST_MONGODB`). Who brings the services up — a local cluster, Testcontainers or CI — is stated by the
    project supplement. No address — the test is skipped with a reason, not green (T2).
  - Every run creates its own databases, queues and containers with unique names and cleans them up; it does not touch
    others.
  - A foreign service that cannot be run locally (messenger, cloud API, model) is replaced by a double at the boundary;
    tests never touch real accounts, sessions and production stores.
  - Tests of several services run simultaneously, so it is worth giving the local PostgreSQL `max_connections=300`: on
    the default
    100 they failed with "too many clients" (2026-12-26).
- **T6.** Code whose result depends on time or order has determinism tests (same inputs → same result; time is a
  controlled `TimeProvider`). Where A7 applies, also a test that the computation does not see a record made later than
  its
  moment.
- **T7.** Tests obey all `S*` rules.
- **T8. Entry point error** (2026-12-30). A test of a controller or gRPC method checks that the exception passed through
  (`Assert.ThrowsAsync<DomainException>`); how it becomes a response is checked by the tests of the shared middleware or
  interceptor (A8).

## Quality gates (mandatory before "done")

1. `dotnet build @@solution@@ --no-incremental` — 0 errors and **not a single new warning** (NuGet audit warnings
   `NU19xx` do not count). Without `--no-incremental` the `IDE*` style warnings are not shown for unchanged projects.
   The `.editorconfig` rules have `error` level: an `IDE*` style violation breaks the build. In Debug warnings are
   errors (`TreatWarningsAsErrors` in `Directory.Build.props`), so a project with a warning leaves no "up-to-date"
   output and selective gates may build incrementally. Full gates and CI use `--no-incremental`.
2. `dotnet test` for the affected test projects — green, together with the tests on real services
   (`@@PREFIX@@_REQUIRE_SERVICE_TESTS=1`, so that a skip due to an unset address does not hide a failure).
3. `sh tools/check-structure.sh --summary` — A2 and S3 at 0.
4. `dotnet run --project tools/CSharpStyleCheck -- src tests --summary` — zero findings, except deliberate exceptions
   named in the report.
5. Review by the reviewer agent — no `A*`/`S*`/`T*` violations in the changed code.
6. Documentation is updated per A12; changed `.md` files pass `tools/check_markdown.py`.

Steps 1–4 in one call — `sh tools/gates.sh --full`; when full and when selective — O10. What the repository does not yet
have, the script skips with an explicit line — that is not "passed". The style tool itself changed — also
`dotnet test tools/CSharpStyleCheck.Tests`. A part of the repository with its own solution (`services/<service>/`) goes
through the same steps separately: its own solution, `sh tools/check-structure.sh <folder>` and that folder's `src`,
`tests` for `CSharpStyleCheck`.

### Who checks

| Rule | Caught by machine | Left to review |
| --- | --- | --- |
| A2 | `check-structure.sh`: generic folder names, over 10 files | whether the name is by subject |
| C1, S33 | `CSharpStyleCheck`: verb at the start of a method, single-letter names | whether the name is precise |
| S1 | `CSharpStyleCheck`: a nested or second type in a file | file name, unneeded `partial` |
| S3 | `IDE0161`, `check-structure.sh` | — |
| S5 | `IDE0040`: the modifier is written | whether the access is the smallest |
| S11 | `CSharpStyleCheck`: method over 30 lines | class over 200 |
| S12 | `CSharpStyleCheck` | — |
| S13 | `CSharpStyleCheck`: more than 3 method parameters | default values, number of dependencies |
| S14, S34 | `IDE1006`: shape of names, `Async` suffix outside tests | token passed on, `ValueTask` |
| S16 | `IDE0008`, `IDE0090`, `CSharpStyleCheck` | — |
| S17 | `IDE0041`, `IDE0078`, `IDE0083`: `ReferenceEquals(x, null)`, `x == 1 \|\| x == 2`, `!(x is T)` | `!x`, `== null`, `!= null`, `as`, casts |
| S18 | `IDE0066`: a `switch` that can be an expression | other `switch-case` |
| S19 | `IDE0028`, `IDE0300`, `IDE0301`, `IDE0303`, `IDE0305` | — |
| S22 | `CSharpStyleCheck`, except lambda bodies in setup files | anonymous types; whether the exception is really technical |
| S26 | `CSharpStyleCheck`, heuristic: 8+ statements without a break; 6+ with a break after each | whether sections follow meaning |
| S35 | `CSharpStyleCheck`: LINQ query syntax | method chain wrapping |
| S32 | `CSharpStyleCheck`: local function | a lambda with a body instead of it |
| braces | `IDE0011` | — |

**Review only:** S2, S4, S6–S10, S15, S20, S21, S23–S25, S27–S31, `T*`, the other `A*`.

**A verb the name check (C1) does not know.** First look for a more precise one among the known. A real domain verb of
this project goes into `tools/style-verbs.local.txt`: words separated by spaces or new lines, `#` is a comment. There
too — the contract of a handler whose method name is set by a project interface: `IToolHandler.HandleAsync`. A verb
common to all projects is added to the Harness core.
