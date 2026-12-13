# T-000 — <short title>

- **Status:** todo   <!-- todo | in-progress | blocked | in-review | changes-requested | in-qa | qa-failed | in-e2e | e2e-review | e2e-changes | done -->
- **Area:** backend   <!-- backend | frontend -->
- **Milestone:** M1.1   <!-- the MILESTONES.md item this task belongs to -->
- **Pattern-setting:** no   <!-- yes = sets a precedent later tasks mirror (new pattern, shared/core change, dependency, schema decision); reviewed more strictly; ui-designer implements it when UI: yes -->
- **UI:** no   <!-- yes = needs approved design.md, screenshots and the ui-design skill -->
- **E2E:** no   <!-- yes = completes a user flow; qa-automation writes and runs Playwright tests after QA approves -->
- **Depends on:** none   <!-- e.g. T-001 -->
- **Created by:** techlead
- **Example to mirror:** <path of an existing file, or "junior picks the closest existing example">

## Scope
<What to do, in one concern. What is explicitly out of scope.>

## Files to touch
- <path> — <what changes>

## Docs to update
- <project docs this task must keep current, e.g. docs/API.md section, release notes; "none" if none>

## Contract  <!-- backend tasks define it; frontend tasks reference it. Standards: dev-squad:dotnet-angular-integration -->
<Route, verb, request and response fields (type, nullable, max length), status codes (201/204, 404 for another user's data, 409, 422 with the fields that can fail), paging and ordering. "n/a" if none.>

## Acceptance criteria
1. <criterion>
2. <criterion>
3. Negative: <invalid input / wrong owner or role / invalid transition ...>

## Tests required
- <success, validation failure, edge case, authorization/ownership>

---
<!-- Everything below is written by the agent named in each heading. Do not edit another agent's section. -->

## Implementation  <!-- junior (or senior / ui-designer for pattern-setting) -->
### Progress  <!-- tick as you go; next step always written here -->
- [ ] <step>
- Next: <next step>
### Questions for senior
### Round 1

## Review  <!-- senior; items as [Blocker|Should-fix|Nit] file:line - problem - required change -->
### Answers
### Round 1

## QA  <!-- qa-backend / qa-frontend; criteria PASS/FAIL with evidence, Attacks tried, failures -->
### Round 1

## E2E  <!-- qa-automation; criteria -> test name, results, spec files, failures tagged [frontend]/[backend] -->
### Round 1
