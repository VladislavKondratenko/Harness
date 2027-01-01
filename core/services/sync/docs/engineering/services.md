# Service architecture: gRPC, events, database

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/services.md`,
> if present; it wins on conflict.

A continuation of [architecture.md](architecture.md) for solutions of several services: the same `A*` numbers, only what
is missing there. Code style: [code-style-csharp.md](code-style-csharp.md). Recipes: skills `@@prefix@@-add-entity` and
`@@prefix@@-add-grpc-contract`.

**Default and alternative.** Projects answer these questions differently. The core gives the default for a new project;
a project that chose otherwise says so in one line in the supplement.

| Question | Default | Alternative |
| --- | --- | --- |
| Split (A1) | micro-monoliths: a service per concern, libraries with slices inside | a service is one project; or a monolith |
| Database (A4) | database per service, schema per library | one instance, schema and DB user per service; one `DbContext` |
| Reads (A4) | Dapper | EF Core without tracking |
| What already happened (A16) | events through RabbitMQ with outbox | only gRPC calls with retry and compensation |

**What the supplement maintains** (`local/services.md`), in the same change as the code: the list of services and
libraries (A1), "Schemas and tables" (A4), "Call direction" and "External APIs" (A13), the event map (A16) if it has no
separate file.

---

## A1. Services and dependencies

Micro-monoliths: one service, one concern, its own process, image and database. Inside, a service is split into
libraries, a library into vertical slices (A2). Between services: gRPC for requests and actions (A13), a broker for what
already happened (A16). Outward there is only the frontend web server: it serves the app and proxies `/api/` to the
gateway over a private network.

```text
src/
  Gateway/@@Project@@.Storefront          ← gateway: REST controllers, OpenAPI, sign-in; no business logic
  Services/@@Project@@.{Module}           ← service host: `Program.cs`, `Dockerfile`, ports; no logic
  Services/@@Project@@.{Module}.{Library} ← service library: `Domain/`, `Data/`, `Features/`; own database schema
  Protos/{Module}/                        ← module `.proto`: contracts, events; not a project, consumers include files
  Shared/@@Project@@.SharedKernel         ← technical, no domain logic: host and ports, `/health`, errors,
                                            gRPC interceptors, call context, telemetry
  Shared/@@Project@@.EventFeed            ← event feed: envelope, publisher, listener, event store (A16)
```

- **A library is a separate project** (`Microsoft.NET.Sdk`), the compiler holds the boundary. `Domain/`: domain
  `record`s, enums, rules and formulas; `Data/`: A3, A4; `Features/`: slices. `public` outward: only registrations
  (`Add{Library}()`, `Map{Library}()`) and what the host really needs.
- **Libraries of one service do not reference each other** (exception: `DataProvider`, A4): what they share is an event,
  a request to the owner, or a copy. When one asks another, the asking one declares an interface, and the host gives it
  an adapter without logic.
- **A service with one concern** has no libraries: `Domain/`, `Data/`, `Features/` sit in the host itself. This is also
  the "a service is one project" variant for the whole solution while the services are small.
- **Dependencies:** host → its libraries; library → `SharedKernel`, if needed `EventFeed` and `.proto`. Gateway → only
  shared projects and the `.proto` of the services it calls. A service **never** references another service's project.
- **Including `.proto`:** own: `GrpcServices="Both"` (server, and client for own tests), others': `Client` (`Both` when
  tests need a stub server), messages or events only: `None`. The exact line is in the skill
  `@@prefix@@-add-grpc-contract`.
- Tests: `tests/@@Project@@.{Module}.Tests` per service together with its libraries, and per gateway.

## A2. Service and gateway slices

- **One `.proto` `service` per slice**, its RPCs are the slice's use cases. The `GrpcService` class is thin: validator →
  service → mapper. If a contract has one `service` for several subjects, a thin `GrpcService.cs` in the `Features/`
  root only delegates to the slice services.
- In the gateway a slice is `Controller.cs`, the REST ↔ proto mapper (`MapToProto`, `MapToResponse`), `*Request` /
  `*Response` models, validators. A service of its own only to orchestrate several services.
- A slice with only event handlers needs no `Registrations.cs`: the event feed registers them (A16).
- A service's `Features/Shared/{Subject}/`: ports to other services, checks of the caller and of the object owner.
- What several gateway slices share goes into a project-level folder by subject (`Authentication/`, `Clients/`,
  `Users/`), not into `Features/Shared/`. Its name does not match a contract gRPC service name: the namespace would
  shadow the client.
- The host's `Program.cs` calls only registrations of shared projects and libraries (`Add{Library}()`,
  `Map{Library}()`); the library itself registers slices.
- Between services enums travel only as `enum` in `.proto`.

## A3. Data boundary and mapping

- EF entities (`*Entity`) and MongoDB documents are `internal` in `Data/` and **never leave above the repository**.
  Slice services work only with domain `record`s.
- Generated proto types do not get into `Domain/` and `Data/`: they are mapped in the slice's `Mapper.cs`
  (`proto.MapToModel()`, `model.MapToProto()`). The entity mapper is `Data/{Subject}/{Subject}Mapper.cs`
  (`entity.MapToModel()`, `model.MapToEntity()`), created together with the entity.
- Every entity read or written outside `Data/` has a domain `record`. Bulk writes go through repositories, with bulk
  methods (`AddRangeAsync(IReadOnlyList<OrderLine> lines, CancellationToken)`).
- **Exception to "a mapper without logic": `oneof` in `.proto`** (2026-12-30). Which field is set cannot be read without
  a choice, so the choice lives in a separate static class next to the mapper: `Read` from contract to domain, `Create`
  the reverse. The mapper moves the fields themselves.
- **Exact quantities in proto:** money is `int64` in minimal units plus a currency code; fractions (weight, quantity,
  percentages) are a `string` with a decimal number or an own `Decimal` message in `SharedKernel`; in the domain,
  `decimal`. Size is `int64` in bytes, time `google.protobuf.Timestamp`, duration seconds; the unit is in the field
  name.

## A4. Persistence

**Who owns what**

- **Database per service, schema per library:** a library has its own schema, its own `{Library}DbContext` (`internal`,
  in `Data/`) and its own migrations. Nobody reads or writes another's database or schema. The DB user has rights only
  to its own.
- Foreign keys between schemas are forbidden; a reference to another's object is an identifier (`ClientId`) without FK.
- **PostgreSQL for facts the code acts on; MongoDB for documents and correspondence;** both belong to their service.
  Redis: only what can be lost at any moment. Which service has which database is in the supplement.
- **A person's data is erased by every library that has it:** it implements the shared eraser interface and listens to
  the account deletion event. A new table with a person's data means a line in the eraser and in the erasure test in the
  same change.
- A new table means a new row in the supplement's "Schemas and tables" table in the same change:
  `Database | Schema | Tables`.

**Access**

- **Repositories by subject:** `IOrderRepository`, `IStockRepository`. The interface is `public` within the service, the
  implementation `internal`. Reads for display and bulk writes may live separately. Slices never inject `DbContext`.
- A transaction across several repositories of a service: `IUnitOfWork` (`Data/Transactions`). There are no transactions
  between services: consistency comes from idempotent calls, events and compensation (A13, A16).
- **Context per call:** a repository injects `IDbContextFactory<{Library}DbContext>` and opens a context in every
  method: a long-lived context gets shared between parallel calls and fails. Exception: bulk repositories inside
  `IUnitOfWork`. An event handler runs in the listener's transaction (A16), so a repository does not open its own there.

**EF Core writes, Dapper reads** (2026-12-29; PostgreSQL). `DbContext` owns the data: writes and migrations. A read
after which nothing is changed is SQL through Dapper:

- the query lives in its slice (`Features/{Slice}/{Subject}Query.cs`, `internal`) and returns exactly what the slice
  needs; there is no shared read repository;
- what is read in order to change it (lock, check before write) stays in EF: same transaction, same context;
- a read through a neighbouring library's interface is Dapper, even if the caller writes afterwards: there is no shared
  transaction there;
- SQL is a raw string (S20), values only as parameters, columns listed (no `SELECT *`), schema from `SchemaName`, enum
  name through `nameof`;
- every query has a test on real PostgreSQL (T5): the compiler will not notice a renamed column in SQL.

*Alternative: read through EF too:* in repositories without tracking (`AsNoTracking`); for heavy reads, a separate slice
context `{Subject}DbContext` with `QueryTrackingBehavior.NoTracking`, `ExcludeFromMigrations()`, without
`DesignTimeDbContextFactory`, with configurations of only `ToTable`, keys, relationships. Two ways of reading are not
mixed in one project.

**MongoDB: a separate library `@@Project@@.{Module}.DataProvider`** (2026-12-29), one per service. The service sees only
.NET interfaces; driver, collections and documents are `internal` in it. Inside: folders by subject.

- The provider takes the driver package with `PrivateAssets="compile"`: whoever references it does not see driver types.
- The models the interfaces accept and return live in this same library: the service references it, not the reverse.
  Indexes, seed data, transactions (needs a replica set) and the event feed are there too; no subject rules in it.

**Queries, configurations, migrations**

- Updates and deletes: `ExecuteUpdateAsync` / `ExecuteDeleteAsync`; loading an entity only when the logic cannot be
  expressed as a query. Bulk inserts in batches.
- Search text for `LIKE`/`ILIKE` is escaped: `%`, `_`, `\` from a person are ordinary characters.
- Entity configuration: blocks in order: `ToTable` (with check constraints) / key / properties and indexes /
  relationships. `OnDelete` always explicit (reference data: `Restrict`, document lines: `Cascade`). Column names in
  check SQL through `nameof` in an interpolated raw string: `private const string` if it holds only `nameof`;
  `private static readonly` if there are numeric limits (C# does not allow `int` in a `const` string).
- Limits of domain ranges are `public const` in the domain model; both check SQL and validators use them.
- Migrations are named by content (`AddDeliverySlots`, not `Update3`). The service applies them itself at startup; a
  separate release step if the project supplement says so (A14). A schema change is compatible with the previous version
  of the code.

## A8. Errors

- In a service the `SharedKernel` gRPC interceptor turns `DomainException` into `RpcException` with a status and
  `ErrorCode` in trailers; in the gateway one middleware turns `RpcException` into `ProblemDetails` with the same
  `ErrorCode`.
- If the code is not enough, details (field numbers or names) go in a separate trailer. No text typed by a person
  and no personal data there.

## A9. Validation

- The gateway validates the REST request (shape, required fields); the service validates the gRPC request fully: it does
  not trust the gateway on business rules. A rule that needs data is checked by the owner service; the gateway does not
  repeat it.

## A10. Configuration

- Connection string from the variable `@@PREFIX@@_{MODULE}_DB`, broker `@@PREFIX@@_RABBITMQ_URI`, MongoDB
  `@@PREFIX@@_{MODULE}_MONGODB_URI`. The host's `Program.cs` reads them from configuration and passes them to
  `Add{Library}(...)`; default values only in `DesignTimeDbContextFactory`.
- Addresses of other services: `@@PREFIX@@_{MODULE}_GRPC_URL` (locally `http://localhost:<port>`, in deployment the
  service name), options `{Module}ClientOptions`.
- Generating the OpenAPI document during build starts the host with `ValidateOnStart`, but it listens on no port and
  opens no connections, so stubs for the connection string, addresses and keys are substituted there.
- Cache and short-lived state in Redis are optional: without the variable or on failure the action is skipped with a
  warning, the service works.

## A13. gRPC between services

- **Contract:** `.proto` in `src/Protos/{Module}/`, package `@@prefix@@.{module}.v1`,
  `option csharp_namespace = "@@Project@@.{Module}.Contracts.V1"`. Compatibility, names and field numbers: `PB*` below.
  A contract that other repositories take, they copy as a file: warn them about a change.
- **Transport:** HTTP/2 without TLS (h2c) only inside the private network. gRPC is not published outward.
- **Clients:** `AddGrpcClient<T>` with the address from options (A10) and a deadline on every call. A write that may be
  repeated carries an idempotency key.
- **gRPC retries** (rules: A13 in `architecture.md`): `RetryPolicy` in the channel's `ServiceConfig.MethodConfigs`, for
  named methods. An HTTP policy does not fit here: a gRPC error usually arrives with status 200. `MaxAttempts` counts
  the first call too, and the channel limit `MaxRetryAttempts` is 5 by default.
- **Several instances of a service** (2026-12-30): HTTP/2 holds one connection, and an ordinary load balancer sends all
  calls to one instance. Then the address is `dns:///`, `ServiceConfig` has `RoundRobinConfig` next to retries,
  `ChannelCredentials` is set explicitly, the cluster has a headless Service. One shared extension in `SharedKernel`
  configures it. With one instance none of this is needed (C11).
- **Call context:** the gateway authenticates the person and passes their id in the `x-@@prefix@@-user-id` metadata
  (if needed, also the session or tenant id) with a client interceptor; the `SharedKernel` interceptor puts them
  into `ICallContext`. Services trust metadata only from the private network and check themselves that the object
  belongs to the person from the context. A caller outside the trust boundary proves itself with a token the service
  checks itself.
- **Internal calls without context** (service ones, for one-off modes) are marked as internal in `.proto` and have no
  REST. **Admin** calls: a separate package `@@prefix@@.{module}.admin.v1`: an interceptor checks the caller key for the
  whole package, and whether the administrator is active is a second check, also in the interceptor, not in every
  method.
- **Whoever is asked answers from its own database and asks nobody.** An exception is a table row with a reason.
- **Call direction:** the supplement table `Caller | Callee | Why` (timeout, retries, behaviour on failure); no cycles,
  a new arrow only on the user's word (System Design) and a row in the same change.
- **External APIs** (and the AI provider): a second table: `Caller | External API | Timeout | Retries | On failure`.
- **One service calls the AI model;** its name, limits and prices are in its configuration, other services do not know
  them.
- Every service has gRPC health (`grpc.health.v1`) and HTTP `/health` for the platform.

### Protobuf

- **PB1. One source of the contract.** Code for all languages is only generated from `.proto`, never written by hand or
  committed. Contracts shared with other languages may be kept in `protos/`, where the path mirrors the package: chosen
  in the supplement.
- **PB2. Version in the package.** Only compatible changes. An incompatible change is a new `v2` package, not an edit of
  `v1`.
- **PB3. Full names, no abbreviations** (C1): `DELIVERY_DURATION`, not `DLV_DUR`. `service` is the slice subject
  (`Orders`), messages `{Rpc}Request` / `{Rpc}Reply`. Messages and enums `PascalCase`, fields `snake_case`, enum values
  `UPPER_SNAKE_CASE`.
- **PB4. Enum values without the enum name prefix,** except the zero one: `ORDER_STATUS_UNSPECIFIED = 0`, then
  `ACCEPTED = 1`. Protobuf requires a zero in every enum, and enum values of one package share one namespace, so a bare
  `UNSPECIFIED` in two enums will not compile. If other values of two enums in a package collide, they need the prefix
  too. In C# the generator strips the prefix itself. Zero means "not set", and the server rejects it (C8). A number
  outside the enum is rejected the same way: proto3 lets it through silently, on both sides.
- **PB5. Field numbers are not reused.** A new field gets a new number; a removed one goes to `reserved` (number and
  name).
- **PB6. Comments in English**, about the "why" and units of measure (C10). Old Ukrainian comments are translated only
  when the code next to them changes.
- **PB7. Every RPC has its own `Request` and `Reply`** (2026-12-30), even empty ones: a shared message, `Empty` or a
  bare primitive cannot be extended later without affecting others. Order in the file: `syntax`, `package`, `option`,
  `import`, `service`, messages.

## A14. Deployment

- An image per service: `Dockerfile` in the host folder, build context is the repository root. A new service: image,
  build and migrations in the same change; manifests where the project keeps them (the supplement says).
- Services listen for gRPC (h2c) on `PORT` and HTTP/1.1 `/health` on `HEALTH_PORT`; the container check is the service's
  own `--health-probe`. `/health` checks its own database, but neither the broker nor another's storage: without them
  the service works, events wait in the database.
- On Windows a service listens only on localhost (2026-12-28): otherwise the firewall asks for permission for every
  worktree. On Linux, all addresses. Test servers open `127.0.0.1`.
- Shutdown is graceful and no longer than 30 s: the service lets started requests and events finish, the next instance
  takes the rest.
- By default the service applies migrations at startup (2026-12-30), before the first request: under a lock, so two
  instances do not do it together; a migration error stops startup. The project supplement may instead assign a separate
  image or task before the release. Either way a repeated run is safe, and before a release with a schema change there
  is a database backup. The user's consent to the release is also consent to the migrations, so an irreversible
  migration is named to them separately.

**Images for a local stand** (2027-01-01). Two ways of building, one Dockerfile:

- **Release: everything inside Docker**, in CI. The SDK is the one of the image.
- **Local stand: this computer compiles, Docker only packs.** `sh tools/build-images.sh --changed`: one
  `dotnet publish` for all changed services and one build of the site, so a shared library is compiled once. The release
  Dockerfile stays the same, only its stage `build` is replaced by the compiled files: the entry point, the user, the
  ports and the check cannot drift from the server. Measured on a solution of 19 images: 7 minutes for 6 services with
  the site and migrations, 2 when nothing changed.
- **Never release an image built locally:** another SDK compiled it. Rust and Python are built by Docker in both cases.
- For this the Dockerfile has a stage named `build`, and the last stage takes its files from `/app` (service),
  `/repo/web/<output folder>` (site), `/bundles` (migrations). Targets are in `docker-bake.hcl`, the rest in
  `tools/build-images.local.sh`. A bundle of migrations is made again only after a change in `Data/` of its project.
- **The stand is updated by one command** of the project (its name is in the supplement): build what changed, apply
  migrations, recreate only the containers whose image changed. Data stay, and so does the choice between a fake and a
  paid external service: an update never turns the paid one on. Erasing data is a separate command that touches only the
  Docker project of this stand.

## A15. Telemetry

- .NET writes structured JSON logs. **Trace ID is in every line** written during a request or event: one search shows
  the whole path. Third-party libraries' own lines (ASP.NET Core, SQL, HttpClient) only from `Warning`.
- OpenTelemetry is connected at one point in `SharedKernel` (`Add@@Project@@Telemetry()`) for all hosts: traces (ASP.NET
  Core, gRPC, HttpClient, database, event feed), metrics and logs; export is OTLP. Settings are the standard
  `OTEL_EXPORTER_OTLP_*` variables; without an endpoint telemetry is off, the service starts.
- Trace context travels in gRPC metadata (W3C `traceparent`), and to an event listener in a message header: one trace
  from the request to the last listener. Work done on another day starts a new trace that carries the id of the
  previous one.
- Own metrics and spans: `ActivitySource` / `Meter` per service (`@@Project@@.{Module}`), names by subject
  (`@@prefix@@.{module}.{event}`). No event contents in logs and traces.

## A16. Event feed

- **An event is something that already happened** (`OrderPaid`, not `PayOrder`); only the data owner publishes it. It is
  described as a message in the owner's `.proto`, changes only compatible: a field may be added, not renamed or removed.
- **Only the envelope is shared:** event id, time, person id, Trace ID, hop counter. There are no shared event
  models; a new event is added alongside, existing ones do not change.
- **An event is written in the same transaction as the state change** (outbox): the repository puts it into its
  `DbContext` together with the entities, the feed sends it to the broker. Publishing to the broker directly from
  service code is forbidden.
- **A handler** (`IEventHandler<TEvent>`) is short work with its own database in the listener's transaction; no calls to
  other services or the model in it. A repeat of the same event does not reach the handler: accepted event ids
  are recorded.
- **Failed:** three more attempts (while the database is unavailable they do not count), then the
  `{module}.{library}.dead` queue and an `Error` line in the log. An event never disappears silently.
- **A new event or a new listener means a row in the event map** in the same change (2026-12-30); a script checks the
  map against registrations, if the project has one.
- **Exception: broadcast:** every copy of the service hears the event, without database, retries or a failure queue.
  Only to show something on an open screen, and the app fetches what was missed by itself; work that must not be lost is
  not done this way.
- **Exception: a service without its own database:** it publishes the event directly, with broker confirmation and an
  id derived from the data, so a repeat adds nothing. Not confirmed: the caller sees an error and repeats.
- No texts of correspondence or mail and no unnecessary personal data in events. Size up to 200 KiB.
