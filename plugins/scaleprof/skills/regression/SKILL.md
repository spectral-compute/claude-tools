---
name: regression
description: Find when and why a CUDA program on SCALE/AMD got slower - bisect project commits (git bisect) or SCALE versions/builds with a timed benchmark and a noise-aware threshold, then profile both sides to show what changed. Builds and runs the program many times. Use only when the user explicitly asks to find a performance regression, e.g. "it got slower after the update", "which commit made this slower", "bisect this slowdown", "was it the new SCALE version" (or runs /scaleprof:regression); never on your own initiative - suggest it instead.
argument-hint: "<good ref> <bad ref> [benchmark command]"
---

# Finding a performance regression

> **On request.** Run it when the user ran `/scaleprof:regression` or asked for it; don't start it on your own
> initiative (suggest it instead). Once requested, go ahead without asking for confirmation.

Arguments: `$ARGUMENTS` (good reference, bad reference, benchmark). Check `scale-core:project-notes` for the
benchmark, baselines and build commands; record the result there afterwards.

## 1. Pin down the regression

- **What changed**: project commits (two git refs), SCALE versions or builds (two installs from `scale-locate`), or
  build flags. Change one axis at a time.
- **Benchmark**: a command that runs in seconds to a minute and shows the slowdown; the metric (wall time, a phase,
  throughput).
- **Noise and threshold**: on the good side, one untimed warm-up then at least 5 timed runs; note median and spread.
  Confirm the bad side is slower by clearly more than that. Threshold: halfway between the two medians, and well
  above the spread. If the gap is within noise, stop and say there's no measurable regression.

## 2. Bisect

Write a step script in a scratch directory (not in the project) that builds, runs and decides:

```sh
#!/bin/sh
# exit 0 = good (fast), 1 = bad (slow), 125 = skip (doesn't build or run)
cmake --build build-bisect >build.log 2>&1 || exit 125
./build-bisect/app args >/dev/null 2>&1 || exit 125            # warm-up
t=$(for i in 1 2 3; do
    s=$(date +%s.%N); ./build-bisect/app args >/dev/null 2>&1; e=$(date +%s.%N)
    awk -v s="$s" -v e="$e" 'BEGIN { print e - s }'
done | sort -n | sed -n 2p)                                       # median of 3
awk -v t="$t" -v thr=<threshold> 'BEGIN { exit (t > thr) }'
```

- **Project commits**: use a separate worktree, never the user's working tree:
  `git worktree add ../<project>-bisect <bad>`, then in it `git bisect start <bad> <good>` and
  `git bisect run <step script>` (configure `build-bisect` once, inside `scaleenv`). Remove the worktree when done.
- **SCALE versions**: there are usually only a few installs; run the step script against each, in order, each in its
  own build directory and environment (`scale-core:environment`, "Running commands").
- Run it in the background with a log; bisecting takes many builds.

## 3. Explain it

Profile the last good and first bad versions (`scaleprof:profile`, `--trace`), compare them with `scaleprof-compare`
(`scaleprof:compare`), and explain the cause with `scaleprof:analyze`: which kernels, copies or syncs got slower, and
what in the change does that.

- A project commit: show the commit and the code that causes it, and suggest a fix (`scale:optimize`, from the
  `scale` plugin, if installed).
- A SCALE version: if it's severe (`scale-core:report-bug`, performance bugs), it's a SCALE performance regression
  worth reporting, with the two versions and the benchmark.

Report: the culprit (commit or version), before/after numbers with spread, what got slower, and the evidence.
