# Backend reference patterns

Reference shapes for each layer, using a *Notes* feature (private notes per user). **Existing code in the project always wins**: mirror the project's names, folders and base classes. Use this file when there is nothing to mirror yet, or to check what "good" looks like. Introducing any of these into a project that does not have them yet (exception handler, `PagedResult`, UTC converter) is a **pattern-setting** decision.

## Domain

```csharp
// Domain/Notes/Note.cs
public sealed class Note
{
    public Guid Id { get; set; }
    public Guid OwnerId { get; set; }            // AppUser.Id (same as the Identity user Id)
    public required string Title { get; set; }
    public required string Body { get; set; }
    public DateTime CreatedAtUtc { get; set; }
    public DateTime? UpdatedAtUtc { get; set; }
}

// Domain/Notes/Dtos/NoteDto.cs
public sealed record NoteDto(Guid Id, string Title, string Body, DateTime CreatedAtUtc, DateTime? UpdatedAtUtc)
{
    // Used by repositories in Select(...) so EF translates it to SQL (no entity is materialised).
    public static readonly Expression<Func<Note, NoteDto>> Projection =
        n => new NoteDto(n.Id, n.Title, n.Body, n.CreatedAtUtc, n.UpdatedAtUtc);
}

// Domain/Notes/Requests/CreateNoteRequest.cs  - only the fields the client may set
public sealed record CreateNoteRequest(string Title, string Body);

// Domain/Common/Paging.cs
public sealed record PageRequest
{
    public int Page { get; init; } = 1;          // 1-based
    public int PageSize { get; init; } = 20;
}
public sealed record PagedResult<T>(IReadOnlyList<T> Items, int Page, int PageSize, int TotalCount);

// Domain/Common/Exceptions.cs  - messages are safe to show to the client
public sealed class NotFoundException(string resource, object id) : Exception($"{resource} '{id}' was not found.");
public sealed class ForbiddenException(string message) : Exception(message);
public sealed class ConflictException(string message) : Exception(message);

// Domain/Common/ICurrentUserContext.cs
public interface ICurrentUserContext
{
    Guid UserId { get; }
    bool IsInRole(string role);
}
```

## Application

```csharp
// Application/Notes/Validators/CreateNoteRequestValidator.cs
public sealed class CreateNoteRequestValidator : AbstractValidator<CreateNoteRequest>
{
    public CreateNoteRequestValidator()
    {
        RuleFor(x => x.Title).NotEmpty().MaximumLength(100);
        RuleFor(x => x.Body).NotNull().MaximumLength(2000);
    }
}

// Application/Common/Validators/PageRequestValidator.cs
public sealed class PageRequestValidator : AbstractValidator<PageRequest>
{
    public PageRequestValidator()
    {
        RuleFor(x => x.Page).GreaterThanOrEqualTo(1);
        RuleFor(x => x.PageSize).InclusiveBetween(1, 100);
    }
}

// Application/Notes/NoteService.cs
public sealed class NoteService(
    INoteRepository notes,
    ICurrentUserContext currentUser,
    IValidator<CreateNoteRequest> createValidator,
    IValidator<PageRequest> pageValidator,
    TimeProvider clock) : INoteService
{
    public async Task<PagedResult<NoteDto>> ListAsync(PageRequest page, CancellationToken ct)
    {
        await pageValidator.ValidateAndThrowAsync(page, ct);
        return await notes.ListForOwnerAsync(currentUser.UserId, page, ct);
    }

    public async Task<NoteDto> GetAsync(Guid id, CancellationToken ct) =>
        await notes.GetForOwnerAsync(id, currentUser.UserId, ct)
        ?? throw new NotFoundException("Note", id);      // another user's note is indistinguishable from a missing one

    public async Task<NoteDto> CreateAsync(CreateNoteRequest request, CancellationToken ct)
    {
        await createValidator.ValidateAndThrowAsync(request, ct);   // -> 422 via the exception handler

        var note = new Note
        {
            Id = Guid.CreateVersion7(),
            OwnerId = currentUser.UserId,                    // never from the request
            Title = request.Title.Trim(),
            Body = request.Body,
            CreatedAtUtc = clock.GetUtcNow().UtcDateTime,
        };
        await notes.AddAsync(note, ct);
        return new NoteDto(note.Id, note.Title, note.Body, note.CreatedAtUtc, null);
    }
}
```

## Infrastructure

```csharp
// Infrastructure/Repositories/NoteRepository.cs
public sealed class NoteRepository(AppDbContext db) : INoteRepository
{
    public Task<NoteDto?> GetForOwnerAsync(Guid id, Guid ownerId, CancellationToken ct) =>
        db.Notes.AsNoTracking()
            .Where(n => n.Id == id && n.OwnerId == ownerId)  // ownership in the query
            .Select(NoteDto.Projection)
            .SingleOrDefaultAsync(ct);

    public async Task<PagedResult<NoteDto>> ListForOwnerAsync(Guid ownerId, PageRequest page, CancellationToken ct)
    {
        var query = db.Notes.AsNoTracking().Where(n => n.OwnerId == ownerId);
        var total = await query.CountAsync(ct);
        var items = await query
            .OrderByDescending(n => n.CreatedAtUtc).ThenBy(n => n.Id)   // deterministic order
            .Skip((page.Page - 1) * page.PageSize).Take(page.PageSize)
            .Select(NoteDto.Projection)
            .ToListAsync(ct);
        return new PagedResult<NoteDto>(items, page.Page, page.PageSize, total);
    }

    public async Task AddAsync(Note note, CancellationToken ct)
    {
        db.Notes.Add(note);
        await db.SaveChangesAsync(ct);
    }
}

// Infrastructure/Persistence/Configurations/NoteConfiguration.cs
public sealed class NoteConfiguration : IEntityTypeConfiguration<Note>
{
    public void Configure(EntityTypeBuilder<Note> b)
    {
        b.ToTable("Notes");                                   // follow the project's table naming
        b.HasKey(n => n.Id);
        b.Property(n => n.Title).HasMaxLength(100).IsRequired();
        b.Property(n => n.Body).HasMaxLength(2000).IsRequired();
        b.Property(n => n.CreatedAtUtc).HasPrecision(6);
        b.HasOne<AppUser>().WithMany().HasForeignKey(n => n.OwnerId).OnDelete(DeleteBehavior.Cascade);
        b.HasIndex(n => new { n.OwnerId, n.CreatedAtUtc });  // matches Where + OrderBy of the list query
    }
}

// Infrastructure/Persistence/Configurations/AppUserConfiguration.cs  - Identity tables stay untouched
public sealed class AppUserConfiguration : IEntityTypeConfiguration<AppUser>
{
    public void Configure(EntityTypeBuilder<AppUser> b)
    {
        b.HasKey(u => u.Id);                                  // same value as IdentityUser<Guid>.Id
        b.Property(u => u.Id).ValueGeneratedNever();
        b.Property(u => u.DisplayName).HasMaxLength(100).IsRequired();
        b.HasOne<IdentityUser<Guid>>().WithOne()
            .HasForeignKey<AppUser>(u => u.Id).OnDelete(DeleteBehavior.Cascade);
    }
}

// Infrastructure/Persistence/AppDbContext.cs (excerpt)
public sealed class AppDbContext(DbContextOptions<AppDbContext> options)
    : IdentityDbContext<IdentityUser<Guid>, IdentityRole<Guid>, Guid>(options)
{
    public DbSet<AppUser> AppUsers => Set<AppUser>();
    public DbSet<Note> Notes => Set<Note>();

    protected override void OnModelCreating(ModelBuilder builder)
    {
        base.OnModelCreating(builder);                        // Identity model first, unchanged
        builder.ApplyConfigurationsFromAssembly(typeof(AppDbContext).Assembly);
    }

    // MariaDB returns DateTime as Kind=Unspecified; mark every DateTime as UTC on the way out.
    protected override void ConfigureConventions(ModelConfigurationBuilder builder)
    {
        builder.Properties<DateTime>().HaveConversion<UtcDateTimeConverter>();
        builder.Properties<DateTime?>().HaveConversion<NullableUtcDateTimeConverter>();
    }
}

public sealed class UtcDateTimeConverter() : ValueConverter<DateTime, DateTime>(
    v => v.Kind == DateTimeKind.Utc ? v : v.ToUniversalTime(),
    v => DateTime.SpecifyKind(v, DateTimeKind.Utc));

public sealed class NullableUtcDateTimeConverter() : ValueConverter<DateTime?, DateTime?>(
    v => v == null ? v : (v.Value.Kind == DateTimeKind.Utc ? v : v.Value.ToUniversalTime()),
    v => v == null ? v : DateTime.SpecifyKind(v.Value, DateTimeKind.Utc));
```

## API

```csharp
// API/Controllers/NotesController.cs
/// <summary>The signed-in user's private notes.</summary>
[ApiController]
[Route("api/v1/notes")]
[Authorize(Policy = Policies.User)]
[ProducesResponseType(StatusCodes.Status401Unauthorized)]
public sealed class NotesController(INoteService notes) : ControllerBase
{
    /// <summary>Lists the current user's notes, newest first.</summary>
    [HttpGet]
    [ProducesResponseType<PagedResult<NoteDto>>(StatusCodes.Status200OK)]
    [ProducesResponseType<ValidationProblemDetails>(StatusCodes.Status422UnprocessableEntity)]
    public Task<PagedResult<NoteDto>> List([FromQuery] PageRequest page, CancellationToken ct) =>
        notes.ListAsync(page, ct);

    /// <summary>Gets one of the current user's notes.</summary>
    [HttpGet("{id:guid}")]
    [ProducesResponseType<NoteDto>(StatusCodes.Status200OK)]
    [ProducesResponseType<ProblemDetails>(StatusCodes.Status404NotFound)]
    public Task<NoteDto> Get(Guid id, CancellationToken ct) => notes.GetAsync(id, ct);

    /// <summary>Creates a note owned by the current user.</summary>
    [HttpPost]
    [ProducesResponseType<NoteDto>(StatusCodes.Status201Created)]
    [ProducesResponseType<ValidationProblemDetails>(StatusCodes.Status422UnprocessableEntity)]
    public async Task<ActionResult<NoteDto>> Create(CreateNoteRequest request, CancellationToken ct)
    {
        var created = await notes.CreateAsync(request, ct);
        return CreatedAtAction(nameof(Get), new { id = created.Id }, created);
    }
}

// API/Errors/DomainExceptionHandler.cs  - maps domain exceptions to ProblemDetails
public sealed class DomainExceptionHandler(IProblemDetailsService problemDetails) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext http, Exception exception, CancellationToken ct)
    {
        ProblemDetails? problem = exception switch
        {
            ValidationException v => new ValidationProblemDetails(
                v.Errors
                    .GroupBy(e => JsonNamingPolicy.CamelCase.ConvertName(e.PropertyName))
                    .ToDictionary(g => g.Key, g => g.Select(e => e.ErrorMessage).ToArray()))
                { Status = StatusCodes.Status422UnprocessableEntity, Title = "One or more fields are invalid." },
            NotFoundException e => new ProblemDetails { Status = StatusCodes.Status404NotFound, Title = "Not found", Detail = e.Message },
            ForbiddenException e => new ProblemDetails { Status = StatusCodes.Status403Forbidden, Title = "Forbidden", Detail = e.Message },
            ConflictException e => new ProblemDetails { Status = StatusCodes.Status409Conflict, Title = "Conflict", Detail = e.Message },
            DbUpdateConcurrencyException => new ProblemDetails { Status = StatusCodes.Status409Conflict, Title = "Conflict", Detail = "The record was changed by someone else. Reload and try again." },
            _ => null,                                         // unknown -> default 500 handler: logged, no details leaked
        };
        if (problem is null) return false;

        http.Response.StatusCode = problem.Status!.Value;
        return await problemDetails.TryWriteAsync(new ProblemDetailsContext
        {
            HttpContext = http, ProblemDetails = problem, Exception = exception,
        });                                                    // traceId is added by AddProblemDetails
    }
}

// API/Program.cs (excerpt, order matters)
builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<DomainExceptionHandler>();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddValidatorsFromAssemblyContaining<CreateNoteRequestValidator>();
builder.Services.AddControllers()
    .AddJsonOptions(o => o.JsonSerializerOptions.Converters.Add(new JsonStringEnumConverter()));
builder.Services.AddOpenApi();
builder.Services.AddDbContext<AppDbContext>(o =>
    o.UseMySQL(builder.Configuration.GetConnectionString("DefaultConnection")!));
builder.Services.AddScoped<INoteRepository, NoteRepository>();
builder.Services.AddScoped<INoteService, NoteService>();

var app = builder.Build();
app.UseExceptionHandler();
app.UseStatusCodePages();                                      // ProblemDetails body for bare 401/403/404
app.UseAuthentication();
app.UseAuthorization();
app.MapOpenApi();
app.MapControllers();
app.Run();

public partial class Program;                                  // lets WebApplicationFactory<Program> find it
```
