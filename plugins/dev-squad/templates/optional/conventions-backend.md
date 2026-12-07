# Backend conventions (.NET)

- **Stack (defaults, see skill `dev-squad:dotnet-mariadb-stack`):** .NET latest LTS (currently 10), ASP.NET Core, EF Core + Oracle MySql.EntityFrameworkCore on MariaDB, Identity + JWT, FluentValidation, xUnit/NSubstitute/FluentAssertions. Override here if different.
- **Versions:** <exact .NET, EF Core, MySQL provider, MariaDB versions>
- **Structure & naming:** <controller/endpoint style, use cases/handlers, DTOs, validators>
- **Error handling & responses:** <only if different from dotnet-angular-integration: ProblemDetails shape, status codes, paging envelope, date/enum serialization>
- **Security:** <auth scheme, roles/policies, ownership checks, secrets handling>
- **Tests:** <framework, where they live, what is required per endpoint>
- **Commands**
  - Build: `dotnet build`
  - Test: `dotnet test`
  - Run API locally: <command + URL>
  - Migrations: <command; never apply to shared DBs without asking>
