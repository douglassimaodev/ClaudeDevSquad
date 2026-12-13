---
name: playwright-e2e
description: Playwright end-to-end automation for the dev-squad - what deserves an e2e test, project setup, locators, per-test data and login, page objects, error and role scenarios, running the full stack on a _qa_ database, and triage of failing or flaky specs, with reference code. Load before setting up, writing, running or debugging Playwright tests. ProjectInfo/ and an existing e2e suite override anything here.
---

# End-to-end automation with Playwright

An e2e suite is only worth having while people trust it: few specs, each proving a user flow through the real Angular app, the real API and a real MariaDB database, green every time unless the product is broken. **An existing suite's layout, fixtures and naming win over this skill.** Read `package.json` for the installed `@playwright/test` version and use that version's APIs.

**Reference code** (read the one you need, when you need it):
- `references/playwright-setup.md` - first-time setup: packages, `playwright.config.ts`, folder layout, scripts, ignored files.
- `references/playwright-patterns.md` - fixtures (users, login, data), page object, flow spec, API error and network failure, role refusal, screenshots.
- Wire rules (statuses, auth, proxy, running the stack) are in `dev-squad:dotnet-angular-integration`; the `_qa_` database rules are in `dev-squad:dotnet-mariadb-stack` ("QA test database").

## What belongs in e2e
| Test it e2e | Leave it to unit/integration tests |
|---|---|
| The main flow of a feature, end to end, with the data really saved | Every validation message and boundary |
| Who is refused: anonymous, wrong role, another user's record | Each branch of a service or component |
| One server error shown on the form (422) and one failed load (5xx) with retry | Mapping of every status code |
| Navigation that only exists in a real browser: deep link, refresh, back, unsaved changes | Styling details |

Rule of thumb per feature: one happy path, one refusal, one or two failure states. A behaviour already proven lower down is not repeated here.

## Rules
- **Locators:** `getByRole`, `getByLabel`, `getByText` for what the user sees; `getByTestId` when there is no accessible name. Never CSS classes, XPath, `nth()` on unordered content or Syncfusion-generated ids. A control that cannot be found by role or label is an accessibility finding: report it.
- **Waiting:** web-first assertions (`await expect(locator).toBeVisible()`, `toHaveURL`, `toHaveText`). Never `waitForTimeout`, never `networkidle`, no manual polling loops. To wait for a save, start `page.waitForResponse` before the click.
- **Independence:** every test creates its own user and data through the API, with unique names, and passes alone, in any order and in parallel. No test depends on another test or on rows left in the database.
- **Arrange through the API, act and assert through the UI.** Only the login spec needs to log in by typing.
- **Real backend by default.** `page.route` is only for what cannot be produced for real (500, network failure, slow response).
- **Page objects** only once two specs use the same screen; they hold locators and actions, not assertions about business results.
- **Names describe behaviour:** `notes.spec.ts` -> `test('user cannot open another user\'s note', ...)`. Tag the task in the describe block or title (`@T-012`) so one task's specs can be run with `--grep`.
- **No escape hatches:** no `test.only`, `test.skip`, `test.fixme`, `force: true`, raised timeouts or added retries to get green.
- **No secrets in the repo:** test users are generated; any fixed password comes from an environment variable with a local-only default; `e2e/.auth/` is git-ignored.

## Running
- The stack runs locally against the dedicated e2e database `<project>_qa_e2e`, never a developer, shared or task QA database. It is kept between runs: apply migrations, then start API and app (`webServer` in the config does both) and run. Drop and recreate it whenever its state gets in the way; tests must pass on an empty one.
- `npx playwright test` (all), `npx playwright test notes.spec.ts`, `npx playwright test --grep "@T-012"`.
- Run headless with the `list` reporter. Never `--ui`, `--headed`, `--debug` or `show-report`: they wait for a person and hang an agent.
- A new or changed spec must pass repeatedly before it counts: `npx playwright test <files> --repeat-each=3`.

## Triage a failure before touching anything
1. Read the error and the call log, then the screenshot and `error-context.md` in `test-results/`. Keep traces (`retain-on-failure`) as evidence and cite their paths.
2. Reproduce it: the same test alone, then with `--repeat-each=5`.
3. Decide which it is, and say so:
   - **Product bug** - the app does not do what the acceptance criterion says. Report it; the spec stays as written and stays red.
   - **Test bug** - wrong locator, shared data, missing wait for a real condition. Fix the spec.
   - **Environment** - service not started, port in use, database or browser missing. Fix the setup or report `BLOCKED`.
   - **Flaky** - passes and fails with no change. It is a bug in the test or the app (usually a race); find which. It never counts as passing.

## Checklist
- Each acceptance criterion marked for e2e maps to a named test.
- Would the test fail if the feature were broken? Assert the saved result (reload, or read it back), not only a toast.
- Locators by role/label/test id; no fixed waits; no shared data; no skipped or focused tests.
- Passes with `--repeat-each=3` and as part of the full suite.
- Only the e2e database was used, and no server started by you is left running.
