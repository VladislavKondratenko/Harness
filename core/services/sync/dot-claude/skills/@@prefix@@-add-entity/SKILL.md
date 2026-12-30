---
name: @@prefix@@-add-entity
description: Recipe for persistence changes in one @@Project@@ service — adding or changing an EF Core entity, field, relation or enum inside a service or its library (Domain record, Data entity, configuration, DbContext in its own schema, mapper, repository, migration, personal data erasure, tests, schema table A4). PostgreSQL only; MongoDB documents are not covered. Use whenever a task touches the database schema of a service.
argument-hint: "Service (library) and entity or field to add/change, e.g. 'Orders.Checkout: Order.Note'"
user-invocable: true
---

Managed Harness file. First read the supplement `docs/engineering/local/skill-add-entity.md`, if present; it wins on
conflict.

# Add or change an entity in a service

## Input

```text
$ARGUMENTS
```

Read A1, A3, A4, A10 in `docs/engineering/services.md` and `architecture.md`, their supplements in `local/`, and the
files of neighbouring entities and configurations of the same area **of the same service**.

Below `{Module}` is the service, `{Library}` its library, `{library}` its schema name (lower case), `{Area}` the subject
inside. The root is `src/Services/@@Project@@.{Module}.{Library}/`. A service without libraries: the root is the host
itself `src/Services/@@Project@@.{Module}/`, schema and context are `{module}`, `{Module}DbContext`.

An entity belongs to exactly one library of one service. If you do not know which, or two need the data, stop and ask
the coordinator: this is a decision about a boundary.

## No FK between schemas (A4)

- A foreign key only to a table of **your own** schema. A reference to another's object (`{Other}Id`) is an ordinary
  column without `HasOne`/`HasForeignKey` and without navigation; an index for selection is allowed.
- Whether another's object exists and belongs to the owner from the call context is checked by the service through gRPC
  to the owner (skill `@@prefix@@-add-grpc-contract`) or by trusting `ICallContext` (A13), not by the DB.

## 0. Should this field be here

For every new field answer: who in real life enters or sees it? No answer and A5 applies in the project: stop and ask.

## 1. Domain/: domain model

`Domain/{Area}/{Name}.cs`:

```csharp
namespace @@Project@@.Orders.Checkout.Domain.Orders;

/// <summary>A customer's order.</summary>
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

Enums go to `Domain/{Area}/{Name}Enums/{EnumName}.cs`, with `None = 0` and explicit numbers (S8). Range limits are
`public const` in the record (A4).

## 2. Data/: entity, configuration, mapper

Everything about one subject lives together in `Data/{Area}/` (A2).

- **`{Name}Entity.cs`**: `internal sealed class`, `{ get; set; }`, navigations nullable (S7), collections `= [];`,
  no blank lines between properties (S28). An XML comment where the semantics are not obvious (S30); for another's
  identifier, whose it is: `/// <summary>Client from the Clients service; no FK (A4).</summary>`.
- **`{Name}Configuration.cs`**: `internal sealed class … : IEntityTypeConfiguration<{Name}Entity>`, blocks in the A4
  order: `ToTable("{Names}", SchemaName.{Library}, …)` with check constraints; key; properties (`HasMaxLength` for
  strings, `decimal` with explicit precision, unique indexes for codes, indexes for typical queries); relationships
  within the schema with explicit `OnDelete`.
- **`{Area}Mapper.cs`**: `internal static class`, `MapToModel()` / `MapToEntity()`, no logic (A3). Mapping proto ↔
  domain is not here but in the slice mapper.

## 3. DbContext and schema

- `DbSet` goes into `Data/{Library}DbContext.cs`, into its area's group.
- `HasDefaultSchema(SchemaName.{Library})`, the `SchemaName` constant and the migrations table in your own schema
  (`MigrationsHistoryTable("__EFMigrationsHistory", SchemaName.{Library})`) already exist; if the library is new, create
  them.

## 4. Repository and reads

- A method in `I{Area}Repository` (`public`) and `{Area}Repository` (`internal`): accepts and returns domain models,
  `CancellationToken`, `ValueTask`, up to 3 parameters (S13, S14); context from `IDbContextFactory`; update and delete
  through `ExecuteUpdateAsync` / `ExecuteDeleteAsync`; every selection with an explicit `OrderBy` (A6). A new area means
  a new repository and a line in `Data/Registrations.cs`.
- A read after which nothing is changed is a `{Subject}Query.cs` query in the slice (Dapper), or in the repository if
  the project chose EF for reads (A4). A field renamed or removed: `Grep` the column name in SQL.

## 5. Build, schema and migration

```bash
dotnet build src/Services/@@Project@@.{Module}
dotnet ef dbcontext script --project src/Services/@@Project@@.{Module}.{Library} \
  --startup-project src/Services/@@Project@@.{Module} --context {Library}DbContext \
  -o <temp folder>/{library}-schema.sql
```

Review the SQL: all tables in your schema, types, nullable, FK only within the schema, indexes, check.

Create a migration only if the task asks for it:

```bash
dotnet ef migrations add <DescriptiveName> --project src/Services/@@Project@@.{Module}.{Library} \
  --startup-project src/Services/@@Project@@.{Module} --context {Library}DbContext \
  --output-dir Data/Migrations
```

- The connection string comes from `DesignTimeDbContextFactory` (A10); do not change environment variables.
- The migration touches no other schemas and is compatible with the previous version of the code: check in the generated
  file.
- A new library with migrations: add it where the project collects migrations for release (A14).
- `dotnet ef database update`: never without a direct request; migrations on real data only on the user's word.

## 6. Tests

`tests/@@Project@@.{Module}.Tests`, on real PostgreSQL (T5): write → read → mapping matches; a separate test for a
non-trivial selection (filter, sorting, owner key); for a Dapper query a test always.

## 7. A person's data

If a table holds a person's id or other data of theirs, add it to the library eraser (A4) and to the erasure test:
after the account deletion event no rows of the person remain.

## 8. Documentation

A new table means a row in "Schemas and tables" (`docs/engineering/local/services.md`) in the same change. Domain
documents in `docs/`: description of entities and relationships (A12).
