---
name: @@prefix@@-add-entity
description: Recipe for persistence changes in one @@Project@@ service — adding or changing an EF Core entity, field, relation or enum inside a service or its library (Domain record, Data entity, configuration, DbContext in its own schema, mapper, repository, migration, personal data erasure, tests, schema table A4). PostgreSQL only; MongoDB documents are not covered. Use whenever a task touches the database schema of a service.
argument-hint: "Service (library) and entity or field to add/change, e.g. 'Orders.Checkout: Order.Note'"
user-invocable: true
---

Керований файл Harness. Спершу прочитай `docs/engineering/local/skill-add-entity.md`, якщо є: за суперечності діє воно.

# Додати або змінити сутність у сервісі

## Вхід

```text
$ARGUMENTS
```

Прочитай A1, A3, A4, A10 у `docs/engineering/services.md` і `architecture.md`, їхні доповнення в `local/`, а також файли
сусідніх сутностей і конфігурацій тієї самої області **того самого сервісу**.

Нижче `{Module}` — сервіс, `{Library}` — його бібліотека, `{library}` — назва її схеми (нижній регістр), `{Area}` —
предмет усередині. Корінь — `src/Services/@@Project@@.{Module}.{Library}/`. Сервіс без бібліотек: корінь — сам хост
`src/Services/@@Project@@.{Module}/`, схема й контекст — `{module}`, `{Module}DbContext`.

Сутність належить рівно одній бібліотеці одного сервісу. Не знаєш, кому, або дані потрібні двом — зупинись і запитай
оркестратора: це рішення про межу.

## Без FK між схемами (A4)

- Зовнішній ключ — лише на таблицю **своєї** схеми. Посилання на чужий об'єкт (`{Other}Id`) — звичайна колонка без
  `HasOne`/`HasForeignKey` і без навігації; індекс під вибірку — можна.
- Чи існує чужий об'єкт і чи належить він власникові з контексту виклику, перевіряє сервіс через gRPC до власника
  (скіл `@@prefix@@-add-grpc-contract`) або довіряє `ICallContext` (A13), а не БД.

## 0. Чи має це поле тут бути

Для кожного нового поля дай відповідь: хто в житті його вводить або бачить? Немає відповіді, а в проєкті діє A5 —
зупинись і запитай.

## 1. Domain/ — доменна модель

`Domain/{Area}/{Name}.cs`:

```csharp
namespace @@Project@@.Orders.Checkout.Domain.Orders;

/// <summary>Замовлення клієнта.</summary>
public sealed record class Order
{
    public required int Id { get; init; }
    public required Guid ClientId { get; init; }
    public required string Number { get; init; }
    public int? StoreId { get; init; }
    public required DateTime CreatedAt { get; init; }
    public required OrderStatus Status { get; init; }
}
```

Енами — у `Domain/{Area}/{Name}Enums/{EnumName}.cs`, з `None = 0` і явними номерами (S8). Межі діапазонів —
`public const` у записі (A4).

## 2. Data/ — сутність, конфігурація, мапер

Усе про один предмет лежить разом у `Data/{Area}/` (A2).

- **`{Name}Entity.cs`** — `internal sealed class`, `{ get; set; }`, навігації nullable (S7), колекції `= [];`, без
  порожніх рядків між властивостями (S28). XML-коментар — де семантика неочевидна (S30); для чужого ідентифікатора —
  чий він: `/// <summary>Клієнт із сервісу Clients; FK немає (A4).</summary>`.
- **`{Name}Configuration.cs`** — `internal sealed class … : IEntityTypeConfiguration<{Name}Entity>`, блоки в порядку A4:
  `ToTable("{Names}", SchemaName.{Library}, …)` із check-обмеженнями; ключ; властивості (`HasMaxLength` для рядків,
  `decimal` з явною точністю, унікальні індекси для кодів, індекси під типові запити); зв'язки всередині схеми з явним
  `OnDelete`.
- **`{Area}Mapper.cs`** — `internal static class`, `MapToModel()` / `MapToEntity()`, без логіки (A3). Мапінг proto ↔
  домен — не тут, а в мапері зрізу.

## 3. DbContext і схема

- `DbSet` — у `Data/{Library}DbContext.cs`, у групу своєї області.
- `HasDefaultSchema(SchemaName.{Library})`, константа `SchemaName` і таблиця міграцій у своїй схемі
  (`MigrationsHistoryTable("__EFMigrationsHistory", SchemaName.{Library})`) уже є; бібліотека нова — створи.

## 4. Репозиторій і читання

- Метод у `I{Area}Repository` (`public`) і `{Area}Repository` (`internal`): приймає й повертає доменні моделі,
  `CancellationToken`, `ValueTask`, до 3 параметрів (S13, S14); контекст — з `IDbContextFactory`; зміна й видалення —
  `ExecuteUpdateAsync` / `ExecuteDeleteAsync`; кожна вибірка — з явним `OrderBy` (A6). Нова область — новий
  репозиторій і рядок у `Data/Registrations.cs`.
- Читання, після якого нічого не змінюють, — запит `{Subject}Query.cs` у зрізі (Dapper) або в репозиторії, якщо проєкт
  обрав EF для читання (A4). Поле перейменовано чи прибрано — `Grep` за назвою колонки в SQL.

## 5. Збірка, схема і міграція

```bash
dotnet build src/Services/@@Project@@.{Module}
dotnet ef dbcontext script --project src/Services/@@Project@@.{Module}.{Library} \
  --startup-project src/Services/@@Project@@.{Module} --context {Library}DbContext \
  -o <тимчасова тека>/{library}-schema.sql
```

Переглянь SQL: усі таблиці у своїй схемі, типи, nullable, FK лише всередині схеми, індекси, check.

Міграцію створюй лише якщо задача про це просить:

```bash
dotnet ef migrations add <ЗмістовнаНазва> --project src/Services/@@Project@@.{Module}.{Library} \
  --startup-project src/Services/@@Project@@.{Module} --context {Library}DbContext \
  --output-dir Data/Migrations
```

- Рядок підключення дає `DesignTimeDbContextFactory` (A10); змінних середовища не змінюй.
- Міграція не торкається чужих схем і сумісна з попередньою версією коду — перевір у згенерованому файлі.
- Нова бібліотека з міграціями — додай її туди, де проєкт збирає міграції для випуску (A14).
- `dotnet ef database update` — ніколи без прямого прохання; міграції на справжніх даних — лише за словом людини.

## 6. Тести

`tests/@@Project@@.{Module}.Tests`, на справжньому PostgreSQL (T5): запис → читання → мапінг збігається; для
нетривіальної вибірки (фільтр, сортування, ключ власника) — окремий тест; для запиту Dapper — тест завжди.

## 7. Дані людини

Таблиця має номер людини чи інші її дані — додай її у стирач бібліотеки (A4) і в тест стирання: після події про
видалення акаунта рядків людини не лишається.

## 8. Документація

Нова таблиця — рядок у «Схеми й таблиці» (`docs/engineering/local/services.md`) у тій самій зміні. Доменні документи в
`docs/` — опис сутностей і зв'язків (A12).
