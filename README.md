# dev-squad

A Claude Code plugin with a ten-agent dev team for .NET + Angular projects (nine run the task loop; a security red-team agent runs only when you ask).

| Agent | Model | Job |
|---|---|---|
| `techlead` | claude-fable-5-1 | Plans: roadmap, milestones, backend and frontend tasks with API contracts; clarifies task scope. Reads only `ProjectInfo/` |
| `backend-senior` | claude-opus-5-5 | Reviews backend code (Blocker / Should-fix / Nit), answers the junior, records lessons |
| `backend-junior` | claude-sonnet-5-5 | Implements one backend task |
| `frontend-senior` | claude-opus-5-5 | Reviews frontend and designer code and screenshots (Blocker / Should-fix / Nit), answers the junior, records lessons |
| `frontend-junior` | claude-sonnet-5-5 | Implements one frontend task |
| `ui-designer` | claude-opus-5-5 | Writes the design direction, builds the design system (tokens, Syncfusion theme, admin shell, shared components) and pattern-setting UI |
| `qa-backend` | claude-sonnet-5-5 | Validates backend tasks with executed evidence and a recorded list of attacks (read-only on code) |
| `qa-frontend` | claude-sonnet-5-5 | Validates frontend tasks with executed evidence and a recorded list of attacks (read-only on code) |
| `qa-automation` | claude-sonnet-5-5 | Owns the Playwright suite: automates the user flows of `E2E: yes` tasks against the real app, API and its own e2e database (edits e2e tests only) |
| `security` | claude-opus-5-5 | **On request only.** Red-teams this project's own app (IDOR, injection, auth, XSS, mass assignment, misconfig), confirms findings with proof, reports remediation to the tech lead (read-only on code) |

## How they communicate

Claude Code subagents cannot call each other, so the main conversation is the orchestrator. A `SessionStart` hook injects `workflow/ORCHESTRATION.md` (routing + lifecycle). The agents' shared memory is the **host project's** `ProjectInfo/` folder:

```
techlead (BREAKDOWN) -> T-001 todo -> junior -> in-review -> senior (REVIEW) -> changes-requested -> junior ... -> in-qa -> QA -> (E2E: yes -> in-e2e -> qa-automation -> senior review) -> done | qa-failed
```

- All agents read `ProjectInfo/*.md` first; those files override the plugin's defaults.
- Tasks live in `ProjectInfo/tasks/T-NNN-slug.md` of the project using the plugin, never in the plugin.
- Full-stack features become two tasks linked by `Depends on`; the backend task carries the API `Contract`.
- Nothing is committed unless you ask, or set `Auto-commit: yes` in `ProjectInfo/project.md` so each task is committed when QA approves it (never pushed). A third review round, a blocked QA, or a business decision stops the loop and asks you.
- After each finished task the loop stops until you type `/clear` and ask to continue, which keeps the context small. Set `Clear between tasks: no` in `ProjectInfo/project.md` to run straight through.

## Install in a project

1. This repository is the marketplace (`douglassimaodev/ClaudeDevSquad`, marketplace name `dev-squad-marketplace`); nothing to publish. To also offer it from another marketplace, copy `plugins/dev-squad` there.
2. In the project, merge `plugins/dev-squad/templates/settings.snippet.json` into `.claude/settings.json` (registers the marketplace, enables `dev-squad@dev-squad-marketplace` and sets permissions).
3. Start Claude Code and run the `dev-squad:init-projectinfo` skill. It creates and pre-fills `ProjectInfo/`, merges the permissions into `.claude/settings.json` and checks the QA database login. Complete `project.md`.
4. Ask for a feature ("plan the partner approval screen"). The right agent starts automatically.

## QA test database

`qa-backend` creates a fresh MariaDB database per task (`<project>_qa_<taskid>`), applies all migrations, tests against it and drops it. It always connects to `localhost:3306` as user `root` / password `root` and only ever touches databases whose name contains `_qa_`. `qa-automation` uses one dedicated database, `<project>_qa_e2e`, which it keeps between runs and may reset, migrate and seed whenever it needs. No setup is needed beyond a running MariaDB with that login.

## Maintaining the plugin

- **Versioning is automatic.** Enable the hook once per clone: `git config core.hooksPath .githooks`. Every commit that changes `plugins/dev-squad/` without a manual bump increments the patch version in `plugin.json` and `marketplace.json` and moves the `Unreleased` notes in `CHANGELOG.md` under it. For minor/major: `node scripts/bump-version.mjs minor` (or `BUMP=minor git commit ...`).
- **CI** (`.github/workflows/plugin-ci.yml`) on pull requests: validates the manifest, fails if plugin files changed without a version bump, and runs the eval suite when the `ANTHROPIC_API_KEY` repository secret is set (about $2 per run, capped at $5).
- **Evals locally:** see `plugins/dev-squad/evals/README.md`. `routing`/`resume` evals check dispatch; `quality` evals seed a defect and check the reviewer catches it. Re-run them after changing agents or skills.

## Skills

- `dev-squad:dotnet-mariadb-stack` — backend agents (.NET latest LTS, EF Core + MariaDB, layered architecture, ProblemDetails); reference code in `references/`
- `dev-squad:angular-stack` — frontend agents (Angular latest stable, signals, zoneless-ready, no leaks, reusability); reference code in `references/`
- `dev-squad:dotnet-angular-integration` — every agent that touches the API boundary (contract flow, JSON/date/enum rules, paging, error handling, auth, CORS/proxy)
- `dev-squad:ui-design` — frontend agents and ui-designer (design direction, admin patterns, Syncfusion theming, screenshot loop)
- `dev-squad:playwright-e2e` — qa-automation and qa-frontend (what to automate, setup, locators, per-test data and login, flaky triage); reference code in `references/`
- `dev-squad:init-projectinfo` — scaffolds `ProjectInfo/`

## Notes

- If a project also enables `team-workflow`, disable one of them: both inject a dispatcher at session start.
- Automatic triggering relies on the agents' `description` fields plus the injected routing rules; the orchestrator (main conversation) remains responsible for starting the next step.
