# Playwright setup (first time only)

Setting up e2e is **pattern-setting**: every later spec copies it. Do it once, keep it small, and check first that none exists (`playwright.config.*`, `@playwright/test` in `package.json`, an `e2e/` folder).

## Install
Run from the folder that holds the Angular `package.json`. Both commands ask the user for permission; if refused, report `BLOCKED`.

```bash
npm install -D @playwright/test
npx playwright install chromium
```

Chromium only, unless `ProjectInfo/` asks for more browsers.

## Layout
```
frontend/
  playwright.config.ts
  e2e/
    fixtures.ts        # test.extend: user, signed-in page, data builders
    pages/             # page objects, only when shared
    notes.spec.ts      # one spec per user flow
    .auth/             # storage state, git-ignored
```

## playwright.config.ts
Adjust paths, ports and the API health URL to the project (`launchSettings.json`, `proxy.conf.json`, `package.json`).

```ts
import { defineConfig, devices } from '@playwright/test';

const connectionString = process.env['E2E_CONNECTION_STRING'];
if (!connectionString?.includes('_qa_')) {
  throw new Error('E2E_CONNECTION_STRING must point at a _qa_ database.');
}

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: true,
  retries: 0,
  reporter: [['list'], ['html', { open: 'never' }]],
  use: {
    baseURL: 'http://localhost:4200',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: [
    {
      command: 'dotnet run --project ../backend/src/Api --launch-profile https',
      url: 'https://localhost:5001/health',
      ignoreHTTPSErrors: true,
      // false: never test against an API someone else started on another database.
      reuseExistingServer: false,
      timeout: 180_000,
      env: { ConnectionStrings__DefaultConnection: connectionString },
    },
    {
      command: 'npm start',
      url: 'http://localhost:4200',
      reuseExistingServer: false,
      timeout: 180_000,
    },
  ],
});
```

- The API has no health endpoint? Point `url` at any anonymous URL that answers, or ask for one as a task; do not add it to the app yourself.
- A port already in use means a server is already running: report it, do not kill it.
- Auth rate limiting can reject many test logins. If it does, ask for a higher limit in the local/test configuration.

## Scripts and ignored files
`package.json`:
```json
"scripts": { "e2e": "playwright test" }
```

`.gitignore`:
```
/test-results/
/playwright-report/
/e2e/.auth/
```

## The e2e database
One database per project, `<project>_qa_e2e`, kept between runs.

```bash
export E2E_CONNECTION_STRING="Server=localhost;Port=3306;Database=notes_qa_e2e;User ID=root;Password=root;"
dotnet ef database update --connection "$E2E_CONNECTION_STRING"   # from the backend folder; creates it if missing
npm run e2e                                                        # from the frontend folder
```

Reset (any time its state gets in the way), then migrate again:

```bash
mariadb -hlocalhost -uroot -proot -e "DROP DATABASE IF EXISTS notes_qa_e2e"
```

PowerShell: `$env:E2E_CONNECTION_STRING = "..."`.
