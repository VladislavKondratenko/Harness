# Стиль коду Rust

> Керований файл Harness: у проєкті не правити. Доповнення проєкту — `docs/engineering/local/code-style-rust.md`,
> якщо є; за суперечності діє воно.

Правила для сервісу на Rust поруч із сервісами .NET (звірено з робочим сервісом 2026-12-30). Спільні принципи —
[code-principles.md](code-principles.md) (`C*`). Номери `RS*` і `RT*` стабільні. У дужках — правило, з якого перенесено:
`A*` — архітектура, `S*` і `T*` — стиль C#, якщо ці файли в проєкті є; сам текст правила зрозумілий і без них.

## 1. Коротко

**Як у .NET:** зрізи, малі функції, до трьох параметрів, один тип — один файл, назви за предметом, коментарі «чому»,
тести на справжній базі.

**Інакше:** винятків і `null` немає, тож помилка й відсутність видні в типі. Класів і наслідування теж немає: є дані
(`struct`), методи до них (`impl`) і трейти. Збирача сміття немає: кожне значення має одного власника, решта його
позичає (`&`), і це перевіряє компілятор.

| .NET | Rust | Що це означає для нас |
| --- | --- | --- |
| `record` | `struct` з `#[derive(Debug, Clone, PartialEq)]` | поля незмінні, доки змінну не названо `mut` |
| клас сервісу | `struct` із залежностями та `impl` | конструктор — звичайна функція `new` |
| `interface` | `trait` | лише на межі (RS22) |
| DI-контейнер | немає | залежності складає руками `lib.rs`, видно в одному місці |
| `Exception`, `throw` | `Result<T, OrderError>`; `?` віддає вище | хто може не впоратися, каже це типом |
| `null`, `T?` | `Option<T>`: `Some(x)` або `None` | забути перевірку не дасть компілятор |
| `async`, `ValueTask` | `async fn`, виконує tokio | без суфікса `Async`; без `.await` не робиться нічого |
| `CancellationToken` | роботу кидають (drop), канал закривається | токен — лише для зупинки сервісу (RS26) |
| `enum`, `switch`-вираз | `enum`, що може нести дані; `match` | пропущений варіант — помилка збірки; «немає» — `Option` |
| `using`, namespace | `use`, модуль; модуль — це файл | файл треба оголосити: `mod mapper;` |
| `internal`, `public` | `pub(crate)`, `pub` | crate — одиниця збірки, як `.csproj` |
| `IDisposable`, `await using` | `Drop` | прибирає саме, коли значення виходить з області |
| `IOptions<T>` | `struct` з `config.rs`, прочитана раз | RS32 |
| EF Core і Dapper | sqlx: звичайний SQL | запит звіряє з базою компілятор (RS34) |
| xUnit, NSubstitute, AutoFixture | вбудовані `#[test]` | підставки й дані — руками, `RT*` |
| Roslyn, `.editorconfig` | clippy і rustfmt | розділ 5 |

## 2. Структура за зрізами

```text
src/Services/@@Project@@.<Name>/
  Cargo.toml  Cargo.lock  build.rs  rust-toolchain.toml  rustfmt.toml  clippy.toml  deny.toml  Dockerfile
  migrations/  .sqlx/         # .sqlx — знімок запитів, щоб збирати без бази
  src/
    main.rs                   # як Program.cs: режим --health-probe або запуск
    lib.rs                    # функція run: складає залежності й сервер
    config.rs  telemetry.rs  health.rs
    contracts.rs              # згенероване з .proto, єдине місце
    grpc_server.rs            # сервер gRPC і м'яка зупинка
    errors.rs                 # помилка → статус gRPC
    domain.rs  domain/        # order_import.rs, order_error.rs, price_provider.rs
    features/order_import.rs  # перелік модулів зрізу
    features/order_import/    # grpc_service.rs — вхід, start_reader.rs — перевірений початок, mapper.rs,
      order_importer.rs       #   order_importer.rs — обробник
      order_importer/tests.rs
    providers.rs  providers/  # теки за постачальником: реалізації PriceProvider
    data.rs  data/usage/      # usage_repository.rs — трейт, pg_usage_repository.rs
    testing/                  # підставки, лише для тестів
  tests/order_import.rs       # увесь сервіс через gRPC
```

- **RS1. Зріз — вертикальний** (A2): одна тека — одна дія, назва за предметом. Вхід тонкий: валідатор → обробник →
  мапер. Тек `services`, `models`, `utils` немає; у теці — до 10 файлів.
- **RS2. Назви.** Усередині теки сервісу все `snake_case`: тип `OrderImporter` — у `order_importer.rs`. Файл `mod.rs` не
  вживаємо: корінь зрізу — `order_import.rs` поруч із текою, так радить і книга Rust.
- **RS3. Залежності** (A1, A3): `features` → `domain`, `data`; `providers` і `data` → `domain`; `domain` — ні від кого;
  зріз не бачить іншого. Постачальника знає лише `lib.rs`, proto — вхід, валідатор, мапер. Усе в одному crate, тож це
  пильнує рев'ю.
- **RS4. Без окремих бібліотек.** Частини сервісу — модулі одного crate, доки він малий. Поділимо, коли виросте.

## 3. Правила

### Файли, типи, функції

- **RS5. Один тип — один файл** (S1), разом зі своїм `impl`. У Rust звично тримати кілька типів поруч; ми свідомо
  суворіші.
- **RS6. `use` на початку файлу** (S2): std, чужі, свої. Без `::*`, крім `use super::*` у тестах, без `pub use` і
  перейменувань `as`.
- **RS7. Найменша видимість** (S5): без позначки — приватне модулю, далі `pub(crate)`. `pub` — лише `run` і те, що треба
  для `tests/`: вони бачать crate ззовні.
- **RS8. Модель** (S6) — `struct` з іменованими полями. Номер — в обгортці `struct CustomerId(Uuid)`, тоді різні номери
  не сплутати.
- **RS9. Стани — `enum`, а не прапорці й рядки** (S8). Гілку `_ =>` для своїх переліків не пишемо: новий варіант має
  зламати збірку. Нульовий варіант потрібен лише в `.proto`; мапер робить із нього `None` або помилку.
- **RS10. Порядок у файлі** (S27): `use`, константи, `struct`, `impl` (`new`, `pub(crate)`, приватні), `impl` трейтів,
  решта функцій.
- **RS11. Розмір** (S11, S12): функція — ціль 20–25 рядків, понад 30 заборонено; файл — ціль 150, понад 200 заборонено.
  Вкладеність — до двох рівнів. Ранній вихід: `let Some(line) = next else { return; };`.
- **RS12. Параметри** (S13): до трьох без `self`, прапорців `bool` немає, більше — `struct`. Виняток — `new` із
  залежностями, до п'яти.
- **RS13. Або змінює, або відповідає** (S15). `&mut` у параметрі каже, що аргумент змінять; віддавати результат через
  нього не можна.
- **RS14. Без функцій у функціях** (S32). Блок `async move { … }` чи замикання (лямбда) на кілька рядків — окрема
  функція з назвою.
- **RS15. Назви** (C1): дієслово, як у .NET, але `snake_case`: `find_open_order`. Перетворення за звичаєм Rust: `as_` —
  даром, `to_` — копія, `into_` — забирає значення; мапери — функції `map_to_*`, а не `From`: видно, у що перетворюють.
  Доступ до поля — `currency()`, без `get_`. Трейт без `I`: `UsageRepository`, реалізація — `PgUsageRepository`.
- **RS16. Явні типи** (S16) — у локальній змінній, коли типу не видно праворуч:
  `let price: Money = provider.quote(…).await?;`. Праворуч `OrderImporter::new(…)`, літерал моделі чи пара з
  `mpsc::channel` — без повтору. У Rust зазвичай не пишуть і цього; нам так легше читати.
- **RS17. Одна дія в аргументі** (S22, S23). Ланцюжок `.iter().filter(…).map(…)` — в окрему змінну. `?` і `.await` дією
  не рахуються.
- **RS18. Без магічних значень** (S21): `const LINE_CAPACITY: usize = 32;` з причиною. Час — `Duration`, а не число.
- **RS19. Числа.** Без `as`: він мовчки обрізає. Розширити — `u64::from(count)`, звузити — `u32::try_from(value)?`.
- **RS20. Дрібне.** Рядки — `format!("{count} шт.")` (S20). Зайвої змінної перед поверненням немає (S24). Повторне `let`
  з тією ж назвою — лише для того самого значення в новому вигляді. S17, S18, S19 і S25 у Rust не мають сенсу або діють
  самі.
- **RS21. Нове в мові:** edition 2024; умови ланцюжком `if let Some(x) = a && x.is_ready()`; `if let` в умові гілки
  `match`; `assert_matches!`; `#[expect(…, reason = "…")]` замість `#[allow]`: зайвий виняток сам нагадає про себе.
  Нічого з nightly.

### Трейти, помилки, потоки, журнали, дані

- **RS22. Трейт — на межі** (S10, C15): зовнішній постачальник, репозиторій, годинник — де треба підміняти. Решта —
  звичайні типи. Залежність — `Arc<dyn PriceProvider>`: `Arc` — спільне володіння, `dyn` — вибір під час запуску. Async
  у такому трейті потребує `#[async_trait]`.
- **RS23. Помилки** (A8): один `enum` на предмет із `thiserror`, у статус gRPC його перекладає лише `errors.rs`; того,
  що ввела людина, в помилці немає. У робочому коді немає `unwrap`, `expect`, `panic!`, `todo!` і `items[0]`.
  `let _ = result;` ковтає помилку — заборонено.
- **RS24. Паніка** — поломка в коді. У журнал пише її власний `panic::set_hook`, лише місце: у тексті можуть бути дані
  людини. `panic = "abort"` не ставимо: чужа бібліотека має зірвати один запит, а не весь сервіс.
- **RS25. `unsafe` заборонено** у нашому коді. Час життя (`'a` — доки діє позичене) пишемо, лише коли без нього не
  збирається; у моделях поля власні. `clone()` — для `Arc` і малих моделей; великі дані передаємо далі, а не копіюємо.
- **RS26. Скасування** (S14). На боці сервера обрив клієнта в потоці запитів схожий на звичайний кінець, тож стежимо за
  каналом відповідей: `responses.closed()`. Людина закрила застосунок — канал закривається, `send` повертає помилку, і
  це звичайний кінець. Функція може обірватися на кожному `.await`, тож нерозривний запис — одна транзакція. Зупинка
  сервісу — `CancellationToken` і `TaskTracker`, до 30 с.
- **RS27. Важке — поза tokio.** Кілька потоків tokio обслуговують усіх. Довга робота процесора — окремий `std::thread`
  (так радить tokio), а результат вертається каналом `oneshot`; коротка — `spawn_blocking`. Водночас — не більше, ніж
  дозволяє `Semaphore`.
- **RS28. Стримування.** Канали лише з межею. Повний канал зупиняє читання з gRPC, і відправник чекає. Замок через
  `.await` не тримаємо.
- **RS29. Строки.** Зовнішній виклик — у `tokio::time::timeout`. Потокові — своя межа тиші: `Server::timeout` діє лише
  до початку відповіді.
- **RS30. Коментарі** (S29–S31): українською, лише «чому». `///` — на трейтах, моделях домену й переліках. Без мертвого
  коду й `TODO`.
- **RS31. Журнал без особистого**: `tracing`, поля окремо. `#[instrument]` — лише зі `skip_all`: без нього він пише всі
  аргументи. Введене людиною — у своєму типі, чий `Debug` показує лише довжину; для proto з таким текстом —
  `skip_debug` у `build.rs`.
- **RS32. Конфігурація**: `@@PREFIX@@_*`, `PORT`, `HEALTH_PORT` читає `config.rs` раз на старті; бракує — не стартуємо.
  Секрет — `SecretString`.
- **RS33. Час і номери** (C19): `SystemTime::now`, `Instant::now`, `Uuid::new_v4` — лише в реалізації годинника й
  генератора. Виняток — `tokio::time::Instant`: у тестах його час зупиняють, тож для тривалості годинник не потрібен.
- **RS34. База** (A4): sqlx, власна схема сервісу. `query!` звіряє SQL зі схемою під час збірки. Міграції типово
  застосовує сам сервіс на старті через `sqlx::migrate!`, тож його роль у базі — власник схеми; інший спосіб називає
  доповнення проєкту (A14).
- **RS35. Залежності.** Нова — з причиною й ліцензією у звіті. Версію молодшу за три дні Cargo сам не бере
  (`global-min-publish-age = "3 days"`).
- **RS36. Розмітка.** Переноси робить rustfmt, рядок — 120 знаків (звичних 100 нам мало). Порожні рядки ділять тіло
  функції на ділянки за змістом (S26, S28); файл закінчується порожнім рядком (S4).

### Тести

- **RT1. Що** (T0): обробники, валідатори, репозиторії, реалізації трейтів на записаних даних. Мапери — разом із ними.
- **RT2. Де** (T1). `order_importer/tests.rs` поруч із кодом: так видно внутрішнє. Увесь сервіс — у `tests/` самого
  сервісу, а не репозиторію.
- **RT3. Підставки** (T2) пишемо руками: `FakePriceProvider` у `src/testing/` під `#[cfg(test)]`. Дані дають функції
  `create_order()`.
- **RT4. Назва** (T3): `import_adds_lines_when_stream_ends`, сценарій українською — `///`. Підготовка, дія й перевірка —
  три абзаци (T4); `unwrap` можна.
- **RT5. База справжня** (T5): `#[sqlx::test]` дає кожному тесту свою. Пропустити тест під час прогону Rust не вміє: без
  адреси він падає. Базу дає скрипт воріт через `DATABASE_URL`, чергу — через `@@PREFIX@@_TEST_RABBITMQ`.
- **RT6. Час** (T6): `#[tokio::test(start_paused = true)]`, без справжнього чекання. Правила `RS*` діють і тут (T7).

## 4. Приклади

| Погано | Добре |
| --- | --- |
| `let line = next.unwrap();` | `let Some(line) = next else { return; };` |
| `tracing::info!("клієнт {name}");` | `tracing::info!(line_count, "замовлення прийнято");` |
| `let boxes = (items / 12) as u32;` | `let boxes: u32 = u32::try_from(items / BOX_SIZE)?;` |
| `catalog.rebuild(&items)` в async-функції: стоять усі | `thread::Builder::new().spawn(move \|\| job.run(writer))` |
| `mpsc::unbounded_channel()` | `mpsc::channel(LINE_CAPACITY)` |

Зріз цілком: клієнт шле потік рядків замовлення, сервіс відповідає цінами. `Send + Sync` означає «можна передавати між
потоками». Після початку відповіді помилка вже не статус, а останнє повідомлення потоку.

```rust
// domain/price_provider.rs
/// Дає ціни на рядки одного замовлення.
#[async_trait]
pub trait PriceProvider: Send + Sync {
    /// Вертається, коли віддано все. Закритий канал — клієнт пішов, це не помилка.
    async fn quote(&self, order: OrderImport, streams: OrderStreams) -> Result<(), OrderError>;
}

// features/order_import/order_importer.rs
    /// Не записалося — клієнтові це не заважає, але в журналі лишається помилка з кількістю.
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
/// Місць немає — відповідь одразу, а не черга.
#[tokio::test]
async fn import_reports_busy_when_no_slot() {
    let setup: Setup = create_setup(0, WORKING);

    let contents: Vec<Content> = run(&setup, iter(create_lines())).await;

    assert_eq!(contents.last().cloned(), create_failure(ImportFailureReason::Busy));
    assert_eq!(contents.len(), 1);
}
```

## 5. Інструменти й ворота

Версію Rust закріплює `rust-toolchain.toml`. Рівні правил — `[lints]` у `Cargo.toml`, межі — `clippy.toml`.

| Що ловить машина | Чим |
| --- | --- |
| RS2, RS6, RS9 | `mod_module_files`, `wildcard_imports`, `pub_use`, `wildcard_enum_match_arm` |
| RS7, RS25, лише англійські назви | `unreachable_pub`, `unsafe_code = "forbid"`, `non_ascii_idents` (сам компілятор) |
| RS11 | `too_many_lines` = 30 без порожніх рядків і коментарів; `excessive_nesting` = 4 (рахує `impl` і функцію) |
| RS12 | `too_many_arguments` = 4 разом із `self`; `fn_params_excessive_bools` = 0 |
| RS19, RS20 | `as_conversions`, `let_and_return`, `shadow_unrelated` |
| RS23 | `unwrap_used`, `expect_used`, `panic`, `todo`, `indexing_slicing`, `let_underscore_must_use` |
| RS28, RS31 | `await_holding_lock`; `print_stdout`, `dbg_macro` |
| RS28, RS33 | `disallowed_methods`: `unbounded_channel`, `SystemTime::now`, `Instant::now`, `Uuid::new_v4` |
| винятки з правил | `allow_attributes_without_reason`; решта — групи clippy `all` і `pedantic` |
| RS35 | `cargo deny`: ліцензії (GPL не пройде), джерела; вразливості — коли людина дозволить качати їхню базу |

Те, що RS23 забороняє, у тестах дозволяють `allow-*-in-tests`.

**Лише рев'ю:** RS3, RS5, RS10, RS13–RS18, RS22, RS26, RS27, `skip_all` у RS31, довжина файлу, четвертий параметр
функції без `self`, третій рівень вкладеності поза `impl`, порожні рядки, мова коментарів. Групи `use` rustfmt на
стабільній версії теж не впорядковує. Згенерований код — під одним `#[allow(…, reason = "…")]` у `contracts.rs`.

Ворота — `sh tools/rust-gates.sh`: rustfmt, clippy, тести, а де є — `cargo deny` і знімок запитів. Скрипт — заготовка:
проєкт дописує в нього свої бази. Попередження стають помилками через `[lints]`, а не через змінну середовища: та
зачепила б і чужий код. З тієї ж причини clippy йде з `--no-deps`. Не запущене не називається зеленим.

## 6. Місце в репозиторії

Сервіс лежить поруч з іншими; у файлі рішення .NET його немає. Контракт — спільний `.proto`, один на всіх. `build.rs`
під час збірки читає його через `tonic-prost-build` і кладе код у теку `target/`, не в git; `contracts.rs` підключає
його рядком `tonic::include_proto!("@@prefix@@.orders.v1")`. `protoc` не потрібен: `.proto` розбирає `protox`. У тій
самій зміні — збірка образу в пайплайні й `target/` у `.gitignore`.

З іншими сервісами збігаються: службові заголовки, статуси помилок, gRPC на `PORT`, `/health` на `HEALTH_PORT`, OTLP,
Trace ID у журналі. Бібліотек .NET тут не підключити, тож це малі власні модулі.

## 7. Звідки взято

Прочитано 2026-12-29. Чинні версії — у `Cargo.lock` сервісу, тут — лише звідки взято правила.

- **Мова**, edition 2024: [Edition Guide](https://doc.rust-lang.org/edition-guide/rust-2024/index.html),
  [назви](https://rust-lang.github.io/api-guidelines/naming.html),
  [тести](https://doc.rust-lang.org/book/ch11-03-test-organization.html),
  [`expect`](https://doc.rust-lang.org/reference/attributes/diagnostics.html),
  [модулі](https://doc.rust-lang.org/book/ch07-05-separating-modules-into-different-files.html).
- **Випуски Rust:** [1.88 — умови ланцюжком](https://blog.rust-lang.org/2025/06/26/Rust-1.88.0/),
  [1.95 — `match`](https://blog.rust-lang.org/2026/04/16/Rust-1.95.0/),
  [1.96 — `assert_matches!`](https://blog.rust-lang.org/2026/05/28/Rust-1.96.0/),
  [1.97 — попередження](https://blog.rust-lang.org/2026/07/09/Rust-1.97.0/),
  [1.100 — затримка версій](https://blog.rust-lang.org/2026/11/12/Rust-1.100.0/),
  [1.101](https://blog.rust-lang.org/2026/12/24/Rust-1.101.0/).
- **clippy, rustfmt, rustup:** [перелік](https://rust-lang.github.io/rust-clippy/stable/index.html),
  [межі](https://doc.rust-lang.org/clippy/lint_configuration.html),
  [rustfmt](https://github.com/rust-lang/rustfmt/blob/HEAD/Configurations.md),
  [toolchain](https://rust-lang.github.io/rustup/overrides.html).
- **tokio** 1.55: [важка робота](https://docs.rs/tokio/latest/tokio/task/fn.spawn_blocking.html),
  [час у тестах](https://docs.rs/tokio/latest/tokio/time/fn.pause.html),
  [зупинка](https://docs.rs/tokio-util/latest/tokio_util/task/task_tracker/struct.TaskTracker.html).
- **tonic, prost** 0.14 (наступна версія tonic буде несумісною): [стан](https://github.com/grpc/grpc-rust),
  [сервер](https://docs.rs/tonic/latest/tonic/transport/server/struct.Server.html),
  [потоки](https://github.com/hyperium/tonic/blob/master/examples/src/streaming/server.rs),
  [збірка](https://docs.rs/tonic-prost-build/latest/tonic_prost_build/),
  [protox](https://docs.rs/protox/latest/protox/).
- **sqlx** 0.9: [`query!`](https://docs.rs/sqlx/latest/sqlx/macro.query.html),
  [тести](https://docs.rs/sqlx/latest/sqlx/attr.test.html),
  [знімок](https://github.com/launchbadge/sqlx/blob/main/sqlx-cli/README.md).
- **tracing** 0.1, **opentelemetry** 0.33 (журнали й метрики стабільні, трейси — бета):
  [`instrument`](https://docs.rs/tracing/latest/tracing/attr.instrument.html),
  [стан](https://github.com/open-telemetry/opentelemetry-rust).
- [thiserror](https://docs.rs/thiserror/latest/thiserror/) 2, [secrecy](https://crates.io/crates/secrecy) 0.10,
  [async-trait](https://docs.rs/async-trait/latest/async_trait/) 0.1,
  [cargo-deny](https://embarkstudios.github.io/cargo-deny/checks/index.html) 0.22.
