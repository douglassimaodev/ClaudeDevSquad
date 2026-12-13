---
name: dotnet-mariadb-stack
description: Backend stack reference for the dev-squad backend agents - .NET (latest LTS, currently 10), ASP.NET Core layered modular monolith, EF Core with Oracle MySql.EntityFrameworkCore on MariaDB, ASP.NET Core Identity + JWT, FluentValidation, ProblemDetails errors, xUnit/NSubstitute/FluentAssertions, with reference code for every layer. Load before planning, implementing, reviewing or testing backend work. ProjectInfo/ overrides anything here.
---

# Backend stack: .NET + MariaDB

Defaults derived from a reference project (TradesApp). **If `ProjectInfo/conventions-backend.md` or `architecture.md` says otherwise, the project wins, and so does the project's existing code.** Detect real versions and commands yourself before relying on anything below: target framework and package versions from the `.csproj` files, the solution file for `dotnet build`/`dotnet test`, `launchSettings.json` for the run URL. No conventions file is required.

**Reference code** (read the one you need, when you need it):
- `references/backend-patterns.md` - controller, service, validator, repository, entity configuration, `AppUser`, exception handler, paging, `Program.cs` wiring. Juniors: read it when the task has no `Example to mirror` or is the first of its kind; existing project code always wins over it.
- `references/backend-tests.md` - unit test shape, integration test setup.
- The .NET <-> Angular wire rules (errors, paging, dates, enums, auth, CORS) are in the skill `dev-squad:dotnet-angular-integration`.

## Stack
- **.NET latest LTS** (currently .NET 10; an existing project keeps the target framework in its csproj - never upgrade or downgrade it without a task), ASP.NET Core controllers (`[ApiController]`), `Nullable` and `ImplicitUsings` enabled.
- **EF Core** (latest major matching the .NET LTS, e.g. EF Core 10 on .NET 10) with Oracle's **`MySql.EntityFrameworkCore`** (10.0.x for EF Core 10) against **MariaDB** (11.x). Registration is `options.UseMySQL(connectionString)` (capital `SQL`; no `ServerVersion` argument, unlike Pomelo's `UseMySql`). The provider officially targets MySQL, so **MariaDB compatibility must be verified, not assumed**: apply each migration to a scratch MariaDB database and exercise the feature (JSON columns, collations, GUID keys, concurrency tokens, date/time precision) before relying on it, and report any provider limitation to the senior. Keep all provider-specific code (`UseMySQL`, provider-specific column types) inside Infrastructure so the provider can be swapped (`Microting.EntityFrameworkCore.MySql` or `Pomelo.EntityFrameworkCore.MySql`, which use `UseMySql`) without touching other layers. An existing project already on another provider keeps it unless a task migrates it. Keep every `Microsoft.EntityFrameworkCore*` package on one major supported by the provider, pin exact versions (no wildcards), and check NuGet for the newest stable before choosing. A provider/EF major mismatch is a finding, not something to fix silently.
- **ASP.NET Core Identity** (`UserManager`) for users, password hashing, lockout, email-confirmation and reset tokens. JWT issuance and policy/role authorization sit on top of it. Never hand-roll hashing, credential storage or those tokens.
- **Identity tables are never modified.** Use the Identity user and role classes as they come (`IdentityUser<Guid>`, `IdentityRole<Guid>`): no subclass with extra properties, no extra columns, no renamed or altered `AspNet*` tables. Extra user data (display name, account status, preferences...) lives in the project's own `AppUser` table whose primary key **is the same Id** as the Identity user (1:1 shared key, FK to the Identity user). Business tables reference `AppUser`, not the Identity user.
- **FluentValidation** for all validation (validators registered with `AddValidatorsFromAssemblyContaining<>`; no `[Required]`-style DataAnnotations for business rules).
- **OpenAPI:** built-in `Microsoft.AspNetCore.OpenApi` with build-time generation (see *API contract*). Keep Swashbuckle only if the project already uses it; never add both.
- **Logging:** Serilog. **Errors:** RFC 9457 ProblemDetails (`AddProblemDetails()` + an `IExceptionHandler`).
- **Tests:** xUnit + NSubstitute + FluentAssertions. Keep the FluentAssertions major the project has: v8+ is commercially licensed, so never upgrade from 7.x without a task and the user's decision.
- No Dapper, no raw ADO.NET, no CQRS/MediatR, no AutoMapper unless the project explicitly says so (map by hand or with `Select` projections).

## Architecture: layered modular monolith
Dependency direction is a straight line: `API -> Application -> Infrastructure -> Domain`.

| Layer | Contains | Must not contain |
|---|---|---|
| Domain | Entities, enums, DTOs, viewmodels, request/response models (`Domain/<Feature>/Dtos`, `Requests`), projections, domain exceptions, shared abstractions (`ICurrentUserContext`) | Business logic, EF Core, validation |
| Infrastructure | `AppDbContext`, `IEntityTypeConfiguration<>` classes, migrations, seeders, `I*Repository` + implementations, file storage | Business rules, validation, email/SMTP |
| Application | Use-case services (`I<Feature>Service` / `<Feature>Service`), FluentValidation validators (`Application/<Feature>/Validators`), orchestration; consumes repositories | Controllers, HTTP concerns, SMTP |
| API | Controllers, auth/JWT plumbing, middleware, exception handler, hosted adapters (email), DI composition root (`Program.cs`) | Business logic, data access |

Where new code goes: DB query/command -> repository in Infrastructure; business rule/validation -> Application; new shape -> Domain; non-DB adapter (email, SMS) -> interface in Application, implementation in API.

## Conventions to mirror
- **Controllers** are thin: route `api/v1/<plural-resource>`, `[Authorize(Policy = ...)]` on the class (explicit `[AllowAnonymous]` per action when needed), `[ProducesResponseType]` for every status, `CancellationToken` on every action, return the service result; `201 CreatedAtAction` for creates, `204` for deletes and updates without a body.
- **Services** are `sealed`, use primary-constructor injection, take `IValidator<TRequest>` per request type and call `ValidateAndThrowAsync`, read the caller from `ICurrentUserContext`, get the time from `TimeProvider`, and throw the project's domain exceptions (`NotFoundException`, `ForbiddenException`, `ConflictException`), which the exception handler maps to ProblemDetails (404/403/409; validation 422).
- **Repositories**: one interface + implementation per aggregate, async with `CancellationToken`, in one repositories namespace. Read methods take the owner id and return DTOs via projection.
- **Responses:** DTOs only; never return entities. JSON camelCase, enums as strings (`JsonStringEnumConverter`), dates ISO 8601 UTC with `Z`.
- **Errors:** every non-2xx response is ProblemDetails (with `traceId`). Malformed JSON / binding failure = 400 (automatic); FluentValidation failure = 422 `ValidationProblemDetails` with camelCase field keys; not found or not yours = 404 (or 403 where the project says so); state conflict / concurrency = 409; 500 never leaks exception details.
- **Paging:** `page` (1-based, default 1) and `pageSize` (default 20, max 100) query parameters, validated; response `PagedResult<T>(items, page, pageSize, totalCount)`; always a deterministic `OrderBy` + tie-breaker (`ThenBy(Id)`).
- **Ownership/tenant isolation:** every query for user-owned data filters by the current user **in the repository query** (`Where(x => x.OwnerId == userId)`), not by loading and comparing afterwards; a wrong owner returns 404/403 as the project defines. Test it.
- Anti-enumeration responses on auth flows; rate limiting (`AddRateLimiter`) on auth endpoints.

## C# and runtime rules
- **Async all the way:** no `.Result`, `.Wait()`, `GetAwaiter().GetResult()` or `async void`; pass the `CancellationToken` down to every EF call; no `ConfigureAwait(false)` noise in ASP.NET Core code.
- **Time:** inject `TimeProvider` (registered as `TimeProvider.System`); never `DateTime.Now`/`UtcNow` in services, so tests can freeze time (`FakeTimeProvider`).
- **Configuration:** strongly-typed options (`services.AddOptions<JwtOptions>().BindConfiguration("Jwt").ValidateDataAnnotations().ValidateOnStart()`), injected as `IOptions<T>`; no `IConfiguration["..."]` lookups in services.
- **Logging:** Serilog message templates with named properties (`logger.LogInformation("Note {NoteId} created by {UserId}", id, userId)`), never string interpolation; no tokens, passwords, emails or other PII; log once at the boundary, don't log-and-rethrow.
- **Nullability and warnings:** fix warnings, don't hide them. No `!` null-forgiving, `#pragma warning disable` or `[SuppressMessage]` without a one-line reason comment. If the project has `TreatWarningsAsErrors` or `dotnet format --verify-no-changes` in CI, run them before handoff.
- **Records** for DTOs and requests (`sealed record`), classes for entities. `Guid.CreateVersion7()` for new keys if the project uses v7 (better index locality); otherwise mirror the project.
- DI lifetimes: `DbContext`, repositories and services are scoped; nothing scoped captured by a singleton.

## API contract (OpenAPI is the source of truth)
- The API publishes an **OpenAPI document generated at build time** and committed to the repo at `contracts/openapi.json` (repository root, shared by both sides). Use the built-in `Microsoft.AspNetCore.OpenApi` (`AddOpenApi()` / `MapOpenApi()`) plus build-time generation (`Microsoft.Extensions.ApiDescription.Server` with `OpenApiGenerateDocuments` and `OpenApiDocumentsDirectory` pointing at `contracts/`), following the docs for the installed .NET version.
- Setting this up is a **pattern-setting** task. After that, every backend task that changes an endpoint must leave `contracts/openapi.json` regenerated by the build and committed with the change.
- Describe responses precisely so the generated contract is useful: `[ProducesResponseType]` for every status (with the DTO / `ProblemDetails` / `ValidationProblemDetails` type), nullability matching reality, enums as strings, XML `<summary>` comments for operations (`GenerateDocumentationFile` on the API project).
- The task's `Contract` section names the operations it adds or changes; the spec must match it. A spec change that the task did not describe is a review finding.

## EF Core + MariaDB specifics
- Configure each entity in its own `IEntityTypeConfiguration<T>`; set `HasMaxLength` on every string (MariaDB index key limits and `longtext` defaults), explicit `HasPrecision` on decimals (money `(18,2)` unless the project says otherwise), enums stored consistently (string or int, as the project does), GUID keys per project convention.
- Index foreign keys and columns used in filters/sorting (composite index matching `Where` + `OrderBy`, e.g. `(OwnerId, CreatedAtUtc)`); unique indexes for natural keys (watch utf8mb4 index-length limits: 4 bytes per character, 3072 bytes per index with the default DYNAMIC row format, so a composite index of several long strings can fail; keep indexed strings short).
- Use `AsNoTracking()` for reads, project to DTOs with `Select`, avoid N+1 (`Include` or projection), paginate lists, `CountAsync` + page query (never load everything and page in memory).
- Case-insensitive default collation: do not assume case-sensitive comparisons; uniqueness of emails/usernames is already case-insensitive.
- **Dates are UTC, and values read back from MariaDB come out as `DateTimeKind.Unspecified`** (then serialize without `Z` and the browser treats them as local time). The `AppDbContext` must apply a UTC converter to every `DateTime` in `ConfigureConventions` (see the reference), or the project uses `DateTimeOffset` consistently. Store with `HasPrecision(6)` when sub-second order matters. Date-only values use `DateOnly`.
- Concurrency: use a concurrency token/row version where two actors can change the same row (status transitions, quotes, bookings); a `DbUpdateConcurrencyException` becomes a `ConflictException` (409).
- Transactions: one `SaveChangesAsync` per use case is already atomic; use an explicit transaction only when a use case spans several `SaveChanges` calls.
- **Migrations:** `dotnet ef migrations add <Name>` (a design-time `IDesignTimeDbContextFactory` supplies the connection string); review the generated `Up`/`Down` and snapshot (no accidental drops, no `AspNet*` changes, string lengths present); never edit applied migrations; never run `database update`/`drop` against shared or developer databases without the user's approval (the QA scratch database below is the exception). A task that changes the model must include its migration, and `dotnet ef migrations has-pending-model-changes` must report none.
- Connection string `DefaultConnection`; secrets (`Jwt:Secret`, connection strings, API keys) come from environment/user-secrets in real environments, never from committed files.

## QA test database (scratch, per task)
QA verifies migrations and data behaviour on a **brand-new database it creates and drops itself**, never on the developer's or any shared database.
- **Server and login (always):** `localhost`, port 3306, user `root`, password `root`. root can touch every database, so the safety rule is ours to keep: only ever create, migrate or drop databases whose name contains `_qa_`.
- **Name:** `<project>_qa_<taskid>` in lowercase, e.g. `demoapp_qa_t003`. Must contain `_qa_`.
- **Connection string:** `Server=localhost;Port=3306;Database=<name>;User ID=root;Password=root;`
- **Create + migrate:** run `dotnet ef database update --connection "<connection string>"` from the backend folder, with `--project`/`--startup-project` as the solution needs. EF creates the database if it does not exist and applies every migration from zero, which also proves the migrations work on a clean MariaDB.
- **Run the API against it:** set the environment variable `ConnectionStrings__DefaultConnection` to that connection string for the `dotnet run` process (never edit `appsettings*.json`).
- **Integration tests**, if the project has them, use the same connection string via the same variable (see `references/backend-tests.md`).
- **E2E database:** `qa-automation` has one dedicated `<project>_qa_e2e`, kept between runs, which it may reset, migrate and seed freely. The create-and-drop steps here do not apply to it, and QA never uses or drops it.
- **Clean up** when QA finishes (pass or fail): `DROP DATABASE IF EXISTS <name>;` with the MariaDB client (`mariadb` on PATH, or `C:/Program Files/MariaDB */bin/mariadb.exe`) using `-hlocalhost -uroot -proot`. Only ever drop names containing `_qa_`.
- If the login fails, report `BLOCKED` with the error; do not try other credentials.
- Developers and seniors who need a real database for a task use the same convention (a `_qa_` name, created and dropped the same way).

## Testing rules
- xUnit, NSubstitute for repositories/services, FluentAssertions; `async Task`, never `async void`. Shape in `references/backend-tests.md`.
- Name tests by behaviour: `Method_condition_expected_result`.
- Per behaviour: success, each validation failure, edge cases (boundaries: max length, max+1, empty, whitespace), ownership/role refusal, and that important dependencies were called (`Received(1)`) or not called (`DidNotReceive`) - a refused request must prove nothing was saved.
- Use real validators in service tests (they are pure), substitute repositories, freeze time with `FakeTimeProvider`.
- Ownership, query filters, migrations and constraints are proven by integration tests against a `_qa_` database when the project has them; mocks cannot prove a `Where` clause.
- No placeholder tests, no `[Fact(Skip = ...)]`, no "add more later" comments, never weaken an assertion to make a test pass.
- Commands: `dotnet build`, `dotnet test` (run from the backend folder / solution given in `ProjectInfo`).

## Review/QA checklist (security and correctness)
- Authorization attribute present and the right policy; ownership enforced in the repository query, not only in the controller.
- No entities exposed; no mass assignment (request models carry only allowed fields; `ownerId`, `status`, prices never come from the client).
- Inputs validated with FluentValidation, including paging limits; no string-concatenated SQL (`FromSqlRaw` only with parameters; `FromSql` interpolation is parameterised); sort fields from a whitelist.
- Totals, prices and status transitions computed/validated server-side.
- Errors are ProblemDetails with the right status; no secrets, stack traces or PII in responses or logs.
- Async correct (no blocking calls), `CancellationToken` passed to EF, `TimeProvider` used, options validated.
- Queries: `AsNoTracking` + projection for reads, no N+1, paged, indexed for their filter/order.
- `DateTime` values UTC on the way out (converter in place); decimals have precision; strings have max length.
- Migration present, reversible, reviewed, and matching the model snapshot.
- Identity tables untouched: no `IdentityUser` subclass with extra properties and no migration that alters an `AspNet*` table; extra user data is in `AppUser` sharing the Identity user Id.
- `contracts/openapi.json` regenerated, committed, and matching the task's `Contract` (no undeclared endpoint or shape changes).
- Tests cover success, each validation failure, boundaries and ownership refusal, and assert behaviour.
