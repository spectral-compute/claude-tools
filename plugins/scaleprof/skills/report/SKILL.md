---
name: report
description: Save the current scaleprof performance investigation as a markdown report with findings, evidence and the exact commands and queries to re-run it.
argument-hint: "[output.md]"
disable-model-invocation: true
---

# Writing a profiling report

Write the report to `$ARGUMENTS`, or `scaleprof-report.md` in the current directory if no path was given. Don't
overwrite an existing file without asking.

Build it only from what was measured in this conversation; re-run a command if a number isn't in the conversation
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
