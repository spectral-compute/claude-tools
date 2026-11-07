---
name: improve
description: End-to-end loop for a CUDA project that has never used SCALE - set up SCALE, build it for the AMD GPU, verify correctness, profile, cross-check against other toolchains where available, optimize step by step, re-measure, and report. Builds, runs and edits the project, so only on the user's request.
argument-hint: "[goal, e.g. \"make the solver step faster\"]"
disable-model-invocation: true
---

# Improve a CUDA project with SCALE, end to end

Goal: `$ARGUMENTS`. This skill orchestrates the plugin's other skills; read each one when its stage starts and follow
it. Keep the user informed with one line per stage, and keep a running log in `scale-improve.md` in the project
(stages done, commands, key numbers, decisions).

## Stage 0: Agree on the target (ask, briefly)

Before running anything, settle with the user in one round of questions, proposing defaults from the repo:

- **Goal and metric**: what should get faster (end-to-end time, a phase, throughput) and the command and input that
  measure it. Look for benchmarks, examples and tests in the repo to propose one.
- **Correctness check**: the project's tests, or a reference output compared within a tolerance.
- **What may change**: build flags only, kernels, algorithms, public APIs; whether numerical results may change.
- **Limits**: time budget; whether other users share the GPUs (no counters/clock changes then); git branch to work
  on (default: create `scale-improve`, never commit to the user's branch without asking).

## Stages

| # | Stage | How | Gate to continue |
|---|---|---|---|
| 1 | Environment | `setup` skill (SCALE, GPU, `trace_processor`) | `scaleprof` and an AMD GPU work |
| 2 | Build with SCALE | `porting` skill, stage 1-2, in `build-scale/` | Builds; warnings triaged |
| 3 | Correctness | `porting` stage 3 | Tests/reference pass, or the user accepts known differences |
| 4 | Baseline | `profile` skill: 3 runs of the benchmark, one with `--trace` | Stable baseline (median, spread) |
| 5 | Cross-check (optional) | `cross-compare` if NVIDIA CUDA or HIP is available on this machine; otherwise skip and say so | Table of like-for-like comparisons |
| 6 | Diagnose | `analyze` skill on the baseline trace | Ranked list of bottlenecks with evidence |
| 7 | Optimize | `optimize` loop (and `scale-tuning` for cheap SCALE-specific wins first), one change per iteration | Goal met, two iterations without gain, or a decision needed |
| 8 | Re-analyze | `profile` + `compare` against the baseline, then `analyze` again if time remains: the bottleneck may have moved; loop back to 7 | |
| 9 | Report | Summary below, and offer `/scaleprof:report` | |

At any stage, a problem that is SCALE's (confirmed per `report-bug`, step 0 and 1) gets a reproducer and a
copyable report, and the loop continues around it if possible. Problems with the user's setup or unrelated tools get
fixed, not reported.

## Rules

- Stop and ask before: editing source (show the planned change first time; after the user agrees to the approach,
  continue the loop without asking each time unless they want that), changing numerical behaviour, collecting
  counters or changing GPU clocks, downloading tools, anything outside the project directory, and committing.
- Never modify tests, benchmarks or reference outputs to make results pass or look better.
- Keep every change revertible (the branch), each optimization a separate commit only if the user wants commits.
- Forward every tool warning that affects the results.
- If a stage's gate fails and can't be fixed, stop the loop there and report what blocks it, rather than continuing on
  bad data (e.g. never optimize a build that gives wrong results).

## Final summary

1. Result against the goal: baseline vs final (median and spread), and where the time went before and after.
2. Changes kept, each with its measured effect; changes rejected and why.
3. Cross-check results, if done (like-for-like only, see `cross-compare`).
4. Correctness status, tool warnings, open risks.
5. SCALE issues found and their report status; next steps.
