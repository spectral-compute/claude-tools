---
name: counters
description: Collect AMD GPU hardware counters for chosen kernels with scaleprof. Use only when the user, or the project's own instructions, explicitly ask for hardware counters or the measurements they give - e.g. "collect counters for this kernel", "what's the L2 hit rate", "measure achieved occupancy", "how much memory traffic does it do" - or the user runs /scale:counters. A counter command written in the project's instructions counts as asking, and so does a request to optimise performance on a machine nobody else is using; otherwise suggest it instead.
argument-hint: "<kernel-regex> <program> [args...]"
---

# Hardware counters with scaleprof

> **On request only.** Run it when the user ran `/scale:counters`, asked for it (directly or in the project's own
> instructions, e.g. its `CLAUDE.md`), or asked for counters as part of a `/scale:improve` or `/scale:try-repo` run.
> A counter command written in the project's instructions is such a request: when you need to know what limits a
> kernel, run that command as written (it usually goes through the project's lock) without waiting to be asked again.
> On the user's own machine, a request to optimise performance is one too. On a shared or unclear machine with no such
> instruction, a general request to improve or profile something isn't: suggest counters in your reply or final
> summary instead. Counters fix the GPU's clocks for everyone using it, so say that in one line.
> Once requested, go ahead without asking for confirmation. On a shared machine, see "Is the machine shared?" below.

Arguments: `$ARGUMENTS`: the first is a regular expression for the kernels to count (matched against demangled
names), the rest is the program and its arguments. If the kernels are missing, take the ones with the most GPU time
from an existing profile, and say which.

**Needs a SCALE with `scaleprof`**: check with `scale-locate` (rules in `scale:environment`). Never
use the legacy `redscale_profiler` or `SCALE_PROFILE`, even if present; if no install has `scaleprof`, stop and tell
the user (update instructions in `scale:environment`).

`scaleprof` is in SCALE's `bin/` (default `/opt/scale/bin`); if it isn't on PATH, use the full path or prefix the
command with `source /opt/scale/bin/scaleenv <gfx-arch> && ` (each shell command starts with a fresh environment).

## What to mention in one line when collecting

- A counter run gives **no timings**: counted kernels run alone (serialised with all other GPU work), take tens of µs
  longer and run at fixed clocks. Take timings only from runs without counters.
- Counters are **GPU-wide**: work from other processes on the same GPU is counted too.
- Whenever counters are read (`--counters` or `--sample-counters`), `scaleprof run` fixes the GPUs' clocks for the
  whole run (`--dpm-profiling auto`), so counter values are comparable between runs. That can slow down **every
  program on those GPUs**, including other users' jobs (shared machines: see below). Never use
  `--dpm-profiling always`; `--dpm-profiling never` avoids it, but on **GFX11 and later** (RDNA3/RDNA4, e.g. gfx1100,
  gfx1201) most counters then read 0 (scaleprof warns), and elsewhere values vary with the clocks.
- A program whose kernels wait for kernels on other streams without events (spin-waiting on flags) can hang when its
  kernels are serialised. If it hangs, stop it and narrow `--kernel-name`.

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see
`scale:project-notes`), unless you're about to stop because there's no `scaleprof`.

## Is the machine shared?

Check as in `scale:environment` ("Is the machine shared?").

- **The user's own machine**: mention the clock and serialisation effects in one line and go ahead; no confirmation
  needed.
- **Shared or unclear, and the user or the project's instructions asked for counters**: collect them; that request
  is the agreement. `scaleprof` doesn't take a lock or wait for the GPU, so arrange that nothing else is using it
  yourself: if the project's instructions or the machine name a lock, queue or reservation, use it for the counter run
  and never go around it. Keep runs short (`--kernel-name`, `--launch-count`). Counters are GPU-wide, so check what else
  is on the GPU just before (`amd-smi process` or `rocm-smi --showpids`) and say so beside the values. Use
  `--dpm-profiling never` only if the instructions say others' work must not be slowed (on GFX11+ most counters then
  read 0).
- **Shared or unclear, and nobody asked**: don't collect; suggest it, with the command, in the summary.

## Collect

```sh
scaleprof counters                 # the sets and counters this GPU has
scaleprof counters -d | grep -A3 '<name>'   # one counter's description (the full list is long)
# `scaleprof counters <arch>` for another GPU
scaleprof run -o ctr.scaleprof --trace --counters basic --kernel-name '<regex>' --launch-skip 1 --launch-count 5 ./app args...
scaleprof summary --brief -I '<regex>' ctr.scaleprof   # a few lines per kernel; without --brief, every statistic
```

- Always narrow with `--kernel-name` and `--launch-count`; `--launch-skip 1` skips the warm-up launch.
- Sets: `basic` (overview), `compute` (instruction mix, ALU use), `memory` (traffic, cache hits, memory unit use),
  `occupancy`, and `stalls` (share of wave time executing, waiting to issue and waiting on
  results; LDS and memory stalls). Or name counters directly: `--counters FETCH_SIZE,WRITE_SIZE,L2CacheHit`
  (bytes read from and written to memory through L2, and the L2 hit rate). `scaleprof counters` marks set members this
  GPU lacks.
- On GFX9 (e.g. MI-series), `VFetchInsts` and `VWriteInsts` leave out FLAT instructions, which is what global loads
  and stores are, so they read about 0 for most kernels. Use `FlatVMemInsts` (in the `memory` set):
  global and scratch loads and stores together, per thread.
- **Forward every warning.** "skipping X: ... has N counters, used by Y" means X didn't fit in the hardware
  alongside the others: collect it in another run (`--counters X`). "no kernel matched --kernel-name" means nothing
  was counted: fix the regex.
- `summary` shows the counter values per kernel (with units) and how many launches were counted. On the trace:
  `scaleprof-query ctr.scaleprof.json.gz counters`.

## Sampling instead

`--sample-counters basic --sample-interval 200` samples counters every 200 µs without serialising kernels, but the
clocks are still fixed as above. Results are counter tracks in the trace only, not in `summary`:
`scaleprof-query <trace> sampled-counters`. Not combinable with `--counters`.

A killed or timed-out counter run releases the fixed clocks within about a second. If the GPU still looks slow
afterwards, check `cat /sys/class/drm/card*/device/power_dpm_force_performance_level`; if it isn't `auto` after a few
seconds, tell the user (restoring it needs write access to that file).

## Then

Interpret the values with the `scale:analyze` skill (its `method.md`, step 4): compute achieved bandwidth from the
counted launches' own durations, classify the kernel as memory-, compute- or latency-bound, and say which counters
support it. Take timings only from runs without counters.
