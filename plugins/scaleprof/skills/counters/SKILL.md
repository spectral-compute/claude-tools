---
name: counters
description: Collect AMD GPU hardware counters (occupancy, memory traffic, cache hit rates, instruction mix) for chosen kernels with scaleprof. Changes how the program runs and can fix GPU clocks for every user of the GPU, so only on the user's request.
argument-hint: "<kernel-regex> <program> [args...]"
disable-model-invocation: true
---

# Hardware counters with scaleprof

Arguments: `$ARGUMENTS`: the first is a regular expression for the kernels to count (matched against demangled
names), the rest is the program and its arguments. If missing, ask for them; suggest the kernels with the most GPU
time from an existing profile.

## Before collecting, tell the user

- Counted kernels **run alone** (serialized with all other GPU work) and take tens of µs longer, so timings from a
  counter run are not representative.
- Counters are **GPU-wide**: work from other processes on the same GPU is counted too.
- On **GFX11 and later** (RDNA3/RDNA4, e.g. gfx1100, gfx1201), most counters only work at a fixed clock level, so
  `scaleprof run` fixes the clocks of those GPUs for the whole run (`--dpm-profiling auto`). That slows down **every
  program on those GPUs**, including other users' jobs. On a shared machine, confirm first. Never use
  `--dpm-profiling always`; `--dpm-profiling never` avoids it, but then most counters read 0 on those GPUs.
- A program whose kernels wait for kernels on other streams without events (spin-waiting on flags) can hang when its
  kernels are serialized. If it hangs, stop it and narrow `--kernel-name`.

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

## Then

Interpret the values with the `analyze` skill (its `method.md`, step 4): compute achieved bandwidth from the counted
launches' own durations, classify the kernel as memory-, compute- or latency-bound, and say which counters support
it. Take timings only from runs without counters.
