---
name: angular-stack
description: Frontend stack reference for the dev-squad frontend agents - Angular (latest stable) with TypeScript strict, standalone components, signals, zoneless-ready OnPush, SCSS, best practices, zero memory leaks (every observable/listener/timer torn down) and component reusability, with reference code for pages, components, API services, interceptors and tests. Load before planning, implementing, reviewing or testing frontend work. ProjectInfo/ overrides anything here.
---

# Frontend stack: Angular (latest stable)

Defaults derived from a reference project (TradesApp: Angular 22, signals, standalone, SCSS, Syncfusion, Vitest, Playwright). **If `ProjectInfo/conventions-frontend.md` or `architecture.md` says otherwise, the project wins, and so does the project's existing code.** Read the real versions and commands yourself first: `package.json` (versions, `scripts` for build/lint/test/e2e/start) and `angular.json`. No conventions file is required. A new project uses the latest stable Angular major; an existing project keeps its major unless a task says to upgrade. Use the APIs of the installed version, not older idioms from memory; when unsure, check the project's own code or the Angular docs for that version. APIs still marked experimental/developer-preview in the installed version are not used without a pattern-setting task.

**Reference code** (read the one you need, when you need it):
- `references/frontend-patterns.md` - page container with load state, presentational component, feature API service, manual subscription done right, interceptor, typed form with server errors.
- `references/frontend-tests.md` - component test, leak test, service test. End-to-end tests: skill `dev-squad:playwright-e2e`.
- The .NET <-> Angular wire rules (errors, paging, dates, enums, auth, CORS, proxy) are in the skill `dev-squad:dotnet-angular-integration`. Visual rules and Syncfusion theming are in `dev-squad:ui-design`.

Juniors: read the references when the task has no `Example to mirror` or is the first of its kind; existing project code always wins over them.

## Stack
- **Angular latest stable**, **TypeScript strict** (`strict`, `noImplicitOverride`, `noPropertyAccessFromIndexSignature`, strict templates), **SCSS**.
- **Standalone components only** (no NgModules unless the project still has them). Built-in control flow (`@if`, `@for` with `track`, `@switch`, `@defer`, `@let`), not `*ngIf`/`*ngFor`.
- **Signals first:** `signal`, `computed`, `linkedSignal`, `effect` (sparingly), `input()`/`input.required()`, `output()`, `model()`, `viewChild()`, `inject()`; `toSignal`/`toObservable` at the RxJS boundary.
- **Change detection:** recent Angular majors default to **zoneless**. Write every component as if zoneless: state that the template reads lives in signals (or the `async` pipe), never in plain fields mutated from callbacks, `setTimeout` or subscriptions. `ChangeDetectionStrategy.OnPush` on every component unless the project's schematics/lint config say otherwise. No `ChangeDetectorRef.detectChanges()`/`markForCheck()` patches to "make it update": that means the state is not a signal.
- **Forms:** typed reactive forms (`FormControl<T>` with `nonNullable: true`, `FormGroup<{...}>`) are the default. Signal forms only if the installed version marks them stable and the project already uses them. Never mix both in one feature. Never template-driven `ngModel` forms for business data.
- UI library per project (default Syncfusion, see `ui-design` section 5): use its Angular components through the project's wrapper components and theme tokens; don't mix a second UI library. Syncfusion needs its licence key registered once at bootstrap (`registerLicense` from `@syncfusion/ej2-base`, key from the environment/build config, never hard-coded in a component).
- **i18n:** use the project's mechanism (Angular i18n, Transloco, ngx-translate...). If the project has none, user-visible strings stay in templates, but shared components take every string as an input; adding an i18n library is a pattern-setting decision.
- Tests per project (reference: Vitest via `ng test`; Playwright for e2e).

## Memory leaks: the non-negotiable rule
**Every subscription, listener, timer and resource must be released when the owner is destroyed. A reviewer or QA finding an unreleased one is a blocking finding.**

Preferred order:
1. **Don't subscribe.** Bind with the `async` pipe in templates, or convert to a signal with `toSignal(obs$)` (auto-unsubscribes; provide `initialValue`). Use `toObservable(signal)` for the reverse, `outputFromObservable()` to expose a stream as an output.
2. **HTTP calls** complete on their own, but still cancel on teardown when the result targets a destroyed view: pipe through `takeUntilDestroyed(this.destroyRef)`, or drive them through `switchMap` inside a `toSignal`.
3. **Manual `subscribe`** (event streams, `valueChanges`, route params, `fromEvent`, `interval`, websockets) must end the pipe with `takeUntilDestroyed()` (the last operator, right before `subscribe`). Inside the constructor/field initializer `takeUntilDestroyed()` needs no argument; anywhere else pass `inject(DestroyRef)` captured as a field.
4. **Never leave a bare `.subscribe()` on a long-lived or infinite observable.** No `Subscription` fields without an `ngOnDestroy`/`DestroyRef.onDestroy` that unsubscribes. No `takeUntil(subject)` boilerplate when `takeUntilDestroyed` works.
5. **Other resources:** `addEventListener` / `renderer.listen` (call the returned unlisten, or use `host` bindings/template events), `setTimeout`/`setInterval`/`requestAnimationFrame` (clear them via `DestroyRef.onDestroy`), `IntersectionObserver`/`ResizeObserver`/`MutationObserver` (`disconnect()`), third-party widgets and charts (call their `destroy()`), `effect()` with cleanup (`onCleanup`), object URLs (`URL.revokeObjectURL`), `Renderer2` listeners, `fromEvent(window|document, ...)`.
6. **Services:** root services that hold subscriptions or `Subject`s must clean up (`DestroyRef` / `ngOnDestroy`); `BehaviorSubject`s exposed publicly via `.asObservable()`, completed when the service is destroyed if it is not root-singleton. Prefer signals for state.
7. **Components must not leak through closures or statics:** no component instances stored in services, no module-level arrays of callbacks, no unbounded caches.
8. **Guards/resolvers/interceptors** return observables that complete; never leave inner subscriptions open.

Review heuristic: grep the diff for `.subscribe(`, `Subscription`, `Subject`, `interval`, `timer`, `fromEvent`, `addEventListener`, `setInterval`, `setTimeout`, `requestAnimationFrame`, `new .*Observer`, `.valueChanges`, `.events`, `.queryParams`, `.paramMap`, `createObjectURL`, `effect(`, and prove each is torn down.

## RxJS rules
- Flatten with `switchMap` (latest wins), `exhaustMap` (ignore while busy, e.g. submit), `concatMap` (ordered), `mergeMap` only with a stated reason. Never nest subscribes.
- Always handle errors (`catchError` returning a safe value or surfacing an error state); an unhandled error kills the stream, and an error inside an outer stream ends it for good, so catch **inside** the `switchMap`.
- Debounce/`distinctUntilChanged` user-typed searches. Avoid `shareReplay` without `{ bufferSize: 1, refCount: true }`.
- Types on everything; no `any`, no `as` casts to silence the compiler, no `@ts-ignore`/`@ts-expect-error` without a reason comment. Use `unknown` and narrow.

## Reusability
- Before creating a component, search `shared/` and the feature for an existing one; extend it via inputs/outputs/content projection (`ng-content`, `ng-template` outlets, `contentChild`) instead of copying.
- **Extract to `shared/`** (or the project's equivalent) when the same UI or logic is needed by a second feature: presentational ("dumb") components with `input()`/`output()` and no service calls; containers/pages own data fetching.
- Keep components small and single-purpose (a template over ~150 lines or a class over ~200 lines is a smell); move logic out of the component into services, pure functions or utilities; move repeated template logic into pipes or directives.
- Shared components must be generic: no feature-specific models, no hard-coded copy (inputs or i18n), styling via the project's design tokens and CSS variables, accessible by default (labels, roles, keyboard, focus).
- Don't over-abstract: a component used once stays in its feature. Extract on the second real use, not speculatively. Don't add a shared component without a task saying so or a senior's approval when it changes the shared API.
- Typed API models come from the generated `api-types.ts`; a single feature API service per resource wraps `HttpClient`; components never call `HttpClient` directly.
- The standard screen states (loading skeleton, empty, error with retry, permission denied) are shared components; every page uses them instead of hand-rolling markup.

## Other best practices
- **Folders:** `core/` (singletons: auth, interceptors, layout, config, API base, generated types), `shared/` (reusable UI, pipes, validators, utilities), `features/<area>/...` (lazy-loaded routes by audience/role, pages + feature API services + models).
- **Routing:** lazy-load feature routes (`loadComponent`/`loadChildren`), functional guards and resolvers, role guards per area; route params bound with `withComponentInputBinding()` and `input()` rather than subscribing to `ActivatedRoute`; UI hiding is not security.
- **Forms:** validators reused from a shared validators file and mirroring the backend limits in the task; show validation messages on touched/submit; disable submit while busy (`exhaustMap` or a busy signal); map server 422 errors onto controls (see the integration skill); unsaved-changes guard on long forms.
- **State:** signals in components and feature services; no global store unless the project has one. Derived state is `computed`, not duplicated and synced with `effect`.
- **Performance:** `track` by a stable id in every `@for`, `@defer` for heavy below-the-fold UI (grids, charts), `NgOptimizedImage`, no function calls or heavy getters in templates (use `computed` or pure pipes), no heavy work in `effect`.
- **HTTP:** functional interceptors for auth/errors (`provideHttpClient(withInterceptors([...]))`); never put tokens in URLs; attach the token only to the API's own base URL; handle 401/403/404/409/422/5xx distinctly.
- **Templates:** no `innerHTML` with untrusted data (never `bypassSecurityTrust*` without a security note), accessible markup (labels, `aria-*`, focus management, contrast), responsive layout mobile-first, `type="button"` on non-submit buttons.
- **Style:** SCSS with the project's tokens; component-scoped styles; no `::ng-deep`/`!important` unless the third-party library leaves no alternative, and then isolated and commented.
- **Config:** environment files, `API_BASE_URL` injection token; no secrets in the bundle (everything in it is public).
- **Naming:** follow the project's file/class naming (e.g. `job-detail.ts` / `JobDetailPage`); one component per file; outputs never named after native DOM events (`select`, `change`, `click`).

## API contract (generated types, never hand-written)
- The backend commits `contracts/openapi.json` (repo root). The frontend generates TypeScript types from it with **`openapi-typescript`** into `src/app/core/api/api-types.ts` via an npm script, e.g. `"api:types": "openapi-typescript ../contracts/openapi.json -o src/app/core/api/api-types.ts"`. The generated file is committed and never edited by hand.
- Setting this up (dev dependency, script, typed helpers in the API service) is a **pattern-setting** task. After that, feature services type requests and responses with the generated types (`components['schemas']['NoteDto']`, `paths['/api/v1/notes']['get']`...) instead of hand-written interfaces that duplicate the backend. Hand-written view models are fine when they map from generated types.
- Every frontend task that consumes a changed endpoint runs `npm run api:types` first; if the spec lacks what the task needs, stop and ask (the backend task must change first). Never invent an endpoint or field.

## Testing rules
- Test behaviour, not implementation: rendered output, emitted outputs, service calls, guard decisions, form validation, error/empty/loading states. Query the DOM by role/label/text or `data-testid`, not by CSS class or component internals. Shapes in `references/frontend-tests.md`.
- **Leak tests:** for components with subscriptions/timers/listeners, destroy the fixture and assert the stream no longer emits/handlers are removed (e.g. a spied `Subject.observed` is false, timers cleared with fake timers).
- Mock services with the project's tooling; HTTP through `provideHttpClientTesting()` + `HttpTestingController` (with `verify()`), never real HTTP. Fake timers instead of real waits.
- Cover each acceptance criterion plus its negative case (invalid input, API error, empty data, unauthorized role). No placeholder tests, no `.skip`/`xit`, never weaken an assertion to make a test pass.
- Commands come from `ProjectInfo` (reference: `npm run build`, `npm run lint`, `npm test`, `npx playwright test`).

## Review / QA checklist
- Every observable/subscription/listener/timer/observer torn down (see grep list above), with `takeUntilDestroyed`, `async`, `toSignal` or `DestroyRef`.
- Standalone + OnPush + signals; template state is signal-based (zoneless-safe); `@for` has `track`; no `any`/unchecked casts; strict templates compile.
- Errors caught inside flattening operators; submit protected against double clicks.
- Existing shared component reused or properly extracted; no duplicated markup/logic; shared state components used.
- All screen states (loading, empty, error, success, permission denied); validation messages incl. server 422 mapping; responsive; keyboard and focus; labels.
- API calls typed with the generated `api-types.ts`; `npm run api:types` leaves no diff (types are current); errors handled per status; dates and enums handled per the integration skill.
- Route guards and roles correct; token only sent to the API; no secrets; no unsanitized HTML.
- Build, lint and tests green; no new console errors/warnings.
