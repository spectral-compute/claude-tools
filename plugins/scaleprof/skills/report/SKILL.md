---
name: report
description: Save the current scaleprof performance investigation as a markdown report with findings, evidence and the exact commands and queries to re-run it. Use only when the user explicitly asks to save the investigation as a report file (or runs /scaleprof:report); never on your own initiative - suggest it instead.
argument-hint: "[output.md]"
---

# Writing a profiling report

> **Explicit request only.** Unless the user ran `/scaleprof:report`, check that they explicitly asked for this, and before acting tell them in one line that it writes a file; continue once they agree (an explicit request that already acknowledges this counts). Agreement to a `/scaleprof:improve` or `/scaleprof:try-repo` run that includes this step also counts. If they
didn't ask, offer it instead of running it.

Write the report to `$ARGUMENTS`, or `scaleprof-report.md` in the current directory if no path was given. Don't
overwrite an existing file without asking.

Build it only from what was measured in this conversation; re-run the query or summary (not the program) if a number isn't in the conversation
verbatim. Mark anything inferred as a hypothesis.

```markdown
# Performance report: <program>

<date> · GPU <arch, product if known> · SCALE <version> · command: `<command line>`

## Question
What the user wanted to know.

## Verdict
One paragraph: what limits performance, with the key numbers.

## Findings
Ordered by impact. Each: the observation, the numbers, the command or query that produced them, and whether it is
measured or a hypothesis.

## Recommendations
Ordered by expected gain, each with its expected effect and how to verify it.

## Caveats
Tool warnings, run-to-run spread, what wasn't measured, fairness issues in comparisons.

## Reproduce
The exact commands (environment setup, `scaleprof run ...`, `scaleprof summary ...`, `scaleprof-query ...`) and any
ad-hoc SQL, in a form that can be copied and run. Files: the profiles and traces used, with their paths.
```

Reports contain kernel names, paths and command lines from the user's program: they are for the user, and shouldn't
be uploaded anywhere unless the user does it themselves. Tell the user the path when done.
