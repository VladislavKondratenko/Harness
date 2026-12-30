---
name: @@prefix@@-add-grpc-contract
description: Recipe for gRPC contracts between @@Project@@ services — add or change a .proto in src/Protos/{Module} (versioned package, compatible changes, one service per slice), implement it as GrpcService.cs in the owning service, connect a client in the gateway or another service (AddGrpcClient, address options, deadline, retries, idempotency), map proto ↔ domain in the slice mapper and add the call direction to table A13. gRPC is for requests and actions; something that already happened is an event (A16). Use whenever a task adds or changes a call between services or between the gateway and a service.
argument-hint: "Owning service, slice and RPC, e.g. 'Orders: Purchases.GetOrder for the gateway'"
user-invocable: true
---

Керований файл Harness. Спершу прочитай `docs/engineering/local/skill-add-grpc-contract.md`, якщо є: за суперечності діє
воно.

# Додати або змінити gRPC-контракт

Рецепт — для виклику між сервісами: прочитати, порахувати, виконати. Щось уже сталося — це подія, а не RPC (A16).

## Вхід

```text
$ARGUMENTS
```

Прочитай A1–A3, A8–A10, A13 і `PB*` у `docs/engineering/services.md`, її доповнення в `local/` і наявні `.proto`
сервісу-власника (`src/Protos/{Module}/`). Контракт — спільна межа: **дві одиниці ніколи не пишуть один `.proto`
паралельно**; контракт пишеться першою одиницею, клієнти й сервер — після його збірки.

Нижче `{Module}` — сервіс-власник, `{module}` — його назва в нижньому регістрі, `{Library}` — бібліотека, `{Slice}` —
зріз. У сервісі без бібліотек зрізи лежать у самому хості.

## 0. Чи можна починати

Зупинись і запитай оркестратора (а він — людину), якщо:

- зміна несумісна: видалити чи перейменувати поле, змінити тип, номер чи зміст — це нова версія пакета `v2` і рішення;
- сервіс уперше починає викликати інший (нова стрілка, навіть без циклу), або сервіс хоче звертатися до чужої схеми напряму;
- незрозуміло, якому сервісу належать дані.

## 1. `.proto`

Файл `src/Protos/{Module}/{slice}.proto` — **один `service` на зріз**, RPC — use-case зрізу:

```proto
syntax = "proto3";

package @@prefix@@.orders.v1;

option csharp_namespace = "@@Project@@.Orders.Contracts.V1";

// Замовлення клієнта: читання.
service Purchases {
  rpc GetOrder (GetOrderRequest) returns (GetOrderReply);
}

message GetOrderRequest {
  int64 order_id = 1;
}

message GetOrderReply {
  // Номер, який бачить клієнт.
  string number = 1;
  // Сума в мінімальних одиницях валюти currency.
  int64 total_minor = 2;
  string currency = 3;
}
```

- Назви, переліки, номери полів — `PB2`–`PB6`. Назва `service` не збігається з текою зрізу чи бібліотекою, де він
  реалізований: простір імен заступив би згенерований клас. Точні величини — не `double`/`float` (A3).
- Номер людини й власника даних у запит не кладеться: його несуть метадані (`ICallContext`, A13). Ідентифікатори чужих
  об'єктів — `string` (GUID) чи `int64`.
- Запис, який клієнт може повторити, несе `idempotency_key` (`string`).

Окремого проєкту контрактів немає: кожен споживач компілює файл сам через `Grpc.Tools`. Сервіс-власник:

```xml
<Protobuf Include="..\..\Protos\{Module}\{slice}.proto" ProtoRoot="..\..\Protos\{Module}"
          OutputDir="$(Protobuf_OutputPath){Module}" Link="Features\{Slice}\{slice}.proto" GrpcServices="Both" />
```

- `ProtoRoot` — тека модуля: імпорти між файлами модуля — за коротким ім'ям (`import "common.proto";`).
- `OutputDir` — за модулем: однойменні файли різних модулів інакше зіткнуться.
- `Link` — тека зрізу з `GrpcService.cs` (у споживача — тека клієнта).
- Файл без `service` — `GrpcServices="None"`; імпортований файл теж підключається.
- Тестовий проєкт `.proto` не підключає: заглушки бере зі збірки сервісу (ті самі типи з двох збірок — CS0433).
  Тестам потрібен підставний сервер чужого сервісу — його файл у сервісі-споживачі теж `Both`.
- Файл бере інший сервіс — він має потрапити в контекст збірки образу споживача (`Dockerfile`).

Збери сервіс-власника: `dotnet build src/Services/@@Project@@.{Module}`.

## 2. Сервер

`src/Services/@@Project@@.{Module}.{Library}/Features/{Slice}/GrpcService.cs` наслідує `{Service}.{Service}Base`:

- тонкий: валідатор (`ValidateAndThrowAsync`, A9) → сервіс зрізу → `Mapper.cs`; без `try-catch` (A8);
- власника даних бере з `ICallContext`, і сервіс сам перевіряє, що об'єкт йому належить (A13);
- реєстрація — `Registrations.cs` зрізу й `Map{Library}()`, а не `Program.cs` (A2).

## 3. Мапінг

- У сервісі — `proto.MapToModel()` і `model.MapToProto()`; у шлюзі — `request.MapToProto()` і `reply.MapToResponse()`.
- Мапер без логіки (A3): округлення й перевірки — у будівнику чи валідаторі, `oneof` — в окремому класі. Спільні
  перетворення точних величин — у `SharedKernel`, а не копія в кожному зрізі.

## 4. Клієнт — у шлюзі чи іншому сервісі

1. Споживач компілює лише `.proto`, які викликає (`Client`), і їхні імпорти (`None`); на проєкт сервісу не посилається
   ніколи (A1).
2. Нова стрілка, погоджена людиною, — рядок у «Напрям викликів» (`docs/engineering/local/services.md`) у тій самій зміні.
3. Опції `{Module}ClientOptions` (`Url`, `Deadline`), значення — з `@@PREFIX@@_{MODULE}_GRPC_URL` (A10). Нова змінна — у
   файл прикладу середовища й конфігурацію розгортання тут же; вони поза твоєю одиницею — у «Questions» звіту.
4. Реєстрація — у `Registrations.cs` зрізу, що викликає:

   ```csharp
   services.AddGrpcClient<Purchases.PurchasesClient>((provider, options) =>
       options.Address = provider.GetRequiredService<IOptions<OrdersClientOptions>>().Value.Url);
   ```

   Клієнт, потрібний кільком зрізам, реєструється один раз розширенням `Add{Module}Client()` у спільній теці. До кожного
   клієнта додається перехоплювач контексту з `SharedKernel`.
5. **Дедлайн на кожен виклик**: `deadline: timeProvider.GetUtcNow().UtcDateTime + options.Deadline` (A6). Повтор — лише
   для ідемпотентних читань; запис — лише з `idempotency_key`. Транзакцій між сервісами немає (A4).
6. Трасування йде в метаданих саме (A15): власних перехоплювачів не пиши, особистих даних у спани не клади.
7. `RpcException` у контролері шлюзу не ловиться — його перетворює middleware (A8).

## 5. Тести

- Сервер: `GrpcService` зрізу (валідатор, мапінг, `ErrorCode` у статусі) і валідатор.
- Клієнт: споживач із заглушкою `{Service}Client` (дедлайн передано, помилка перетворена).
- Мапер — «туди й назад» для точних величин і енамів.

## 6. Після контракту

- Зміна торкається REST шлюзу — далі шлюз і документ OpenAPI, потім клієнт фронтенда, у цьому порядку.
- У звіті — назва `.proto`, RPC, номери нових полів, нова стрілка A13 (або «none»), нові змінні середовища.
