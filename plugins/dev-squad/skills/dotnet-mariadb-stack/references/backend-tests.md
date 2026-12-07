# Backend test patterns

Mirror the project's existing tests first (folder, naming, base classes). This is the shape to aim for when there is nothing to mirror.

## Unit test: service

Real validators (they are pure), substituted repositories, frozen time. `FakeTimeProvider` comes from `Microsoft.Extensions.TimeProvider.Testing`; adding that package to a test project that lacks it is a question for the senior.

```csharp
public sealed class NoteServiceTests
{
    private readonly INoteRepository _repo = Substitute.For<INoteRepository>();
    private readonly ICurrentUserContext _user = Substitute.For<ICurrentUserContext>();
    private readonly FakeTimeProvider _clock = new(new DateTimeOffset(2026, 1, 15, 10, 0, 0, TimeSpan.Zero));
    private readonly Guid _userId = Guid.NewGuid();
    private readonly NoteService _sut;

    public NoteServiceTests()
    {
        _user.UserId.Returns(_userId);
        _sut = new NoteService(_repo, _user, new CreateNoteRequestValidator(), new PageRequestValidator(), _clock);
    }

    [Fact]
    public async Task CreateAsync_valid_request_saves_note_owned_by_current_user()
    {
        var result = await _sut.CreateAsync(new CreateNoteRequest("  Groceries ", "Milk"), CancellationToken.None);

        result.Title.Should().Be("Groceries");
        result.CreatedAtUtc.Should().Be(_clock.GetUtcNow().UtcDateTime);
        await _repo.Received(1).AddAsync(
            Arg.Is<Note>(n => n.OwnerId == _userId && n.Title == "Groceries"),
            Arg.Any<CancellationToken>());
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public async Task CreateAsync_blank_title_is_rejected_and_nothing_is_saved(string title)
    {
        var act = () => _sut.CreateAsync(new CreateNoteRequest(title, "Milk"), CancellationToken.None);

        (await act.Should().ThrowAsync<ValidationException>())
            .Which.Errors.Should().ContainSingle(e => e.PropertyName == nameof(CreateNoteRequest.Title));
        await _repo.DidNotReceive().AddAsync(Arg.Any<Note>(), Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task CreateAsync_title_of_101_characters_is_rejected()
    {
        var act = () => _sut.CreateAsync(new CreateNoteRequest(new string('a', 101), "Milk"), CancellationToken.None);
        await act.Should().ThrowAsync<ValidationException>();
    }

    [Fact]
    public async Task CreateAsync_title_of_100_characters_is_accepted()
    {
        await _sut.CreateAsync(new CreateNoteRequest(new string('a', 100), "Milk"), CancellationToken.None);
        await _repo.Received(1).AddAsync(Arg.Any<Note>(), Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetAsync_note_of_another_user_throws_not_found()
    {
        _repo.GetForOwnerAsync(Arg.Any<Guid>(), _userId, Arg.Any<CancellationToken>()).Returns((NoteDto?)null);

        var act = () => _sut.GetAsync(Guid.NewGuid(), CancellationToken.None);

        await act.Should().ThrowAsync<NotFoundException>();
    }
}
```

What a reviewer looks for: one behaviour per test, boundaries on both sides (100 ok, 101 rejected), refused requests prove `DidNotReceive`, ownership asserted, no logic in tests, no `Thread.Sleep`, no real time.

## Integration tests (when the project has them)

Mocks cannot prove that a repository filters by owner, that a migration applies, or that a unique index rejects a duplicate. Integration tests can. Setting up the first integration test project is a **pattern-setting** task; afterwards new endpoints add tests to it.

Shape:
- A test project referencing the API, with `Microsoft.AspNetCore.Mvc.Testing`; the API ends with `public partial class Program;`.
- A fixture (`IAsyncLifetime`, shared with `IClassFixture` / a collection) that:
  - picks a database name containing `_qa_` (e.g. `<project>_qa_it_<8 random hex>`, max 64 chars) and builds the connection string from the *QA test database* rules (localhost:3306, root/root);
  - starts `WebApplicationFactory<Program>` with `UseEnvironment("Testing")` and the connection string supplied as `ConnectionStrings:DefaultConnection` (`UseSetting` or the environment variable), never by editing `appsettings*.json`;
  - applies migrations with `Database.MigrateAsync()` on start (proves they apply from zero) and calls `Database.EnsureDeletedAsync()` on dispose, pass or fail.
- Authentication: either issue real JWTs through the API's own token service with seeded users, or replace the scheme in `ConfigureTestServices` with a test handler that reads the user id and roles from a request header. Either way, tests act as **two different users** to prove isolation.
- Each test seeds its own data through the API or the `DbContext` and does not depend on test order.

Minimum per endpoint group: happy path with the real status and body shape, 401 without a token, the other user gets 404/403, a 422 with the expected `errors` key, and paging/order for lists.
