# Frontend test patterns

Mirror the project's existing tests first. Shapes below use Vitest (the Angular CLI default in recent majors); with Karma/Jasmine use `jasmine.createSpyObj`, `fakeAsync`/`tick` and `spyOn` for the same ideas.

## Page/component test: behaviour through the DOM

```ts
describe('NotesPage', () => {
  let api: { list: ReturnType<typeof vi.fn> };

  beforeEach(() => {
    api = { list: vi.fn() };
    TestBed.configureTestingModule({
      imports: [NotesPage],
      providers: [{ provide: NotesApi, useValue: api }, provideRouter([])],
    });
  });

  function render() {
    const fixture = TestBed.createComponent(NotesPage);
    fixture.detectChanges();
    return { fixture, el: fixture.nativeElement as HTMLElement };
  }

  it('shows the notes returned by the API', async () => {
    api.list.mockReturnValue(of({ items: [{ id: '1', title: 'Groceries', body: '', createdAtUtc: '2026-01-15T10:00:00Z', updatedAtUtc: null }], page: 1, pageSize: 10, totalCount: 1 }));
    const { fixture, el } = render();
    await fixture.whenStable();
    expect(el.textContent).toContain('Groceries');
  });

  it('shows the empty state when there are no notes', async () => {
    api.list.mockReturnValue(of({ items: [], page: 1, pageSize: 10, totalCount: 0 }));
    const { fixture, el } = render();
    await fixture.whenStable();
    expect(el.textContent).toContain('No notes yet');
  });

  it('shows the error state and retries', async () => {
    api.list.mockReturnValueOnce(throwError(() => new HttpErrorResponse({ status: 500 })))
            .mockReturnValueOnce(of({ items: [], page: 1, pageSize: 10, totalCount: 0 }));
    const { fixture, el } = render();
    await fixture.whenStable();
    el.querySelector<HTMLButtonElement>('[data-testid="retry"]')!.click();
    await fixture.whenStable();
    expect(api.list).toHaveBeenCalledTimes(2);
    expect(el.textContent).toContain('No notes yet');
  });
});
```

Rules: one behaviour per test; assert what the user sees or what was emitted/called; every listed screen state has a test; API errors are tested per relevant status (422 mapped to fields, 403 permission state, 500 error state).

## Leak test

```ts
describe('NoteSearch', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('emits the debounced query', () => {
    const fixture = TestBed.createComponent(NoteSearch);
    const emitted: string[] = [];
    fixture.componentInstance.search.subscribe(q => emitted.push(q));

    fixture.componentInstance.query.setValue('milk');
    vi.advanceTimersByTime(300);

    expect(emitted).toEqual(['milk']);
  });

  it('stops listening after destroy', () => {
    const fixture = TestBed.createComponent(NoteSearch);
    const control = fixture.componentInstance.query;
    fixture.destroy();

    control.setValue('milk');
    vi.advanceTimersByTime(300);

    expect(vi.getTimerCount()).toBe(0);                 // no debounce timer left behind
  });
});
```

For a component holding a `Subject` or service stream, assert `subject.observed === false` after `fixture.destroy()`; for timers, `vi.getTimerCount()` is 0; for observers, the `disconnect` spy was called.

## API service test

```ts
describe('NotesApi', () => {
  let http: HttpTestingController;
  let api: NotesApi;

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting(), { provide: API_BASE_URL, useValue: '/base' }],
    });
    http = TestBed.inject(HttpTestingController);
    api = TestBed.inject(NotesApi);
  });

  afterEach(() => http.verify());                       // no unexpected or unflushed requests

  it('requests the given page', () => {
    api.list(2, 10).subscribe();
    const req = http.expectOne(r => r.url === '/base/api/v1/notes');
    expect(req.request.params.get('page')).toBe('2');
    expect(req.request.params.get('pageSize')).toBe('10');
    req.flush({ items: [], page: 2, pageSize: 10, totalCount: 0 });
  });
});
```

## Playwright (e2e) conventions
- Locate by role, label or `data-testid` (`page.getByRole('button', { name: 'New note' })`), never by CSS classes or Syncfusion-generated ids.
- One spec per user flow (`notes.spec.ts`: create, list, edit, refused for another user); a page object per screen only once a screen is used by several specs.
- Each test creates its own data through the API (fixture/helper) and logs in through a stored auth state; no test depends on another's data or order.
- Web-first assertions (`await expect(locator).toBeVisible()`), no `waitForTimeout`.
- Screenshots for the UI loop: `page.setViewportSize({ width: 360, height: 800 })` and `1280x800`, saved under `ProjectInfo/screenshots/<task-id>/`.
