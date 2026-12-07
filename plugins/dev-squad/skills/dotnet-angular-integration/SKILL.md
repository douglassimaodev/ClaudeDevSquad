---
name: dotnet-angular-integration
description: The wire between the .NET API and the Angular app for dev-squad agents - OpenAPI contract flow, JSON conventions (camelCase, string enums, UTC ISO dates, DateOnly, decimals, nullability), paging envelope, ProblemDetails error handling and 422-to-form mapping, JWT/auth flow, CORS and the dev proxy, environments. Load when planning a contract, implementing or reviewing anything that crosses the API boundary, or testing a full-stack flow. ProjectInfo/ overrides anything here.
---

# .NET <-> Angular integration

Most full-stack bugs live between the two halves: a date that shifts by the user's time zone, a 422 that shows as "something went wrong", a token sent to a third-party host. Both sides follow the rules below so the tech lead can write a contract once and both juniors can build against it. **`ProjectInfo/` and the project's existing code win** where they differ.

## Contract flow (summary; details in the two stack skills)
1. The tech lead writes the backend task's `Contract`: route, verb, request and response shapes with types and limits, status codes with their meaning, paging and ordering.
2. The backend task builds `contracts/openapi.json` (committed). Undeclared changes are review findings.
3. The frontend task runs `npm run api:types` and uses `components['schemas'][...]`; it never hand-writes a DTO or invents a field.
4. If the contract is wrong or missing something, stop and ask; the backend changes first.

## JSON conventions

| Concern | Backend (.NET) | Frontend (Angular) |
|---|---|---|
| Property names | camelCase (System.Text.Json default for web) | use as generated |
| Enums | `JsonStringEnumConverter` globally; OpenAPI emits string enums | generated string-literal unions; switch on the string, never on numbers |
| Ids | `Guid` | `string`; never parse or generate client-side ids for server entities |
| Instants (created, updated, due at) | UTC `DateTime` (UTC converter on the `DbContext`) or `DateTimeOffset`; serialized ISO 8601 with `Z` | arrives as `string`; display with `DatePipe` (user's local time zone); send `date.toISOString()` |
| Date-only (birthday, invoice date) | `DateOnly` -> `"2026-01-15"` | keep as `"yyyy-MM-dd"` string; never `new Date("2026-01-15")` (parsed as UTC midnight, shows the previous day west of UTC); convert with a shared date-only util |
| Money / decimals | `decimal` with `HasPrecision`; computed server-side | `number` for display only via `CurrencyPipe`/`Intl.NumberFormat`; never compute authoritative totals client-side |
| Nullability | nullable reference types are the truth (`string?` -> nullable in OpenAPI) | `T \| null` from the generated types; handle `null` explicitly; don't send `undefined` for required fields |
| Lengths and limits | FluentValidation rules (not visible in OpenAPI) | mirror the limits written in the task's acceptance criteria in form validators; the server stays the authority |

## Paging
- Request: `?page=1&pageSize=20` (1-based; `pageSize` max 100). Sorting, when a list allows it: `?sort=createdAt&dir=desc` with a server-side whitelist of sort fields.
- Response: `PagedResult<T>` = `{ items, page, pageSize, totalCount }`.
- Frontend: one shared paginator component bound to that shape; page state in the URL query string for lists users share or reload (`withComponentInputBinding()` + `input()`).

## Errors: ProblemDetails end to end
Every non-2xx response from the API is RFC 9457 ProblemDetails `{ type, title, status, detail?, traceId, errors? }`.

| Status | Meaning (backend) | Frontend handling |
|---|---|---|
| 400 | Malformed request / binding failure (a client bug) | generic error toast; log; no field mapping |
| 401 | Not authenticated / token expired | error interceptor: refresh once if the project has refresh tokens, retry the request once; otherwise or on failure log out and go to login with `returnUrl` |
| 403 | Authenticated but not allowed | permission-denied state on the page (not a toast); never retry |
| 404 | Not found **or not yours** (anti-enumeration) | not-found state for detail pages; for an action, a message and refresh the list |
| 409 | Conflict: invalid state transition, duplicate, concurrency | show `detail`, offer reload; keep the user's input |
| 422 | Validation failed; `errors` = `{ camelCaseField: [messages] }` | map each key onto the form control of the same name (`applyServerErrors`); unknown keys -> form-level message |
| 429 | Rate limited | "Too many attempts, try again in a moment"; disable the action briefly |
| 5xx / network (status 0) | Unexpected; details logged server-side only | error state with retry; show `traceId` in small text for support |

Shared helpers (frontend `core/api/`; introducing them is pattern-setting):

```ts
export interface ApiProblem {
  status: number;                         // 0 = network error
  title: string;
  detail?: string;
  traceId?: string;
  errors?: Record<string, string[]>;
}

export function toApiProblem(err: unknown): ApiProblem {
  if (err instanceof HttpErrorResponse) {
    const body = (typeof err.error === 'object' && err.error) ? err.error as Partial<ApiProblem> : {};
    return {
      status: err.status,
      title: body.title ?? (err.status === 0 ? 'Network error' : 'Unexpected error'),
      detail: body.detail,
      traceId: body.traceId,
      errors: body.errors,
    };
  }
  return { status: -1, title: 'Unexpected error' };
}

/** Puts 422 field errors on matching controls; returns a form-level message or null. */
export function applyServerErrors(form: FormGroup, problem: ApiProblem): string | null {
  if (problem.status !== 422 || !problem.errors) return problem.detail ?? problem.title;
  const unmatched: string[] = [];
  for (const [field, messages] of Object.entries(problem.errors)) {
    const control = form.get(field);
    if (control) {
      control.setErrors({ server: messages.join(' ') });
      control.markAsTouched();
    } else {
      unmatched.push(...messages);
    }
  }
  return unmatched.length ? unmatched.join(' ') : null;
}
```

The form template shows `control.errors?.['server']` next to the client-side messages. Backend field keys are the camelCase request property names, so form control names must equal request property names (nested: `items[0].name` -> `form.get('items.0.name')`, convert when the form has arrays).

## Authentication and authorization
- **Backend:** Identity issues a short-lived access JWT (e.g. 15 min) at login; claims `sub` (user id), roles, and nothing sensitive. Refresh tokens, if the project has them, are opaque, stored hashed server-side, rotated on use and sent as an `HttpOnly; Secure; SameSite=Strict` cookie scoped to the refresh endpoint. Policies on controllers; ownership in queries.
- **Frontend:** the access token lives in memory in an `AuthStore` (signals: `accessToken`, `user`, `roles`, `isAuthenticated`). The interceptor attaches it **only to requests for `API_BASE_URL`**. Never store refresh tokens in `localStorage`/`sessionStorage`. If the project already keeps the access token in `localStorage`, follow it but add a `Backlog` item about the XSS exposure.
- **401 refresh:** a single in-flight refresh shared by concurrent requests (one shared observable/promise); each failed request is retried once; a failed refresh logs out. The refresh call itself is excluded from the interceptor's retry.
- **Roles in the UI** (from a `/me` endpoint or token claims) drive guards and visibility only. Every role rule exists on the server too; QA checks both.
- Logout clears the store, cancels in-flight requests, and calls the server logout to revoke the refresh token if there is one.

## CORS, proxy and environments
- **Development:** Angular's dev server proxies `/api` to the backend (`proxy.conf.json` -> the HTTPS URL from `launchSettings.json`, `"secure": false` for the dev certificate), so the browser sees one origin and no CORS is needed. `API_BASE_URL` is `''` in development.
- **Production:** either served from the same origin (no CORS) or a named CORS policy with explicit origins from configuration (`Cors:AllowedOrigins`); never `AllowAnyOrigin()` together with credentials; only the methods and headers in use.
- `API_BASE_URL` is an `InjectionToken<string>` provided from the environment file; no URLs hard-coded in services.
- Nothing secret in `environment*.ts` (it ships to every browser).

## Running the full stack locally (QA and UI screenshots)
- Backend: `dotnet run --project <API project> --launch-profile https` with `ConnectionStrings__DefaultConnection` pointing at a `_qa_` database (see `dotnet-mariadb-stack`); seed users per role if the project has a seeder.
- Frontend: `npm start` (uses the proxy). Wait for both to answer before running Playwright.
- Stop both processes when done.

## Full-stack review/QA checklist
- Contract in the task == `contracts/openapi.json` == what the frontend calls (route, verb, params, body, statuses).
- Dates: instants carry `Z` in responses (check a real response, not the code); date-only fields are strings end to end; displayed in local time.
- Enums travel as strings; the frontend handles every value (an exhaustive `switch` or a lookup typed on the union).
- 422 errors appear next to the right fields; 403/404/409 have their own states; 5xx shows retry and `traceId`.
- Token only sent to the API origin; 401 handling does not loop; logout clears state.
- Role rules enforced on the server and reflected in guards; another user's data refused by the API, not just hidden.
- No CORS wildcard with credentials; no secrets in environment files.
