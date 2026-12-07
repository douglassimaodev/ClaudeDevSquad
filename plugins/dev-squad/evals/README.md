# dev-squad evals

Two kinds of cases:
- **`routing` / `resume`** - natural requests start the right agent, juniors are not started for planning/design work, and a new session resumes open tasks. Cheap; CI runs these.
- **`quality`** - a fixture seeds known defects (an unreleased subscription and uncleared interval in Angular; a missing ownership filter, mass assignment and an `AspNetUsers` migration in .NET) and LLM graders check that the senior's review catches them as blocking. More expensive; run them locally after changing an agent prompt or a stack skill, and compare with the previous report.

Run from `plugins/dev-squad` (scaffold scripts create a small ProjectInfo/ and code in each run's empty workspace):

```
claude plugin eval . --scaffold --tag routing resume --ablation none   # cheap, while iterating
claude plugin eval . --scaffold --tag quality --runs 2                 # reviewer quality, with a no-plugin baseline
claude plugin eval . --scaffold --runs 2 --max-cost-usd 10             # everything
```

The `tool_used: Agent` graders count the dispatch only; agents may not finish their work within the case's turn limit, which is fine for routing cases. Quality cases allow more turns and ask for the review in the reply (their snapshot is read-only). Results go to `evals/results/` (git-ignored).

When adding a quality case, seed one or two defects the skills explicitly call blocking, plus a secondary one, and grade the blocking ones strictly and the secondary one separately, so a regression in either shows up.
