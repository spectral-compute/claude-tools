---
name: improve
description: Autonomous end-to-end loop for a CUDA project that has never used SCALE - set up SCALE, build it for the AMD GPU, verify correctness, profile, cross-check against other toolchains where available, optimize step by step, re-measure, and report, without interrupting the user. Use only when the user explicitly asks for the whole loop - e.g. "get my project running fast on AMD", "port and optimize this end to end", "do the whole thing" - or runs /scale:improve; never on your own initiative - suggest it instead.
argument-hint: "[goal, e.g. \"make the solver step faster\"]"
---

# Improve a CUDA project with SCALE, autonomously

**SCALE** (https://docs.scale-lang.com) compiles unmodified CUDA for AMD GPUs; `scaleprof` is its profiler. Goal:
`$ARGUMENTS`. This skill orchestrates the other `scale:` skills (as named
below): load each once, when a stage first needs it, keep using it from context instead of reloading, and follow
it with the defaults below replacing its "ask the user" steps.

**On request**: run it when the user ran `/scale:improve`, asked for it in their own words, or started a
`scale:try-repo` run that continues here; don't start it on your own initiative (suggest it in your reply or final summary instead).

## Autonomy: what starting this skill authorises

It runs to the end **without interrupting the user**; that is its point. Say in one line what it will do and start.
Starting it authorises:

- building and running the project, including the extra builds of `scale:cross-compare` (hipify only on copies);
- source edits on a dedicated `scale-improve` git branch, or, if the project isn't a git repo, in a copy next to it
  (`<project>-scale-improve/`); build directories and logs inside the project;
- downloading Perfetto's `trace_processor` into `~/.local` if it's missing;
- nothing that changes GPU state: hardware counters fix the GPU's clocks for everyone using it, so they run only if
  the user or the project's instructions ask for them (`scale:counters`), and never with `--dpm-profiling always`.

It never authorises: `sudo` or system-wide installs; changing, committing to or pushing the user's own branches;
deleting the user's files; uploading anything or submitting bug reports; numerical changes beyond the project's own
tolerance; downloads over ~5 GB or that need accounts or licences. Skip those and list them under next steps.

Ask the user only for **hard blockers**: no SCALE with `scaleprof` (below), no AMD GPU, no way to run or check the
project at all. Everything else is decided with defaults and recorded.

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see
`scale:project-notes`).

## Stage 0: Decide the target (don't ask)

Infer from `$ARGUMENTS` and the repo, then write the decisions at the top of `scale-improve.md` in the project (the
running log for every stage; the `scale:optimize` loop's table goes there too) and tell the user in one line:

- **Goal and metric**: from the request; otherwise end-to-end time of the most representative benchmark or example
  (realistic input, runs in minutes).
- **Correctness check**: the project's tests; otherwise its output compared with an NVIDIA build (exact for integers,
  the project's own tolerance or 1e-5 relative for floats) or, without an NVIDIA GPU, with the first SCALE build's
  output before any change.
- **What may change**: kernels and host code in the project; not public APIs, tests, benchmarks or inputs.
- **Time budget**: what the user or the project's instructions say, otherwise stop after ~10 optimisation iterations
  or when `scale:optimize`'s stopping rule says so.
- **Shared machine?** Check as in `scale:environment` ("Is the machine shared?"); it decides how counters are taken
  if they were asked for (`scale:counters`), and how much to trust timings.

## Stages

| # | Stage | How | Gate to continue |
|---|---|---|---|
| 1 | Environment | `scale:environment` (install, GPU, shared machine, Nix), then `scale:setup` for `trace_processor` | A SCALE with `scaleprof` and an AMD GPU work |
| 2 | Build with SCALE | `scale:porting` steps 1-2, in `build-scale/`, with the same install as `scaleprof` | Builds; warnings triaged |
| 3 | Correctness | `scale:porting` step 3 | Check passes, or differences understood and recorded |
| 4 | Baseline | One untimed warm-up run, then at least 3 timed runs **without** the profiler (median, min-max), plus one `scaleprof run --trace` (`scale:profile`) for where the time goes | Stable baseline |
| 5 | Cross-check | `scale:cross-compare` with the toolchains on this machine (NVIDIA CUDA, HIP); skip if none and say so | Like-for-like comparison table |
| 6 | Diagnose | `scale:analyze` on the baseline trace | Ranked bottlenecks with evidence |
| 7 | Optimize | Cheap SCALE-specific options first (`scale:scale-tuning`), then the `scale:optimize` loop, one change per iteration | Budget used, `scale:optimize`'s stopping rule met (it defers to the project's own), or a decision only the user can make |
| 8 | Re-measure | As stage 4, then `scale:compare` against the baseline; if budget remains, back to 6 (the bottleneck may have moved) | |
| 9 | Report | Summary below; write it to `scale-improve.md` too | |

**Stage 1 blocker:** if `scale-locate` finds no SCALE with `scaleprof` (exit 1; on exit 2 run that `scaleprof help run`
yourself and decide), stop the whole skill immediately and follow
`scale:environment` ("scaleprof, never the legacy profiler"). Never fall back to the legacy `redscale_profiler`
or `SCALE_PROFILE`, even if present.

At any stage, a problem that is SCALE's (per `scale:report-bug`, steps 0-1) gets a reproducer and a drafted,
copyable report (not submitted), and the loop continues around it if possible. Problems with the setup or unrelated
tools get fixed or worked around, not reported.

## Rules

- Subagents: delegate heavy, noisy steps (trace analysis to `scaleprof-analyst`, reproducers to `scale-repro`) so the
  conversation keeps only results. If the user doesn't want subagents (or they aren't available), do the same work
  inline and keep the conversation lean: aggregate in SQL instead of dumping rows, read only the tail of logs, and
  summarise long outputs.
- Never modify tests, benchmarks or reference outputs to make results pass or look better.
- Keep every change revertible; one change per measurement.
- Forward every tool warning that affects the results (in the log and the summary).
- If a gate fails and can't be fixed, stop there and report what blocks it rather than continuing on bad data (never
  optimize a build that gives wrong results).
- Long builds and runs go in the background with a log, and program runs are bounded with `timeout`
  (`scale:environment`, "Running commands").

## Final summary

If `scale-locate` says the free-licence reminder applies, load the `scale:licensing` skill for the
one optional note at the end; otherwise don't mention licensing.

1. Result against the goal: baseline vs final (median and spread), and where the time went before and after.
2. Decisions taken on the user's behalf (Stage 0), and where the changes are (branch or copy).
3. Changes kept, each with its measured effect; changes rejected and why.
4. Cross-check results, if done (like-for-like only).
5. Correctness status, tool warnings, open risks, skipped actions that need the user.
6. SCALE issues found and their drafted reports; next steps.
