# Rules digest for refactoring

> Managed Harness file: do not edit in the project. Project supplement:
> `docs/engineering/local/refactoring-rules-digest.md`, if present; it wins on conflict.

A short list of the rules that C# refactoring brings code to on the steps "names", "expressions and sections", "size".
It is a **digest, not the source**: full texts are in [code-principles.md](code-principles.md) and
[code-style-csharp.md](code-style-csharp.md). Whatever is not here (access, EF, tests) is not touched on these steps.

## Names (C1)

- A name in the language of the domain, without abbreviations and placeholders (`data`, `tmp`, `raw`, `buf`). A quantity
  carries its unit or kind: `periodDays`, `weightKg`, `orderCount` (a count is `...Count`, not `orders`).
- A method is a verb, a precise one: `Compute` / `Build` / `Load` / `Write` / `Find`, not `Process`, `Handle`, `Do`.
  `Compute` — calculating a new value by a formula (`ComputeOrderTotal`), not `Calculate`; `Find` — searching or
  selecting from an existing collection (`FindOpenOrders`); `List*` — a listing from storage, `Get*` — one thing that
  must exist. Do not extend the check's vocabulary (`tools/style-verbs.local.txt`) with words that do not name an action
  of the domain.
- A boolean is a question: `Is` / `Has` / `Can` / `Should`.
- A method that itself consumes random numbers is `Draw*`, not `Compute*` / `Build*`; an orchestrator that calls
  `Draw*` of other services is named after its own action. A group of raw numbers is a `*Draws` / `*Rolls` model.
- Names set by a contract are not renamed: `Handle` / `HandleAsync` of a handler, an `On*` callback in an `*Observer` /
  `*Listener` type, `InitializeAsync` / `DisposeAsync` of the `IAsyncLifetime` contract, generator primitives `Next*`,
  implementations of framework interfaces, overrides of methods of a base or generated class.
- `Next*` is only a method that advances the generator state and returns the next value; a pure search for the next one
  in time is `FindNext*` (`FindNextDeliveryDate`). The tool does not distinguish this.
- There are no single-letter names. Exceptions: a `for` loop variable; `x` / `y` in `IComparer.Compare`; the parameter
  of a lambda of one simple expression on one line (`Where(x => x.IsActive)`). In a lambda with a body or over several
  lines the parameter is named by meaning (`order`, `row`).
- A new name must reveal intent, not just be longer: `lastDayStart`, not `lastMoment`.

## Expressions (S21, S22, S23, S24)

- **No more than one action per argument.** A simple value: a name, constant, literal, member or index access
  (`order.Id`, `rows[index + 1]`). One action on simple ones is allowed: one operation or comparison (`count + 1`) or
  one call with simple arguments (`start.AddDays(shift)`).
- Goes into a named variable: a call within a call with an expression; a call with a lambda or tuple in an argument of
  another call (`names.AddRange(goods.Select(...))`, `Assert.True(map.TryGet((a, b), out _))`); a method chain of two
  or more calls; an operation on a call result; `&&` / `||`; a conditional expression.
  `new ...{ }` with an initializer is never passed as an argument.
- The same for `$"..."` holes: a simple value or one action with a format.
- Nesting stays only as a technical limitation: inside an EF query lambda (repositories), in library builder lambdas in
  `Registrations.cs`, `Program.cs`, `*Extensions.cs`, EF configurations, in composite EF keys.
- The result of `await` goes into a variable before accessing a member (S23).
- A variable that is only returned on the next line is not needed (S24); this does not concern variables for arguments.
- A literal with a meaning is a named constant, in tests too (S21). The name is by meaning (`NextDay`), not by value
  (`OneDay`).
- The goal is to remove nesting, not every expression.

## Sections (S26)

- Lines that together do one action (preparation, guard, operation, `return`) stand together; between sections — one
  empty line. A solid body and an empty line after every line are both violations.
- Homogeneous lines (registrations, assignments) are one block. In a test, Arrange / Act / Assert are three sections
  (T4): the expected is in Arrange, what is computed from the Act result is a separate paragraph between Act and
  Assert. A variable extracted from one Act line stays in Act; an action on a just created Arrange variable (`Shuffle`)
  is in Arrange. In a test class the tests come first, then the private helpers.

## Size (S11–S13, S32, S1, A2)

- A method up to 30 lines, a class up to 200, nesting up to 2, up to 3 parameters.
- No methods inside methods and no lambdas with a body instead of them (S32); no nested types (S1): a private method,
  its own file.
- A folder is by subject or action, up to 10 files; no `Services`, `Repositories`, `Models`, `Validators` and the like
  (A2). Files are moved by `sh tools/move-to-subcase.sh`, not by an agent.
- A long body is split into named private steps **without changing the order of computations**.

## Cleanup (S31)

- Unused `using`, dead and commented-out code — delete.

## What refactoring does not touch

- The order of floating-point computations, iterations, random generator calls, sorting; LINQ laziness and
  short-circuit of conditions. When extracting an expression into a variable, keep the evaluation order of arguments.
- Everything visible from outside: texts that go into files, the database, messages or stdout; exit codes; `.proto`
  and REST contracts; keys and format of stored data; public contracts between projects; EF entities, migrations.
- Bugs in the code go into "Found bugs" of the report, do not fix them.

## Behavior lock and self-check

- The behavior lock is taken by the coordinator before the first wave: `sh tools/behavior-lock.sh snapshot`, after each
  wave — `verify`. Without a lock `verify` fails: there is nothing to compare with.
- Before the report: `dotnet run --project tools/CSharpStyleCheck -- <your folders or files>`. Findings in your files —
  fix them or explain in "Rule exceptions" (public contract, technical limitation).
