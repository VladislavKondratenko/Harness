# Rust code style

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/code-style-rust.md`,
> if present; it wins on conflict.

Rules for a Rust service next to .NET services (checked against a working service 2026-12-30). Shared principles —
[code-principles.md](code-principles.md) (`C*`). Numbers `RS*` and `RT*` are stable. In brackets is the rule it was
carried over from: `A*` — architecture, `S*` and `T*` — C# style, if the project has those files; the rule text itself
is clear without them.

## 1. In short

**As in .NET:** slices, small functions, up to three parameters, one type — one file, names by subject, "why" comments,
tests on a real database.

**Different:** there are no exceptions and no `null`, so error and absence are visible in the type. No classes or
inheritance either: there is data (`struct`), methods on it (`impl`) and traits. No garbage collector: every value has
one owner, others borrow it (`&`), and the compiler checks this.

| .NET | Rust | What it means for us |
| --- | --- | --- |
| `record` | `struct` with `#[derive(Debug, Clone, PartialEq)]` | fields are immutable until the variable is `mut` |
| service class | `struct` with dependencies and `impl` | a constructor is an ordinary function `new` |
| `interface` | `trait` | only at a boundary (RS22) |
| DI container | none | `lib.rs` wires dependencies by hand, visible in one place |
| `Exception`, `throw` | `Result<T, OrderError>`; `?` passes it up | whoever may fail says so in the type |
| `null`, `T?` | `Option<T>`: `Some(x)` or `None` | the compiler will not let you forget the check |
| `async`, `ValueTask` | `async fn`, run by tokio | no `Async` suffix; without `.await` nothing happens |
| `CancellationToken` | work is dropped, the channel closes | a token only to stop the service (RS26) |
| `enum`, `switch` expression | `enum` that may carry data; `match` | a missed variant is a build error; "none" is `Option` |
| `using`, namespace | `use`, module; a module is a file | a file must be declared: `mod mapper;` |
| `internal`, `public` | `pub(crate)`, `pub` | a crate is a build unit, like `.csproj` |
| `IDisposable`, `await using` | `Drop` | cleans up by itself when the value goes out of scope |
| `IOptions<T>` | `struct` from `config.rs`, read once | RS32 |
| EF Core and Dapper | sqlx: plain SQL | the compiler checks the query against the database (RS34) |
| xUnit, NSubstitute, AutoFixture | built-in `#[test]` | fakes and data by hand, `RT*` |
| Roslyn, `.editorconfig` | clippy and rustfmt | section 5 |

## 2. Structure by slices

```text
src/Services/@@Project@@.<Name>/
  Cargo.toml  Cargo.lock  build.rs  rust-toolchain.toml  rustfmt.toml  clippy.toml  deny.toml  Dockerfile
  migrations/  .sqlx/         # .sqlx — snapshot of queries, to build without a database
  src/
    main.rs                   # like Program.cs: --health-probe mode or startup
    lib.rs                    # function run: wires dependencies and the server
    config.rs  telemetry.rs  health.rs
    contracts.rs              # generated from .proto, the only place
    grpc_server.rs            # gRPC server and graceful shutdown
    errors.rs                 # error → gRPC status
    domain.rs  domain/        # order_import.rs, order_error.rs, price_provider.rs
    features/order_import.rs  # list of the slice's modules
    features/order_import/    # grpc_service.rs — input, start_reader.rs — checked start, mapper.rs,
      order_importer.rs       #   order_importer.rs — handler
      order_importer/tests.rs
    providers.rs  providers/  # folders by provider: PriceProvider implementations
    data.rs  data/usage/      # usage_repository.rs — trait, pg_usage_repository.rs
    testing/                  # fakes, for tests only
  tests/order_import.rs       # the whole service through gRPC
```

- **RS1. A slice is vertical** (A2): one folder — one action, named by subject. The input is thin: validator → handler →
  mapper. The forbidden folder names of A2 apply (`services`, `models`, `handlers`, `utils`, `common`…);
  up to 10 files in a folder.
- **RS2. Names.** Inside a service folder everything is `snake_case`: type `OrderImporter` is in `order_importer.rs`.
  We do not use a `mod.rs` file: the slice root is `order_import.rs` next to the folder, as the Rust book advises too.
- **RS3. Dependencies** (A1, A3): `features` → `domain`, `data`; `providers` and `data` → `domain`; `domain` — on
  nothing; a slice does not see another. Only `lib.rs` knows the provider; only the input, validator and mapper know
  proto. Everything is in one crate, so review watches this.
- **RS4. No separate libraries.** Parts of a service are modules of one crate while it is small. We split when it grows.

## 3. Rules

### Files, types, functions

- **RS5. One type — one file** (S1), together with its `impl`. In Rust it is common to keep several types together; we
  are deliberately stricter.
- **RS6. `use` at the top of the file** (S2): std, third-party, own. No `::*` except `use super::*` in tests, no
  `pub use` and no `as` renames.
- **RS7. Smallest visibility** (S5): no marker means private to the module, then `pub(crate)`. `pub` only for `run` and
  what `tests/` needs: they see the crate from outside.
- **RS8. A model** (S6) is a `struct` with named fields. An id goes in a wrapper `struct CustomerId(Uuid)`, so
  different ids cannot be mixed up.
- **RS9. States are `enum`, not flags and strings** (S8). Do not write a `_ =>` branch for your own enums: a new
  variant must break the build. A zero variant is needed only in `.proto`; the mapper turns it into `None` or an error.
- **RS10. Order in a file** (S27): `use`, constants, `struct`, `impl` (`new`, `pub(crate)`, private), trait `impl`s,
  other functions.
- **RS11. Size** (S11, S12): a function targets 20–25 lines, over 30 is forbidden; a file targets 150, over 200 is
  forbidden. Nesting up to two levels. Early return: `let Some(line) = next else { return; };`.
- **RS12. Parameters** (S13): up to three without `self`, no `bool` flags, more — a `struct`. Exception: `new` with
  dependencies, up to five.
- **RS13. Either changes or answers** (S15). `&mut` in a parameter says the argument will be changed; returning a
  result through it is not allowed.
- **RS14. No functions inside functions** (S32). An `async move { … }` block or a closure (lambda) of several lines is
  a separate named function.
- **RS15. Names** (C1): a verb, as in .NET, but `snake_case`: `find_open_order`. Conversions follow Rust custom: `as_`
  is free, `to_` is a copy, `into_` takes the value; mappers are functions `map_to_*`, not `From`: it shows what they
  convert into. Field access is `currency()`, without `get_`. A trait has no `I`: `UsageRepository`, the implementation
  is `PgUsageRepository`.
- **RS16. Explicit types** (S16) on a local variable when the type is not visible on the right:
  `let price: Money = provider.quote(…).await?;`. When the right side is `OrderImporter::new(…)`, a model literal or
  the pair from `mpsc::channel`, do not repeat it. Rust code usually omits this too; it is easier for us to read.
- **RS17. One action in an argument** (S22, S23). A `.iter().filter(…).map(…)` chain goes into its own variable. `?`
  and `.await` do not count as actions.
- **RS18. No magic values** (S21): `const LINE_CAPACITY: usize = 32;` with a reason. Time is a `Duration`, not a number.
- **RS19. Numbers.** No `as`: it truncates silently. Widen with `u64::from(count)`, narrow with
  `u32::try_from(value)?`.
- **RS20. Small things.** Strings — `format!("{count} шт.")` (S20). No extra variable before returning (S24). Repeating
  `let` with the same name only for the same value in a new form. S17, S18, S19 and S25 make no sense in Rust or apply
  by themselves.
- **RS21. New in the language:** edition 2024; chained conditions `if let Some(x) = a && x.is_ready()`; `if let` in a
  `match` arm guard; `assert_matches!`; `#[expect(…, reason = "…")]` instead of `#[allow]`: a needless exception
  reports itself. Nothing from nightly.

### Traits, errors, threads, logs, data

- **RS22. A trait at a boundary** (S10, C15): external provider, repository, clock — where substitution is needed. The
  rest are ordinary types. A dependency is `Arc<dyn PriceProvider>`: `Arc` is shared ownership, `dyn` is a choice at
  run time. Async in such a trait needs `#[async_trait]`.
- **RS23. Errors** (A8): one `enum` per subject with `thiserror`, only `errors.rs` translates it into a gRPC status;
  what a person typed or said is not in the error. Production code has no `unwrap`, `expect`, `panic!`, `todo!` or `items[0]`.
  `let _ = result;` swallows an error — forbidden.
- **RS24. A panic** is a breakage in the code. Its own `panic::set_hook` writes it to the log, location only: the text
  may hold a person's data. Do not set `panic = "abort"`: a third-party library must fail one request, not the whole
  service.
- **RS25. `unsafe` is forbidden** in our code. Write a lifetime (`'a` — how long the borrow lives) only when it does
  not build without it; models own their fields. `clone()` is for `Arc` and small models; pass large data on instead of
  copying.
- **RS26. Cancellation** (S14). On the server side a client drop in a request stream looks like a normal end, so watch
  the response channel: `responses.closed()`. The person closed the app: the channel closes, `send` returns an error,
  and that is a normal end. A function can be cut off at every `.await`, so an indivisible write is one transaction.
  Service shutdown — `CancellationToken` and `TaskTracker`, up to 30 s.
- **RS27. Heavy work goes outside tokio.** A few tokio threads serve everyone. Long CPU work gets a separate
  `std::thread` (tokio advises so), and the result comes back through a `oneshot` channel; short work —
  `spawn_blocking`. No more at once than a `Semaphore` allows.
- **RS28. Backpressure.** Only bounded channels. A full channel stops reading from gRPC, and the sender waits. Do not
  hold a lock across `.await`.
- **RS29. Deadlines.** An external call goes in `tokio::time::timeout`. A stream gets its own silence limit:
  `Server::timeout` acts only until the response starts.
- **RS30. Comments** (S29–S31): in English, only "why". Old Ukrainian comments are translated only when the code next
  to them changes. `///` on traits, domain models and enums. No dead code or `TODO`.
- **RS31. A log without personal data**: `tracing`, fields separate. `#[instrument]` only with `skip_all`: without it,
  it writes all arguments. What a person typed or said (recognised speech, audio) goes in
  its own type whose `Debug` shows only the length; for proto with such text — `skip_debug` in `build.rs`.
- **RS32. Configuration**: `config.rs` reads `@@PREFIX@@_*`, `PORT`, `HEALTH_PORT` once at startup; if one is missing,
  do not start. A secret is a `SecretString`.
- **RS33. Time and ids** (C19): `SystemTime::now`, `Instant::now`, `Uuid::new_v4` only in the implementation of the
  clock and the generator. Exception: `tokio::time::Instant` — tests pause its time, so a duration needs no clock.
- **RS34. Database** (A4): sqlx, the service's own schema. `query!` checks SQL against the schema during the build. By
  default the service applies migrations itself at startup via `sqlx::migrate!`, so its database role owns the schema;
  the project supplement names another way (A14).
- **RS35. Dependencies.** A new one comes with a reason and a license in the report. Cargo itself does not take a
  version younger than three days (`global-min-publish-age = "3 days"`).
- **RS36. Layout.** rustfmt does the wrapping, a line is 120 characters (the usual 100 is too little for us). Blank
  lines split a function body into sections by meaning (S26, S28); a file ends with a newline (S4).

### Tests

- **RT1. What** (T0): handlers, validators, repositories, trait implementations on recorded data. Mappers go with them.
- **RT2. Where** (T1). `order_importer/tests.rs` next to the code: that way internals are visible. The whole service —
  in the `tests/` of the service itself, not of the repository.
- **RT3. Fakes** (T2) are written by hand: `FakePriceProvider` in `src/testing/` under `#[cfg(test)]`. Data comes from
  `create_order()` functions.
- **RT4. Name** (T3): `import_adds_lines_when_stream_ends`, the scenario in English is `///`. Arrange, act and assert
  are three paragraphs (T4); `unwrap` is allowed.
- **RT5. A real database** (T5): `#[sqlx::test]` gives every test its own. Rust cannot skip a test during a run:
  without an address it fails. The gate script provides the database through `DATABASE_URL`, the queue through
  `@@PREFIX@@_TEST_RABBITMQ`.
- **RT6. Time** (T6): `#[tokio::test(start_paused = true)]`, no real waiting. The `RS*` rules apply here too (T7).

## 4. Examples

| Bad | Good |
| --- | --- |
| `let line = next.unwrap();` | `let Some(line) = next else { return; };` |
| `tracing::info!("клієнт {name}");` | `tracing::info!(line_count, "замовлення прийнято");` |
| `let boxes = (items / 12) as u32;` | `let boxes: u32 = u32::try_from(items / BOX_SIZE)?;` |
| `catalog.rebuild(&items)` in an async function: all stall | `thread::Builder::new().spawn(move \|\| job.run(writer))` |
| `mpsc::unbounded_channel()` | `mpsc::channel(LINE_CAPACITY)` |

A whole slice: the client sends a stream of order lines, the service replies with prices. `Send + Sync` means "can be
passed between threads". After the response starts, an error is no longer a status but the last message of the stream.

```rust
// domain/price_provider.rs
/// Gives prices for the lines of one order.
#[async_trait]
pub trait PriceProvider: Send + Sync {
    /// Returns once everything is sent. A closed channel means the client left, not an error.
    async fn quote(&self, order: OrderImport, streams: OrderStreams) -> Result<(), OrderError>;
}

// features/order_import/order_importer.rs
    /// A failed write does not affect the client, but the log keeps an error with the count.
    async fn record(&self, customer_id: CustomerId, line_count: u32) {
        if line_count == 0 {
            return;
        }

        match timeout(RECORD_TIMEOUT, self.usage.add(customer_id, line_count)).await {
            Ok(Ok(())) => {}
            Ok(Err(error)) => tracing::error!(%error, line_count, "рядки не записано"),
            Err(_) => tracing::error!(line_count, "рядки не записано: база мовчить"),
        }
    }

// features/order_import/grpc_service.rs
#[tonic::async_trait]
impl OrderImportService for GrpcService {
    type ImportStream = ReceiverStream<Result<ImportReply, Status>>;

    async fn import(
        &self,
        request: Request<Streaming<ImportRequest>>,
    ) -> Result<Response<Self::ImportStream>, Status> {
        let customer_id: CustomerId = read_customer_id(request.metadata()).map_err(map_to_status)?;
        let span: Span = open_span("import", find_trace_parent(request.metadata()));
        let mut requests: Streaming<ImportRequest> = request.into_inner();
        let start: ImportStart = read_start(&mut requests, self.limits.max_silence)
            .await
            .map_err(map_to_status)?;

        let order: OrderImport = map_to_order(start, customer_id);
        let (responses, reader) = mpsc::channel(RESPONSE_CAPACITY);
        let link = ImportLink { requests, responses };
        let work = self.importer.clone().import(order, link);
        self.tasks.spawn(work.instrument(span));
        Ok(Response::new(ReceiverStream::new(reader)))
    }
}

// features/order_import/order_importer/tests.rs
/// No slot — the answer comes at once instead of a queue.
#[tokio::test]
async fn import_reports_busy_when_no_slot() {
    let setup: Setup = create_setup(0, WORKING);

    let contents: Vec<Content> = run(&setup, iter(create_lines())).await;

    assert_eq!(contents.last().cloned(), create_failure(ImportFailureReason::Busy));
    assert_eq!(contents.len(), 1);
}
```

## 5. Tools and gates

`rust-toolchain.toml` pins the Rust version. Lint levels are `[lints]` in `Cargo.toml`, limits are `clippy.toml`.

| Caught by machine | By what |
| --- | --- |
| RS2, RS6, RS9 | `mod_module_files`, `wildcard_imports`, `pub_use`, `wildcard_enum_match_arm` |
| RS7, RS25, only English names | `unreachable_pub`, `unsafe_code = "forbid"`, `non_ascii_idents` (the compiler itself) |
| RS11 | `too_many_lines` = 30 without blank lines and comments; `excessive_nesting` = 4 (counts `impl` and function) |
| RS12 | `too_many_arguments` = 4 including `self`; `fn_params_excessive_bools` = 0 |
| RS19, RS20 | `as_conversions`, `let_and_return`, `shadow_unrelated` |
| RS23 | `unwrap_used`, `expect_used`, `panic`, `todo`, `indexing_slicing`, `let_underscore_must_use` |
| RS28, RS31 | `await_holding_lock`; `print_stdout`, `dbg_macro` |
| RS28, RS33 | `disallowed_methods`: `unbounded_channel`, `SystemTime::now`, `Instant::now`, `Uuid::new_v4` |
| rule exceptions | `allow_attributes_without_reason`; the rest — clippy groups `all` and `pedantic` |
| RS35 | `cargo deny`: licenses (GPL does not pass), sources; advisories when the user allows fetching their database |

What RS23 forbids is allowed in tests by `allow-*-in-tests`.

**Review only:** RS3, RS5, RS10, RS13–RS18, RS22, RS26, RS27, `skip_all` in RS31, file length, a fourth parameter of a
function without `self`, a third nesting level outside `impl`, blank lines, comment language. rustfmt on stable does
not order `use` groups either. Generated code sits under one `#[allow(…, reason = "…")]` in `contracts.rs`.

Gates — `sh tools/rust-gates.sh`: rustfmt, clippy, tests and, where present, `cargo deny` and the query snapshot. The
script is a seed: the project adds its databases to it. Warnings become errors through `[lints]`, not through an
environment variable: that would hit third-party code too. For the same reason clippy runs with `--no-deps`. What was
not run is not called green.

## 6. Place in the repository

The service sits next to the others; it is not in the .NET solution file. The contract is the shared `.proto`, one for
all. During the build `build.rs` reads it through `tonic-prost-build` and puts the code into the `target/` folder, not
into git; `contracts.rs` includes it with the line `tonic::include_proto!("@@prefix@@.orders.v1")`. `protoc` is not
needed: `protox` parses the `.proto`. The same change adds the image build to the pipeline and `target/` to
`.gitignore`.

Matches the other services: service headers, error statuses, gRPC on `PORT`, `/health` on `HEALTH_PORT`, OTLP, Trace ID
in the log. .NET libraries cannot be used here, so these are small modules of our own.

## 7. Sources

Read 2026-12-29. Current versions are in the service's `Cargo.lock`; here is only where the rules came from.

- **Language**, edition 2024: [Edition Guide](https://doc.rust-lang.org/edition-guide/rust-2024/index.html),
  [naming](https://rust-lang.github.io/api-guidelines/naming.html),
  [tests](https://doc.rust-lang.org/book/ch11-03-test-organization.html),
  [`expect`](https://doc.rust-lang.org/reference/attributes/diagnostics.html),
  [modules](https://doc.rust-lang.org/book/ch07-05-separating-modules-into-different-files.html).
- **Rust releases:** [1.88 — chained conditions](https://blog.rust-lang.org/2025/06/26/Rust-1.88.0/),
  [1.95 — `match`](https://blog.rust-lang.org/2026/04/16/Rust-1.95.0/),
  [1.96 — `assert_matches!`](https://blog.rust-lang.org/2026/05/28/Rust-1.96.0/),
  [1.97 — warnings](https://blog.rust-lang.org/2026/07/09/Rust-1.97.0/),
  [1.100 — version delay](https://blog.rust-lang.org/2026/11/12/Rust-1.100.0/),
  [1.101](https://blog.rust-lang.org/2026/12/24/Rust-1.101.0/).
- **clippy, rustfmt, rustup:** [lint list](https://rust-lang.github.io/rust-clippy/stable/index.html),
  [limits](https://doc.rust-lang.org/clippy/lint_configuration.html),
  [rustfmt](https://github.com/rust-lang/rustfmt/blob/HEAD/Configurations.md),
  [toolchain](https://rust-lang.github.io/rustup/overrides.html).
- **tokio** 1.55: [heavy work](https://docs.rs/tokio/latest/tokio/task/fn.spawn_blocking.html),
  [time in tests](https://docs.rs/tokio/latest/tokio/time/fn.pause.html),
  [shutdown](https://docs.rs/tokio-util/latest/tokio_util/task/task_tracker/struct.TaskTracker.html).
- **tonic, prost** 0.14 (the next tonic version will be breaking): [status](https://github.com/grpc/grpc-rust),
  [server](https://docs.rs/tonic/latest/tonic/transport/server/struct.Server.html),
  [streams](https://github.com/hyperium/tonic/blob/master/examples/src/streaming/server.rs),
  [build](https://docs.rs/tonic-prost-build/latest/tonic_prost_build/),
  [protox](https://docs.rs/protox/latest/protox/).
- **sqlx** 0.9: [`query!`](https://docs.rs/sqlx/latest/sqlx/macro.query.html),
  [tests](https://docs.rs/sqlx/latest/sqlx/attr.test.html),
  [snapshot](https://github.com/launchbadge/sqlx/blob/main/sqlx-cli/README.md).
- **tracing** 0.1, **opentelemetry** 0.33 (logs and metrics stable, traces beta):
  [`instrument`](https://docs.rs/tracing/latest/tracing/attr.instrument.html),
  [status](https://github.com/open-telemetry/opentelemetry-rust).
- [thiserror](https://docs.rs/thiserror/latest/thiserror/) 2, [secrecy](https://crates.io/crates/secrecy) 0.10,
  [async-trait](https://docs.rs/async-trait/latest/async_trait/) 0.1,
  [cargo-deny](https://embarkstudios.github.io/cargo-deny/checks/index.html) 0.22.
