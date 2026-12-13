# Playwright patterns

The example is a notes app (`/api/v1/auth/*`, `/api/v1/notes`). Use the project's real routes and request shapes from `contracts/openapi.json`.

## Fixtures: own user, signed-in page, data through the API

```ts
// e2e/fixtures.ts
import { test as base, expect, type APIRequestContext } from '@playwright/test';
import { randomUUID } from 'node:crypto';

export interface TestUser { email: string; password: string; }

export async function createUser(request: APIRequestContext): Promise<TestUser> {
  const user = {
    email: `e2e-${randomUUID()}@example.test`,
    password: process.env['E2E_PASSWORD'] ?? 'Local-only-Pa55!',
  };
  const res = await request.post('/api/v1/auth/register', { data: user });
  expect(res.ok(), `register failed: ${res.status()}`).toBeTruthy();
  return user;
}

/** Logs in and returns the access token; a refresh cookie lands in this context's cookie jar. */
export async function login(request: APIRequestContext, user: TestUser): Promise<string> {
  const res = await request.post('/api/v1/auth/login', { data: user });
  expect(res.ok(), `login failed: ${res.status()}`).toBeTruthy();
  return (await res.json()).accessToken;
}

export const test = base.extend<{ user: TestUser; token: string }>({
  user: async ({ request }, use) => use(await createUser(request)),
  // context.request shares cookies with the page, so the app starts signed in.
  token: async ({ context, user }, use) => use(await login(context.request, user)),
});
export { expect };
```

How the app keeps its session decides how the page gets signed in:

| The app stores | Do this |
|---|---|
| Refresh token in an `HttpOnly` cookie | As above: log in with `context.request` in each test. Do not share one `storageState` file between tests: rotation invalidates it after the first refresh |
| Access token in `localStorage` | A `setup` project logs in once per role and saves `storageState` to `e2e/.auth/<role>.json` |
| Access token in memory only | A `signIn(page, user)` helper that fills the login form |

Roles that cannot be registered (admin): use the project's seeder, or register the user through the API and then grant the role with SQL in the e2e database (insert into `AspNetUserRoles`). Never insert users with hand-written password hashes.

## Flow spec: act through the UI, prove it was saved

```ts
// e2e/notes.spec.ts
import { test, expect } from './fixtures';

test.describe('notes @T-012', () => {
  test('user creates a note and still sees it after a reload', async ({ page, token }) => {
    await page.goto('/notes');
    await page.getByRole('button', { name: 'New note' }).click();
    await page.getByLabel('Title').fill('Groceries');

    const saved = page.waitForResponse(
      r => r.url().endsWith('/api/v1/notes') && r.request().method() === 'POST');
    await page.getByRole('button', { name: 'Save' }).click();
    expect((await saved).status()).toBe(201);

    await page.reload();
    await expect(page.getByRole('row', { name: /Groceries/ })).toBeVisible();
  });
});
```

`token` is requested only so the fixture signs the page in.

## Refusal: another user, anonymous

```ts
test('user cannot open another user\'s note', async ({ page, token, request }) => {
  const other = await createUser(request);
  const otherToken = await login(request, other);
  const created = await request.post('/api/v1/notes', {
    headers: { Authorization: `Bearer ${otherToken}` },
    data: { title: 'Private', body: '' },
  });
  const { id } = await created.json();

  await page.goto(`/notes/${id}`);

  await expect(page.getByRole('heading', { name: 'Note not found' })).toBeVisible();
  await expect(page.getByText('Private')).toHaveCount(0);
});

test('anonymous visitor is sent to login', async ({ page }) => {
  await page.goto('/notes');
  await expect(page).toHaveURL(/\/login\?returnUrl=%2Fnotes/);
});
```

## Failures that cannot be produced for real

```ts
test('failed list shows retry and recovers', async ({ page, token }) => {
  const list = (url: URL) => url.pathname === '/api/v1/notes';
  await page.route(list, route => route.fulfill({
    status: 500,
    contentType: 'application/problem+json',
    body: JSON.stringify({ title: 'Unexpected error', status: 500, traceId: 'e2e' }),
  }));
  await page.goto('/notes');
  await expect(page.getByRole('button', { name: 'Retry' })).toBeVisible();

  await page.unroute(list);
  await page.getByRole('button', { name: 'Retry' }).click();
  await expect(page.getByRole('button', { name: 'Retry' })).toBeHidden();
});
```

Network failure: `route.abort('failed')`. Use a predicate or full path so the Angular route `/notes` is not intercepted with the API call.

## Page object (when a second spec needs the screen)

```ts
// e2e/pages/note-editor.page.ts
import type { Page } from '@playwright/test';

export class NoteEditorPage {
  readonly title = this.page.getByLabel('Title');
  readonly save = this.page.getByRole('button', { name: 'Save' });

  constructor(private readonly page: Page) {}

  async create(title: string): Promise<void> {
    await this.page.goto('/notes/new');
    await this.title.fill(title);
    await this.save.click();
  }
}
```

## Screenshots as evidence

```ts
for (const [width, height] of [[360, 800], [1280, 800]] as const) {
  await page.setViewportSize({ width, height });
  await page.screenshot({ path: `../ProjectInfo/screenshots/T-012/notes-${width}.png`, fullPage: true });
}
```

Take them after an assertion that the screen has loaded. Pixel comparison (`toHaveScreenshot`) only if the project already uses it.
