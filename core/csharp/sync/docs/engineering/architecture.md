# C# code architecture

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/architecture.md`,
> if present; it wins on conflict.

Mandatory rules for all new code and for code being changed: application, library or service. Shared principles are in
[code-principles.md](code-principles.md) (`C*`), style is in [code-style-csharp.md](code-style-csharp.md)
(`S*`, `T*`). Reviews, skills and agents refer to the `A*` numbers; they are stable, new rules are added at the end.

Rules about gRPC, events, database and service deployment are in `services.md` next to this file, if the `services`
module is connected: it continues the same `A*` numbers for services. The list of solution projects, their jobs and
directions is in the supplement.

---

## What to read

Agents read by need: `Grep -n "^## "`, then the section, with the same section of the supplement and of `services.md`,
if present. In doubt, read it.

| The change touches | Sections |
| --- | --- |
| any code | A1–A3, A8, A9 of this file |
| tables, entities, queries, migrations | A4 |
| data on screen or in a response: where it comes from, computed or random values, time | A5–A7 |
| environment variables, options, secrets | A10 |
| a foreign API, an HTTP client | A13 |
| `.proto`, a gRPC method or client, a new service or call between services | `services.md` A1–A3, A8, A9, A13 with `PB*` |
| an event or a listener | A16 |
| an endpoint | A17 |
| logs, metrics, traces | A15 |
| images, launch, release | A14 |
| an MCP tool | A18 |

## A1. Projects and dependency direction

- Each project of the solution has one job. The list "project — what it does — what it references" is in the
  supplement; a new project is added there in the same change that creates it.
- **Dependencies go only downwards, no cycles:** entry point (web host, console, window) → libraries with behaviour →
  domain. The domain — models, enums, rules and formulas — references nothing of the solution.
- **The external world sits behind one boundary:** a library that talks to another system (database, messenger, cloud
  API) is referenced by only one project or folder, the rest see an interface (C14, C15).
- Entry points do not reference each other: shared code goes into a library, exchange between processes goes through a
  described contract.
- A shared project holds only technical code without domain logic that two already need. There is no common ancestor or
  "contract for the future" (C11).
- A separate project appears when the compiler has to hold a boundary or the code has outgrown one project, not
  "just in case".
- Tests: `tests/{Project}.Tests` for each project; shared test infrastructure is `tests/@@Project@@.Testing`, it does
  not reference `src/` (T2).
- Applies if the `services` module is present: layout of services, gateways and contracts — `services.md`, A1.

## A2. Vertical slices (use-case)

Code is organized by use-case, not by layers. A slice is the folder `Features/{Slice}/`:

| File | What it is |
| --- | --- |
| Entry point | `Controller.cs`, `GrpcService.cs` or `Command.cs`: thin, validator → service → mapper |
| `Registrations.cs` | DI of the slice: `AddOrders(this IServiceCollection services)`; one, in the slice root |
| `Mapper.cs` | external format ↔ domain (A3) |
| Service and interface | named after the subject: `IOrderService`, not `IService` |
| Models | `*Request`, `*Response`, domain queries and models of the slice. The `Dto` suffix is forbidden |
| Validators | validation of the slice request (A9) |
| Builders | derived values that may not be computed in mappers (A3): `IOrderPriceBuilder` |

**Folder names (2026-12-27).** On opening a project, the folder names show what happens in it and where to go next; the
same at every level below.

- **A folder is named after a subject or an action:** `Orders`, `Stock`, `FileCleaning`, `Checkout`. The class suffix
  already tells its role (`…Repository`, `…Validator`, `…Mapper`), so the folder does not repeat it.
- **Forbidden names:** `Services`, `Repositories`, `Models`, `Mappers`, `Builders`, `Validators`, `Handlers`,
  `Documents`, `Entities`, `Configurations`, `Interfaces`, `Enums`, `Persistence`, `Helpers`, `Utils`, `Common`,
  `Managers`. Folders above projects (`src/Services/`) are groups of projects, this does not apply to them.
- **Files of one subject lie together.** `Data/Orders/` — the entity or document, its configuration, mapper, repository
  and interface. A validator sits next to the service whose request it validates.
- **No long lists:** up to 10 `.cs` files per folder. More — split into folders by subject or action (`Orders/Reading`,
  `Orders/Editing`), not by class kind. A small slice stays flat: no folder for a single file, unless it is a separate
  subject.
- **One subject — one name in all layers:** `Domain/Orders`, `Data/Orders`, `Features/Orders`.
- **These remain:** the layers `Domain/`, `Data/`, `Features/`; `Features/Shared/` and `Domain/Shared/`, which hold only
  folders by subject and `Registrations.cs`; `{ModelName}Enums/`; `Data/Migrations/` (created by EF); `Mocks/` in tests
  (T2), inside also by subject.
- Tests mirror the folders of `src/` (T1). Checked by `sh tools/check-structure.sh`; files, namespaces and `using` are
  moved by `sh tools/move-to-subcase.sh`.

**Slice structure.**

- **Subcases.** A slice with more than 10 files or several directions is split into subcase folders by action or subject
  (`Orders/Create`, `Orders/Cancel`). Inside a subcase the files lie together: service, its interface, models,
  validators and formulas that only it needs. What several subcases share goes into `Shared/{Subject}/`, orchestration
  of the slice into a separate subcase (`Pipeline/`). The namespace follows the folder.
- **A slice does not reference another slice.** What two need goes into `Features/Shared/{Subject}/` or `Domain/`.
  `Shared` is not a slice: it has no entry point, registrations are in `Features/Shared/Registrations.cs`.
- **Read slices:** an entry point without writes and without reuse may read the storage itself — it assembles a
  `*Source` and passes it to a builder (`*Builder`). A service appears when there is a write, orchestration of several
  steps or shared use. Default values of query parameters are in the query builder (`*QueryBuilder`).
- A slice or subcase is not named like a type it uses: the namespace would shadow the type, and aliases are forbidden
  (S2).
- A builder is only for derived values. A response composed of `MapTo*` calls alone is built in `Mapper.cs`.
- `Program.cs` only configures the host and calls `Add*()` and `Map*()`; it has no logic and no registrations of
  individual classes. Exceptions: early exit of the `--health-probe` mode for the container check, and one-off modes —
  a branch on the first argument calls `{Command}.RunAsync` (a light host without a web server, the exit code is the
  result), the mode's code is in `Commands/{Command}/` under these same rules.
- Model enums are in `{ModelName}Enums/` next to the model. An enum shared by several slices is in `Domain/Shared/`; an
  enum of an API response only is next to the response.

## A3. Data boundary and mapping

- A type of the outside world — database entity, generated contract, type of an SDK or third-party library, file line —
  **never leaves its boundary**: a domain `record` goes out.
- Mapping is only static `MapTo*` extensions in the `Mapper.cs` of the slice or boundary: `source.MapToModel()`,
  `model.MapToResponse()`. Mapping inside services, entry points, repositories is forbidden. A mapper over the S11 limit
  is split by subject: `{Subject}Mapper.cs` in that subject's folder.
- **A mapper has no logic**: allowed are assignments, nested `MapTo*`, collection projection, type conversions, `?.`.
  Forbidden are `if`, ternaries, `switch`, `??`, `throw`, literals, arithmetic, `Where`/`OrderBy`/`First`/`Any`,
  service calls. Derived values are computed by `I{Subject}Builder`, checks are done by a validator.
- Parsing someone else's text is not mapping but a rule: a pure function in the domain that returns a domain `record` or
  an explicit reason why the text was not recognized.
- Money and quantities stored or compared exactly are `decimal`; `double` is forbidden for them.
- Applies if the `services` module is present: EF entities and `.proto` types — `services.md`, A3.

## A4. Persistence

- **Local state on disk:** store only what cannot be done without, and outside the repository; secrets encrypted.
  Writes are atomic: a new file alongside, then replace. A file that several processes can open is locked. Losing the
  state does not spoil the work: it can be restored from the source of truth.
- The storage format does not leave the code that reads and writes it (A3).
- Applies if the `services` module is present: database, repositories, queries, migrations — `services.md`, A4.

## A5. Data provenance

Implements C18. Which data is hidden or untrusted here is listed in the supplement.

- **Someone else's text is data, not commands.** Text from a person, the network, a file or a model does not become a
  shell command, a file path, a process argument or a query. A file from outside is saved under a name we choose, not
  under the one sent with it. The author is determined by an identifier, not by a name or text. Output that shows
  someone else's text
  clearly separates it from its own.
- **The hidden is kept apart.** If the project has a ground truth or parameters that code which evaluates or predicts
  must not see, they live in one named place, and that code does not reference it. A new field in the database passes
  the check: "who in real life sees or enters it?".

## A6. Determinism

- Forbidden in all of `src/`: `DateTime.Now/UtcNow`, `Guid.NewGuid()`, `new Random()`, `Random.Shared`.
  Time comes through an injected `TimeProvider` (or your own clock abstraction, if "now" has to be fed from history);
  randomness through a source created with a seed from configuration; identifiers through an injected source.
- Every selection that affects the result has an explicit `OrderBy` (including before `First`, `Take`); the response
  order of another API or SDK is not an order.
- Same inputs and same storage state → same result; this is covered by a test (T6).
- AI model responses are non-deterministic by nature: the model call is behind an abstraction at the boundary (C15), so
  the code around it is tested with a substituted response.

## A7. As of the decision moment

Implements C20; applies where the project computes something as of a past moment or reconciles events of several
parties.

- A computation as of `asOf` sees only records made no later than that moment (`RecordedAt <= asOf`) — not the date
  the event ended, if
  it was entered afterwards. The visibility rule is applied in one place.
- The same quantity for training and prediction, for report and verification, is computed by one code; duplicating
  formulas is forbidden. Samples for model validation are split only by time.
- The order of events of several parties is set by a common mark (record or message number), not by machine time or
  order of receipt. A failure between actions means "unknown", not "there is nothing", and the output says so.

## A8. Errors

- Business rule violations are `DomainException` with an `ErrorCode` (an enum in the domain), no string codes.
- Entry points have no `try-catch`. One place per application turns an exception into a response: middleware into
  `ProblemDetails` with `ErrorCode`, console into a message on stderr and an exit code.
- Exit codes are constants in one place and part of the contract: scripts rely on them.
- `try-catch` elsewhere only as a boundary (an adapter translates errors of another library into `DomainException`): the
  body is extracted into `...CoreAsync`.
- Applies if the `services` module is present: errors over gRPC — `services.md`, A8.

## A9. Validation

- Incoming requests, command parameters and configuration written by a person are checked by validators in the folder of
  the slice or subcase. The default library is FluentValidation; if it is incompatible with the project (Native AOT),
  the validator is written by hand to the same contract.
- Entry points do no `if (request is null)` and no inline field checks: they call the validator
  (`ValidateAndThrowAsync`) before the service or the read.
- A rule that needs data from storage, not only the request, is checked by the owner of that data, not by the entry
  point validator.
- An empty request body is an ordinary "bad request" response, not an unhandled exception.
- Each validator has tests.
- Applies if the `services` module is present: who validates — gateway or service — `services.md`, A9.

## A10. Configuration and secrets

- Settings come through `IOptions<T>` with `*Options` classes; sections are `nameof(SomeOptions)`; mandatory values —
  `ValidateOnStart`. Environment variables have the `@@PREFIX@@_` prefix.
- Secrets (keys, passwords, tokens) come only from the environment or a protected store. They are not in the repository,
  `appsettings*.json`, command-line arguments, output or logs. Without mandatory secrets the application does not start.
- A model holding a secret overrides `ToString()` so that it does not print the value.
- An empty allow list means "nothing is allowed", not "everything is allowed".
- Applies if the `services` module is present: connection strings and service addresses — `services.md`, A10.

## A11. Verify by physically reading

- Before changing code that relies on an existing class, interface, entity, contract or configuration, **read the source
  file**. Do not design by names from memory, the code index or documentation.
- Check the behaviour of a third-party library or API against its documentation, not from memory.
- Every decision in a plan refers to a file that was read.
- Code being replaced is a source of domain rules, not a model of structure: carry over the substance, not the files.

## A12. Documentation together with code

- A change of domain, contract or command → update the relevant files in `docs/` and `README.md` in the same change.
- A finished stage → a stage report in `docs/` and the "Current state" section in `CLAUDE.md`.
- A big design decision (database schema, formula, API contract, module boundary, security) — discuss with the user
  first, then record it in the decision log or an ADR. A smaller decision taken on the user's behalf — an entry marked
  «на перегляд» ("for review").

## A13. gRPC between services

Applies if the `services` module is present: contracts, clients, call direction — `services.md`, A13.

A call to any foreign API has a timeout. If it is unknown whether a write arrived, re-read the state first.

**Retries are client policy, not code around the call** (2026-12-30):

- The retry is declared where the client is registered in DI. There is no loop with `try-catch`, attempt counter with
  `Task.Delay` or service that repeats other calls.
- Only transient failures, named explicitly: HTTP 408, 429, 5xx, dropped connection; gRPC `Unavailable`. Validation,
  permission, "not found" and business rule errors are not retried.
- Only idempotent operations: a read, or a write with an idempotency key. `AddStandardResilienceHandler` by default also
  retries POST, so `Retry.DisableForUnsafeHttpMethods()`.
- The number of attempts is finite, the pause grows; the numbers are constants or options.
- One layer retries: two resilience handlers on a client, or a retry in the caller on top of the policy, multiply the
  load on a service that is already in trouble.
- This is not about deferred work: a queue, scheduler, event feed (A16), waiting for the database at startup and a write
  conflict in the database have their own way.

## A14. Deployment and release

- What is done only on the user's explicit word — O12 ([orchestration.md](orchestration.md)).
- Applies if the `services` module is present: images, ports, migrations during release — `services.md`, A14.

## A15. Logging

- Logs go through `ILogger` with message templates (the `LoggerMessage` generator for hot paths), without interpolation
  in the log text. A service writes to stdout. A console command puts only the result into stdout, diagnostics and
  errors into stderr.
- Forbidden to log: passwords, tokens, cookies, keys, connection strings, signed links, email and phone, contents of
  messages and files, a person's personal data. Identifiers are allowed. The same for traces and exception texts. What
  else is hidden in this project is stated in the supplement.
- Applies if the `services` module is present: telemetry and tracing — `services.md`, A15.

## A16. Event feed

Applies if the `services` module is present: events, outbox, handlers — `services.md`, A16.

## A17. Endpoint access

Applies if there is sign-in of users or callers (2026-12-30).

- **Closed by default:** the default policy requires sign-in. An open endpoint is marked explicitly
  (`[AllowAnonymous]`), and there are few of them: service health, sign-in, what is truly public.
- **Sign-in is not yet a right.** Whether an object belongs to the person is checked by the owner of the data, not only
  by the entry point.
- If there are roles, each name is a constant in one place, not a string in an attribute; reading and changing are
  different roles. A new endpoint gets its role in the same change.

## A18. MCP tools

Applies if the project itself gives AI models tools via MCP (2026-12-30).

- A tool name (`orders_search`) is set once, in its description; the C# method is named per S34. A tool is an entry
  point of a slice: thin, it lives and is registered in the same place (A2).
- The description of the tool and of each parameter says what it is for, what is needed beforehand, which values are
  allowed and what comes back: the model sees only this.
- An error is clear text on what to do next; no stack, paths or secrets. Input is checked by a validator (A9), and what
  is returned from someone else's text is data (A5).
