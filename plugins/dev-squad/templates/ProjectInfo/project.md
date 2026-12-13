# Project

## Product
<What it is, who it is for, the goal of the current phase.>

## Audiences and roles
| Audience | Role | Area of the app |
|---|---|---|

## Business rules and invariants
- <e.g. totals are computed server-side, status transitions, ownership rules>

## Open business decisions (agents must ask, never invent)
- <list>

## Out of scope for now
- <list>

## Workflow settings
- **Clear between tasks:** yes   <!-- yes: after each finished task the orchestrator stops until you type /clear and ask to continue. no: it carries on to the next task -->
- **E2E database:** default   <!-- default = <project>_qa_e2e on localhost. Another name must contain _qa_; qa-automation may reset it at any time -->
- **Auto-commit:** no   <!-- yes: the orchestrator commits each task when QA approves it (never pushes). Also move `Bash(git add:*)` and `Bash(git commit:*)` from `ask` to `allow` in .claude/settings.json, or every commit asks first. -->
