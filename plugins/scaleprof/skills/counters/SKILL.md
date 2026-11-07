---
name: counters
description: Collect AMD GPU hardware counters (occupancy, memory traffic, cache hit rates, instruction mix) for chosen kernels with scaleprof. Use only when the user explicitly asks to collect hardware counters (or runs /scaleprof:counters); never on your own initiative - suggest it instead.
argument-hint: "<kernel-regex> <program> [args...]"
---

# Hardware counters with scaleprof

> **On request.** Run it when the user ran `/scaleprof:counters`, asked for it, or started a
> `/scale:improve` (from the `scale` plugin, if installed) or `/scale:try-repo` run that includes it; don't start it on your own initiative
> (suggest it instead). Once requested, go ahead without asking for confirmation. On a shared machine, see "Is the machine shared?" below.

Arguments: `$ARGUMENTS`: the first is a regular expression for the kernels to count (matched against demangled
names), the rest is the program and its arguments. If the kernels are missing, take the ones with the most GPU time
from an existing profile, and say which.

**Needs a SCALE with `scaleprof`**: check with `scaleprof-locate` (rules in `scaleprof:profile`, "Requirement"). Never
use the legacy `redscale_profiler` or `SCALE_PROFILE`, even if present; if no install has `scaleprof`, stop and tell
the user (update instructions in `scaleprof:setup`).

`scaleprof` is in SCALE's `bin/` (default `/opt/scale/bin`); if it isn't on PATH, use the full path or prefix the
command with `source /opt/scale/bin/scaleenv <gfx-arch> && ` (each shell command starts with a fresh environment).

## What to mention in one line when collecting

- Counted kernels **run alone** (serialized with all other GPU work) and take tens of µs longer, so timings from a
  counter run are not representative.
- Counters are **GPU-wide**: work from other processes on the same GPU is counted too.
- On **GFX11 and later** (RDNA3/RDNA4, e.g. gfx1100, gfx1201), most counters only work at a fixed clock level, so
  `scaleprof run` fixes the clocks of those GPUs for the whole run (`--dpm-profiling auto`). That slows down **every
  program on those GPUs**, including other users' jobs. On a shared machine, ask first (see below). Never use
  `--dpm-profiling always`; `--dpm-profiling never` avoids it, but then most counters read 0 on those GPUs.
- A program whose kernels wait for kernels on other streams without events (spin-waiting on flags) can hang when its
  kernels are serialized. If it hangs, stop it and narrow `--kernel-name`.

Start with `scale-project-notes show` and reuse what still applies; save what you learn (rules in `scaleprof:profile`,
"Project notes").

## Is the machine shared?

Check quickly before deciding how cautious to be:

```sh
who | awk '{print $1}' | sort -u                      # users logged in
amd-smi process 2>/dev/null || rocm-smi --showpids    # processes using the GPUs
systemctl list-units --type=service --state=running 2>/dev/null | grep -iE 'runner|slurm|kube|docker'
```

- **Reasonably sure it isn't shared** (only this user logged in, no other users' GPU processes, no CI runners,
  schedulers or container services using the GPUs, or the user says it's their own machine): mention the clock and
  serialization effects in one line and go ahead; no confirmation needed.
- **Shared or unclear** (other users or their GPU processes, CI runners, a cluster node): ask before collecting,
  prefer `--dpm-profiling never` on GFX11+ if others' work must not be slowed (most counters then read 0 there), and
  keep runs short.

## Collect

```sh
scaleprof counters                 # sets (basic, compute, memory, occupancy) and counters this GPU has
scaleprof counters -d              # with descriptions; `scaleprof counters <arch>` for another GPU
scaleprof run -o ctr.scaleprof --trace --counters basic --kernel-name '<regex>' --launch-skip 1 --launch-count 5 ./app args...
scaleprof summary -I '<regex>' ctr.scaleprof
```

- Always narrow with `--kernel-name` and `--launch-count`; `--launch-skip 1` skips the warm-up launch.
- Sets: `basic` (overview), `compute` (instruction mix, ALU use), `memory` (traffic, cache hits, memory unit use),
  `occupancy`. Or name counters directly: `--counters FETCH_SIZE,WRITE_SIZE,L2CacheHit`. `scaleprof counters` marks
  set members this GPU lacks.
- **Forward every warning.** "skipping X: ... has N counters, used by Y" means X didn't fit in the hardware
  alongside the others: collect it in another run (`--counters X`). "no kernel matched --kernel-name" means nothing
  was counted: fix the regex.
- `summary` shows the counter values per kernel (with units) and how many launches were counted. On the trace:
  `scaleprof-query ctr.scaleprof.json.gz counters`.

## Sampling instead

`--sample-counters basic --sample-interval 200` samples counters every 200 µs without serializing kernels (the clock
caveat above still applies). Results are counter tracks in the trace only, not in `summary`:
`scaleprof-query <trace> sampled-counters`. Not combinable with `--counters`.

If a counter run was killed or timed out, check
`cat /sys/class/drm/card*/device/power_dpm_force_performance_level`; if it isn't `auto`, tell the user (restoring it
needs write access to that file).

## Then

Interpret the values with the `scaleprof:analyze` skill (its `method.md`, step 4): compute achieved bandwidth from the counted
launches' own durations, classify the kernel as memory-, compute- or latency-bound, and say which counters support
it. Take timings only from runs without counters.
