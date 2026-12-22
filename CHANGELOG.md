# Changelog

All notable changes to the `dev-squad` plugin. Write notes under **Unreleased** as you go; on commit, `.githooks/pre-commit` bumps the version (patch by default) and moves them under the new version. For a minor or major bump run `node scripts/bump-version.mjs minor|major` before committing (or commit with `BUMP=minor`).

## [Unreleased]

### Changed
- Every agent is started with its display name at the front of the task title (`Douglas TechLead`, `Mak J-BE`, `Jean J-FE`, otherwise the agent name), so viewers such as Pixel Agents can tell them apart.

## [0.5.0] - 2026-12-13

### Added
- Agent `qa-automation` (Sonnet 5.5): owns the Playwright end-to-end suite. Sets it up once per project, automates the user flows of tasks marked `E2E: yes`, runs them against the real app and API on its own persistent database (`<project>_qa_e2e`, reset whenever needed), and reports product bugs. Its tests are reviewed by the backend or frontend senior (by task area) before the task is `done` (statuses `e2e-review` / `e2e-changes`). Never changes application code. Also available on request ("write e2e tests for login").
- Skill `playwright-e2e` with reference code (setup/config, fixtures, login, flow, refusal and failure specs, page object, flaky triage).
- Task statuses `in-e2e`, `e2e-review`, `e2e-changes`, task field `E2E: yes|no` and task section `E2E`; eval `route-automate-e2e`.

### Changed
- **One task per conversation by default:** after a task is `done` the orchestrator stops until the user types `/clear` and asks to continue. Existing projects get this too; set `Clear between tasks: no` in `ProjectInfo/project.md` to keep the old behaviour.
- `techlead` marks the task that completes a user flow `E2E: yes`; QA agents hand those to `qa-automation` instead of closing them.
- Playwright conventions moved from `angular-stack` to `playwright-e2e`.

## [0.4.0] - 2026-12-07

### Added
- Agent `security` (Opus 5.5): an on-request red team for the project's own app. It is never started automatically — only when the user asks to security-test / pentest / "try to hack" / audit / threat-model. It attacks a local instance (fresh `_qa_` database, dropped after) or a user-named local/staging target, confirms vulnerabilities with proof-of-concept evidence (no exfiltration, no DoS, never production or third-party hosts), is stack-aware (IDOR/ownership, EF/SQL injection, JWT/Identity, XSS, mass assignment, CORS/CSRF, secrets, misconfig), and writes a remediation report to `ProjectInfo/security/` plus `Backlog` lines for the tech lead to triage into fix tasks. Read-only on code; never commits.
- Skill `dotnet-angular-integration`: the wire between API and SPA (contract flow, camelCase/string enums/UTC dates/DateOnly/decimals, paging envelope, ProblemDetails status handling and 422-to-form mapping with `toApiProblem`/`applyServerErrors`, JWT/refresh flow, CORS and dev proxy, full-stack checklist).
- Reference code loaded on demand: `dotnet-mariadb-stack/references/` (controller, service, validator, repository, entity and `AppUser` configuration, UTC `DateTime` converter, exception handler, `Program.cs`; unit and integration test shapes) and `angular-stack/references/` (load state, API service, page container, presentational component, leak-free subscriptions, typed form with server errors, interceptor, routes; component, leak, service and Playwright test shapes).
- Seniors rank findings **Blocker / Should-fix / Nit**; only blockers and should-fix items request changes. From round 2 they verify previous items and review only changed code, so review loops converge.
- QA agents attack the change with an explicit list (ownership, auth, boundaries, mass assignment, state, paging, contract; access, forms, network, data, keyboard, leaks) and record `Attacks tried`.
- Juniors get a "How you work" section (no gold-plating, ask early, never silence warnings or tests, self-review against the checklist).
- Tech lead: task sizing rules and contract standards; loads `dotnet-angular-integration`.
- Quality evals `quality-review-frontend-leak` and `quality-review-backend-ownership` (seeded defects the reviewer must block). CI runs only `routing`/`resume` evals.

### Changed
- `dotnet-mariadb-stack`: ProblemDetails errors, paging, `TimeProvider`, options validation, Serilog templates, async and nullability rules, MariaDB `DateTimeKind.Unspecified` fix, utf8mb4 index limits, FluentAssertions v8 licence caution; fixed the Swashbuckle contradiction (built-in OpenAPI by default).
- `angular-stack`: zoneless-ready state rules, forms decision, Syncfusion licence registration, i18n default, `withComponentInputBinding`, stricter typing and testing rules.
- Agents point to the skills instead of repeating the stack description in every file.

### Fixed
- ORCHESTRATION.md, README, task and milestone templates and the `route-plan-feature` eval still described seniors as planners after `techlead` was added in 0.3.3; routing, lifecycle, CLARIFY flow and team table now match the agents.

## [0.3.3] - 2026-11-14

### Changed
- agents/backend-senior.md
- agents/frontend-senior.md
- agents/techlead.md

## [0.3.2] - 2026-11-13

### Added
- Settings snippet sets `autoUpdate: true` on `dev-squad-marketplace`, so Claude Code refreshes the plugin at every startup. `merge-settings.mjs` now adds missing keys to an existing marketplace entry (never changes keys the project set).

## [0.3.1] - 2026-11-13

### Added
- Opt-in `Auto-commit: yes` (*Workflow settings* in `ProjectInfo/project.md`): when QA approves a task, the orchestrator commits that task's files by path with the suggested message. It never pushes and never uses `--no-verify`. `init-projectinfo` asks for it and moves `git add`/`git commit` to `allow` when enabled.

## [0.3.0] - 2026-11-13

### Added
- Milestones: `ProjectInfo/MILESTONES.md` (milestone -> item -> tasks, quality gate per milestone, backlog). Seniors plan against an item and write the task ids there; the orchestrator ticks items and reports where the plan stands on resume; "continue" picks the next open item.
- Task template: `Milestone:` and `Docs to update` fields; juniors update the listed docs.
- `ProjectInfo/README.md`: *Other project documents* table for docs that live outside `ProjectInfo/`.
- `init-projectinfo`: migration step for projects coming from another workflow (plan, work in flight, lessons, decisions, settings).

### Fixed
- Plugin repository path example in ORCHESTRATION.md (`C:\dev\ClaudeAgent`).

## [0.2.2] - 2026-11-13

### Added
- `dotnet-mariadb-stack`: Identity tables are never modified; extra user data goes in an `AppUser` table sharing the Identity user Id (stack rule + review/QA checklist line).

## [0.2.1] - 2026-11-13

### Changed
- QA scratch database login is now `root`/`root` (was `localhost`/`localhost`); no one-time user setup needed. Agents still only create/drop `_qa_` databases.

## [0.2.0] - 2026-11-13

### Added
- `ui-designer` agent (Opus) and `ui-design` skill: approved `ProjectInfo/design.md` before any UI, design tokens, admin-template patterns, Syncfusion theming, screenshot look-and-critique loop.
- QA backend creates and drops a per-task scratch MariaDB database (`<project>_qa_<taskid>`, login `localhost`/`localhost`, grant limited to `%_qa_%`).
- OpenAPI contract: build-time `contracts/openapi.json` from the backend, `openapi-typescript` types for the frontend, checked by QA.
- Session resume from `ProjectInfo/tasks` status and per-task `Progress` checkpoints.
- Suggested commit message per approved task.
- One-step setup in `init-projectinfo`: merges permissions into `.claude/settings.json`, warns about `team-workflow`, checks the QA database login.
- Lessons scoped `project` / `stack`; stack lessons offered for promotion into the plugin skills.
- Eval suite (`plugins/dev-squad/evals`) for agent routing and resume, run in CI on pull requests.
- Auto version bump on commit (`.githooks/pre-commit`, `scripts/bump-version.mjs`) and this changelog.

### Changed
- Backend stack: .NET latest LTS, EF Core 10 with Oracle `MySql.EntityFrameworkCore` (MariaDB compatibility verified per migration); detection of versions and commands from the code.
- Frontend stack: Angular latest stable, memory-leak and reusability rules.
- Stack conventions moved from per-project files to plugin skills; `ProjectInfo/conventions-*.md` are optional overrides.
- Models pinned: seniors and designer `claude-opus-5-5`, juniors and QA `claude-sonnet-5-5`.
- Wider permissions in the settings snippet (migrations, `dotnet run`, Playwright, scoped QA database commands).

## [0.1.0] - 2026-11-13

### Added
- Six agents: backend/frontend junior, senior/tech lead, QA. Orchestration via `SessionStart` hook and `ProjectInfo/tasks` files.
- `dotnet-mariadb-stack` and `angular-stack` skills, `init-projectinfo` skill, ProjectInfo templates.
