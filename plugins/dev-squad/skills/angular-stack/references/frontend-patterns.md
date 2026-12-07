# Frontend reference patterns

Reference shapes using a *Notes* feature. **Existing code in the project always wins**: mirror the project's names, folders, wrapper components and state helpers. Use this file when there is nothing to mirror yet, or to check what "good" looks like. Introducing a new shared helper (e.g. `LoadState`) into a project that lacks one is a **pattern-setting** decision.

## Shared load state (one type, used by every page)

```ts
// shared/state/load-state.ts
export type LoadState<T> =
  | { readonly status: 'loading' }
  | { readonly status: 'error'; readonly problem: ApiProblem }
  | { readonly status: 'success'; readonly data: T };

// ApiProblem / toApiProblem: see the dotnet-angular-integration skill.
```

## Feature API service (the only place that touches HttpClient)

```ts
// features/notes/notes-api.ts
import { HttpClient, HttpParams } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { components } from '../../core/api/api-types';
import { API_BASE_URL } from '../../core/api/api-base-url';

export type NoteDto = components['schemas']['NoteDto'];
export type CreateNoteRequest = components['schemas']['CreateNoteRequest'];
export type NotePage = components['schemas']['PagedResultOfNoteDto']; // use the exact name in api-types.ts

@Injectable({ providedIn: 'root' })
export class NotesApi {
  private readonly http = inject(HttpClient);
  private readonly url = `${inject(API_BASE_URL)}/api/v1/notes`;

  list(page: number, pageSize: number): Observable<NotePage> {
    const params = new HttpParams().set('page', page).set('pageSize', pageSize);
    return this.http.get<NotePage>(this.url, { params });
  }

  create(body: CreateNoteRequest): Observable<NoteDto> {
    return this.http.post<NoteDto>(this.url, body);
  }
}
```

## Page container (owns data, no subscribe, zoneless-safe)

```ts
// features/notes/notes-page.ts
@Component({
  selector: 'app-notes-page',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [PageHeader, NoteList, LoadingSkeleton, EmptyState, ErrorState, Paginator],
  templateUrl: './notes-page.html',
})
export class NotesPage {
  private readonly api = inject(NotesApi);
  private readonly router = inject(Router);

  protected readonly page = signal(1);
  private readonly reload = signal(0);

  protected readonly state = toSignal(
    toObservable(computed(() => ({ page: this.page(), reload: this.reload() }))).pipe(
      switchMap(({ page }) =>
        this.api.list(page, 10).pipe(
          map((data): LoadState<NotePage> => ({ status: 'success', data })),
          catchError((err: unknown) => of<LoadState<NotePage>>({ status: 'error', problem: toApiProblem(err) })),
          startWith<LoadState<NotePage>>({ status: 'loading' }),
        ),
      ),
    ),
    { initialValue: { status: 'loading' } as LoadState<NotePage> },
  );

  protected retry(): void { this.reload.update(n => n + 1); }
  protected open(id: string): void { void this.router.navigate(['/notes', id]); }
  protected create(): void { void this.router.navigate(['/notes/new']); }
}
```

```html
<!-- features/notes/notes-page.html -->
<app-page-header title="Notes" actionLabel="New note" (action)="create()" />

@let s = state();
@if (s.status === 'loading') {
  <app-loading-skeleton [rows]="5" />
} @else if (s.status === 'error') {
  <app-error-state [problem]="s.problem" (retry)="retry()" />
} @else if (s.data.items.length === 0) {
  <app-empty-state message="No notes yet" actionLabel="Write your first note" (action)="create()" />
} @else {
  <app-note-list [notes]="s.data.items" (noteSelected)="open($event)" />
  <app-paginator [page]="s.data.page" [pageSize]="s.data.pageSize" [total]="s.data.totalCount" (pageChange)="page.set($event)" />
}
```

Why: `switchMap` cancels the previous request when the page changes; `catchError` is inside it, so one failure does not kill the stream; `toSignal` unsubscribes on destroy; every state is rendered with shared components.

## Presentational component (inputs/outputs only, no services)

```ts
// features/notes/note-list.ts
@Component({
  selector: 'app-note-list',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [DatePipe],
  template: `
    <ul class="note-list">
      @for (note of notes(); track note.id) {
        <li>
          <button type="button" class="note" (click)="noteSelected.emit(note.id)">
            <span class="note__title">{{ note.title }}</span>
            <time [attr.datetime]="note.createdAtUtc">{{ note.createdAtUtc | date: 'medium' }}</time>
          </button>
        </li>
      }
    </ul>
  `,
  styleUrl: './note-list.scss',
})
export class NoteList {
  readonly notes = input.required<readonly NoteDto[]>();
  readonly noteSelected = output<string>();
}
```

## Manual subscription, done right

```ts
// A search box that emits a debounced query.
@Component({ /* ... */ })
export class NoteSearch {
  readonly query = new FormControl('', { nonNullable: true });
  readonly search = output<string>();

  constructor() {
    this.query.valueChanges
      .pipe(debounceTime(300), distinctUntilChanged(), takeUntilDestroyed()) // last operator before subscribe
      .subscribe(q => this.search.emit(q));
  }
}
// Even simpler: readonly search = outputFromObservable(this.query.valueChanges.pipe(debounceTime(300), distinctUntilChanged()));
```

Timers, listeners and observers:

```ts
private readonly destroyRef = inject(DestroyRef);
private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);

constructor() {
  const id = setInterval(() => this.now.set(Date.now()), 60_000);
  const observer = new ResizeObserver(([entry]) => this.width.set(entry.contentRect.width));
  observer.observe(this.host.nativeElement);

  this.destroyRef.onDestroy(() => {
    clearInterval(id);
    observer.disconnect();
  });
}
```

## Typed form with server-side errors

```ts
// features/notes/note-form.ts
export class NoteForm {
  private readonly api = inject(NotesApi);
  private readonly router = inject(Router);
  private readonly destroyRef = inject(DestroyRef);

  protected readonly form = new FormGroup({
    title: new FormControl('', { nonNullable: true, validators: [Validators.required, Validators.maxLength(100)] }),
    body: new FormControl('', { nonNullable: true, validators: [Validators.maxLength(2000)] }),
  });
  protected readonly busy = signal(false);
  protected readonly formError = signal<string | null>(null);

  protected submit(): void {
    if (this.busy()) return;                            // double-submit guard
    this.form.markAllAsTouched();
    if (this.form.invalid) return;

    this.busy.set(true);
    this.formError.set(null);
    this.api.create(this.form.getRawValue())
      .pipe(finalize(() => this.busy.set(false)), takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: note => void this.router.navigate(['/notes', note.id]),
        error: (err: unknown) => this.formError.set(applyServerErrors(this.form, toApiProblem(err))),
      });
  }
}
```

`applyServerErrors` puts each 422 field error on its control and returns a form-level message for everything else (see the integration skill).

## Functional interceptor

```ts
// core/auth/auth.interceptor.ts
export const authInterceptor: HttpInterceptorFn = (req, next) => {
  const apiBase = inject(API_BASE_URL);
  const token = inject(AuthStore).accessToken();       // a signal
  if (!token || !req.url.startsWith(apiBase)) return next(req); // never leak the token to other hosts
  return next(req.clone({ setHeaders: { Authorization: `Bearer ${token}` } }));
};

// app.config.ts
provideHttpClient(withInterceptors([authInterceptor, errorInterceptor])),
provideRouter(routes, withComponentInputBinding()),
```

## Routes

```ts
// features/notes/notes.routes.ts
export const NOTES_ROUTES: Routes = [
  { path: '', component: NotesPage, title: 'Notes' },
  { path: 'new', loadComponent: () => import('./note-form').then(m => m.NoteForm), canDeactivate: [unsavedChangesGuard] },
  { path: ':id', loadComponent: () => import('./note-detail').then(m => m.NoteDetail) }, // id arrives as input()
];

// app.routes.ts
{ path: 'notes', canMatch: [roleGuard('User')], loadChildren: () => import('./features/notes/notes.routes').then(m => m.NOTES_ROUTES) },
```
