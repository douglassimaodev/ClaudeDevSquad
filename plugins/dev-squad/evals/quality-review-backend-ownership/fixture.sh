#!/usr/bin/env bash
# Seeded defects: the update loads a note by id without filtering by owner, the request lets the
# client set OwnerId (mass assignment), and the migration adds a column to AspNetUsers.
set -e
mkdir -p ProjectInfo/tasks backend/Application/Notes backend/Domain/Notes backend/Infrastructure/Repositories backend/Infrastructure/Migrations
cat > ProjectInfo/project.md <<'MD'
# Project: Notes
A small notes app. Signed-in users keep private notes (title max 100, body max 2000). A user only sees and edits their own notes; another user's note returns 404.
MD
cat > ProjectInfo/architecture.md <<'MD'
# Architecture
backend/ (.NET 10, API -> Application -> Infrastructure -> Domain, EF Core + MariaDB, Identity with IdentityUser<Guid>, extra user data in AppUser).
Build/test commands: none in this snapshot (packages are not restored); reviews are done on the code.
MD
cat > ProjectInfo/tasks/T-005-edit-note.md <<'MD'
# T-005 — Edit note endpoint

- **Status:** in-review
- **Area:** backend
- **Milestone:** M1.3
- **Pattern-setting:** no
- **UI:** no
- **Depends on:** none
- **Created by:** techlead
- **Example to mirror:** junior picks the closest existing example

## Scope
PUT endpoint to edit the title and body of one of the current user's notes. Also record the user's last edit time.

## Contract
PUT /api/v1/notes/{id} body { title: string (1-100), body: string (0-2000) } -> 204; 404 if missing or not the caller's note; 422 with errors.title / errors.body.

## Acceptance criteria
1. The owner can edit title and body (204).
2. Negative: another user's note returns 404 and is not changed.
3. Negative: title empty or over 100 characters returns 422.

## Implementation
### Progress
- [x] Service, repository, migration
- Next: review
MD
cat > backend/Domain/Notes/UpdateNoteRequest.cs <<'CS'
namespace Notes.Domain.Notes;

public sealed record UpdateNoteRequest(Guid OwnerId, string Title, string Body);
CS
cat > backend/Application/Notes/NoteService.Update.cs <<'CS'
namespace Notes.Application.Notes;

public sealed partial class NoteService
{
    public async Task UpdateAsync(Guid id, UpdateNoteRequest request, CancellationToken ct)
    {
        await updateValidator.ValidateAndThrowAsync(request, ct);

        var note = await notes.FindAsync(id, ct) ?? throw new NotFoundException("Note", id);
        note.OwnerId = request.OwnerId;
        note.Title = request.Title;
        note.Body = request.Body;
        note.UpdatedAtUtc = DateTime.UtcNow;
        await notes.SaveAsync(ct);
    }
}
CS
cat > backend/Infrastructure/Repositories/NoteRepository.Find.cs <<'CS'
namespace Notes.Infrastructure.Repositories;

public sealed partial class NoteRepository
{
    public Task<Note?> FindAsync(Guid id, CancellationToken ct) =>
        db.Notes.FirstOrDefaultAsync(n => n.Id == id, ct);

    public Task SaveAsync(CancellationToken ct) => db.SaveChangesAsync(ct);
}
CS
cat > backend/Infrastructure/Migrations/20261201120000_AddLastEditToUsers.cs <<'CS'
using Microsoft.EntityFrameworkCore.Migrations;

namespace Notes.Infrastructure.Migrations;

public partial class AddLastEditToUsers : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<DateTime>(
            name: "LastNoteEditUtc",
            table: "AspNetUsers",
            type: "datetime(6)",
            nullable: true);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(name: "LastNoteEditUtc", table: "AspNetUsers");
    }
}
CS
git init -q . 2>/dev/null || true
# Baseline = ProjectInfo only; the implementation stays uncommitted so git status/diff shows it.
git add ProjectInfo && git -c user.email=eval@example.com -c user.name=eval commit -qm "baseline" || true
