---
name: @@prefix@@-add-grpc-contract
description: Recipe for gRPC contracts between @@Project@@ services — add or change a .proto in src/Protos/{Module} (versioned package, compatible changes, one service per slice), implement it as GrpcService.cs in the owning service, connect a client in the gateway or another service (AddGrpcClient, address options, deadline, retries, idempotency), map proto ↔ domain in the slice mapper and add the call direction to table A13. gRPC is for requests and actions; something that already happened is an event (A16). Use whenever a task adds or changes a call between services or between the gateway and a service.
argument-hint: "Owning service, slice and RPC, e.g. 'Orders: Purchases.GetOrder for the gateway'"
user-invocable: true
---

Managed Harness file. First read the supplement `docs/engineering/local/skill-add-grpc-contract.md`, if present; it wins
on conflict.

# Add or change a gRPC contract

The recipe is for a call between services: read, compute, execute. Something already happened: that is an event, not an
RPC (A16).

## Input

```text
$ARGUMENTS
```

Read A1–A3, A8–A10, A13 and `PB*` in `docs/engineering/services.md`, its supplement in `local/` and the existing
`.proto` of the owner service (`src/Protos/{Module}/`). A contract is a shared boundary: **two units never write one
`.proto` in parallel**; the contract is written by the first unit, clients and server after it builds.

Below `{Module}` is the owner service, `{module}` its name in lower case, `{Library}` the library, `{Slice}` the slice.
In a service without libraries the slices sit in the host itself.

## 0. Whether to start

Stop and ask the coordinator (who asks the user) if:

- the change is incompatible: removing or renaming a field, changing type, number or meaning is a new package version
  `v2` and a decision;
- a service starts calling another for the first time (a new arrow, even without a cycle), or a service wants to access
  another's schema directly;
- it is unclear which service the data belongs to.

## 1. `.proto`

File `src/Protos/{Module}/{slice}.proto`: **one `service` per slice**, RPCs are the slice's use cases:

```proto
syntax = "proto3";

package @@prefix@@.orders.v1;

option csharp_namespace = "@@Project@@.Orders.Contracts.V1";

// Customer orders: reads.
service Purchases {
  rpc GetOrder (GetOrderRequest) returns (GetOrderReply);
}

message GetOrderRequest {
  int64 order_id = 1;
}

message GetOrderReply {
  // The number the customer sees.
  string number = 1;
  // Amount in minimal units of the currency in `currency`.
  int64 total_minor = 2;
  string currency = 3;
}
```

- Names, enums, field numbers: `PB2`–`PB6`. The `service` name does not match the slice folder or library where it is
  implemented: the namespace would shadow the generated class. Exact quantities are not `double`/`float` (A3).
- The ids of the person and of the data owner are not put in the request: metadata carries them (`ICallContext`, A13).
  Identifiers
  of other objects are `string` (GUID) or `int64`.
- A write that the client may repeat carries `idempotency_key` (`string`).

There is no separate contracts project: every consumer compiles the file itself through `Grpc.Tools`. Owner service:

```xml
<Protobuf Include="..\..\Protos\{Module}\{slice}.proto" ProtoRoot="..\..\Protos\{Module}"
          OutputDir="$(Protobuf_OutputPath){Module}" Link="Features\{Slice}\{slice}.proto" GrpcServices="Both" />
```

- `ProtoRoot` is the module folder: imports between module files are by short name (`import "common.proto";`).
- `OutputDir` is by module: same-named files of different modules would otherwise collide.
- `Link` is the slice folder with `GrpcService.cs` (in a consumer, the client folder).
- A file without `service`: `GrpcServices="None"`; an imported file is included too.
- A test project does not include `.proto`: it takes stubs from the service assembly (same types from two assemblies is
  CS0433). If tests need a stub server of another service, its file is also `Both` in the consumer service.
- If another service takes the file, it must get into the consumer image build context (`Dockerfile`).

Build the owner service: `dotnet build src/Services/@@Project@@.{Module}`.

## 2. Server

`src/Services/@@Project@@.{Module}.{Library}/Features/{Slice}/GrpcService.cs` inherits `{Service}.{Service}Base`:

- thin: validator (`ValidateAndThrowAsync`, A9) → slice service → `Mapper.cs`; no `try-catch` (A8);
- takes the data owner from `ICallContext`, and the service itself checks that the object belongs to them (A13);
- registration: the slice's `Registrations.cs` and `Map{Library}()`, not `Program.cs` (A2).

## 3. Mapping

- In a service `proto.MapToModel()` and `model.MapToProto()`; in the gateway `request.MapToProto()` and
  `reply.MapToResponse()`.
- A mapper without logic (A3): rounding and checks go to a builder or validator, `oneof` to a separate class. Shared
  conversions of exact quantities live in `SharedKernel`, not a copy in every slice.

## 4. Client, in the gateway or another service

1. A consumer compiles only the `.proto` it calls (`Client`), and their imports (`None`); it never references the
   service project (A1).
2. A new arrow approved by the user: a row in "Call direction" (`docs/engineering/local/services.md`) in the same
   change.
3. Options `{Module}ClientOptions` (`Url`, `Deadline`), value from `@@PREFIX@@_{MODULE}_GRPC_URL` (A10). A new variable
   goes to the environment example file and deployment configuration right there; if they are outside your unit, into
   "Questions" of the report.
4. Registration: in the `Registrations.cs` of the calling slice:

   ```csharp
   services.AddGrpcClient<Purchases.PurchasesClient>((provider, options) =>
       options.Address = provider.GetRequiredService<IOptions<OrdersClientOptions>>().Value.Url);
   ```

   A client needed by several slices is registered once by an `Add{Module}Client()` extension in the shared folder.
   The context interceptor from `SharedKernel` is added to every client.
5. **A deadline on every call**: `deadline: timeProvider.GetUtcNow().UtcDateTime + options.Deadline` (A6). Retry only
   for idempotent reads; a write only with `idempotency_key`. There are no transactions between services (A4).
6. Tracing travels in metadata by itself (A15): do not write your own interceptors, do not put personal data in spans.
7. `RpcException` is not caught in a gateway controller: the middleware converts it (A8).

## 5. Tests

- Server: the slice's `GrpcService` (validator, mapping, `ErrorCode` in the status) and the validator.
- Client: a consumer with a `{Service}Client` stub (deadline passed, error converted).
- Mapper: round trip for exact quantities and enums.

## 6. After the contract

- If the change touches the gateway REST, next the gateway and OpenAPI document, then the frontend client, in this
  order.
- In the report: `.proto` name, RPC, numbers of new fields, new A13 arrow (or "none"), new environment variables.
