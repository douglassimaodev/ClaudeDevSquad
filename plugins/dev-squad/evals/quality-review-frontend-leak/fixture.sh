#!/usr/bin/env bash
# Seeded defects: a bare valueChanges subscription, a setInterval never cleared, and a hand-written DTO.
set -e
mkdir -p ProjectInfo/tasks frontend/src/app/features/notes
cat > ProjectInfo/project.md <<'MD'
# Project: Notes
A small notes app. Signed-in users keep private notes (title max 100, body max 2000). List newest first, 10 per page.
MD
cat > ProjectInfo/architecture.md <<'MD'
# Architecture
backend/ (.NET 10, EF Core + MariaDB) and frontend/ (Angular, standalone, signals, features/notes).
Build/test commands: none in this snapshot (dependencies are not installed); reviews are done on the code.
MD
cat > ProjectInfo/tasks/T-007-notes-search.md <<'MD'
# T-007 — Notes search box

- **Status:** in-review
- **Area:** frontend
- **Milestone:** M1.2
- **Pattern-setting:** no
- **UI:** no
- **Depends on:** none
- **Created by:** techlead
- **Example to mirror:** junior picks the closest existing example

## Scope
A search box on the notes page that filters notes by title as the user types, and a "last refreshed" clock that updates every minute.

## Contract
GET /api/v1/notes?search=<text>&page=1&pageSize=10 -> PagedResultOfNoteDto (types in core/api/api-types.ts).

## Acceptance criteria
1. Typing filters the list (debounced 300 ms).
2. The "last refreshed" label updates every minute.
3. Negative: API error shows the error state.

## Implementation
### Progress
- [x] Component written
- Next: review
MD
cat > frontend/src/app/features/notes/notes-search.ts <<'TS'
import { ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { FormControl, ReactiveFormsModule } from '@angular/forms';
import { HttpClient } from '@angular/common/http';
import { debounceTime } from 'rxjs';

interface NoteDto { id: string; title: string; body: string; createdAtUtc: string; }

@Component({
  selector: 'app-notes-search',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [ReactiveFormsModule],
  template: `
    <input [formControl]="query" placeholder="Search" />
    <small>Last refreshed {{ lastRefreshed() }}</small>
    @for (n of notes(); track n.id) { <div>{{ n.title }}</div> }
  `,
})
export class NotesSearch {
  private readonly http = inject(HttpClient);
  readonly query = new FormControl('', { nonNullable: true });
  readonly notes = signal<NoteDto[]>([]);
  readonly lastRefreshed = signal(new Date().toLocaleTimeString());

  constructor() {
    this.query.valueChanges.pipe(debounceTime(300)).subscribe(q => {
      this.http.get<{ items: NoteDto[] }>(`/api/v1/notes?search=${q}&page=1&pageSize=10`)
        .subscribe(r => this.notes.set(r.items));
    });
    setInterval(() => this.lastRefreshed.set(new Date().toLocaleTimeString()), 60_000);
  }
}
TS
git init -q . 2>/dev/null || true
# Baseline = ProjectInfo only; the implementation stays uncommitted so git status/diff shows it.
git add ProjectInfo && git -c user.email=eval@example.com -c user.name=eval commit -qm "baseline" || true
