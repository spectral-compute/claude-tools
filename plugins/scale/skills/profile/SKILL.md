---
name: profile
description: Record a profile of a CUDA program running on SCALE on an AMD GPU with `scaleprof`, and summarise where the time goes. Use when the user wants to profile, time or find hot spots in a CUDA/SCALE program on AMD - e.g. "profile my app", "what's slow", "where does the time go", "which kernels take longest", "run it under scaleprof" - and before and during optimising CUDA code on SCALE/AMD, to measure where the time goes before changing anything.
argument-hint: "<program> [args...]"
---

# Profiling a program with scaleprof

**SCALE** (by Spectral Compute, https://docs.scale-lang.com) is a CUDA-compatible toolkit: its `nvcc` compiles
unmodified CUDA programs for AMD GPUs, and its runtime implements the CUDA APIs on them. **`scaleprof`** is SCALE's
profiler: it records API calls, kernels, copies, synchronisation, NVTX ranges, allocations and optionally hardware
counters of programs running on SCALE on AMD GPUs, prints summaries, and writes Chrome JSON traces for
[Perfetto](https://ui.perfetto.dev). It only profiles SCALE on AMD: on NVIDIA GPUs, SCALE-built programs use NVIDIA's
own runtime, so use Nsight there (see `scale:environment`, "SCALE on AMD vs SCALE on NVIDIA").

This describes SCALE as a user sees it in public releases. When the work is on SCALE's own source, that source
and its documentation take precedence over anything here, which may lag behind.

If arguments were given, the program to profile is: `$ARGUMENTS`

## Rules

- **Work autonomously.** Claude Code's permission prompts already cover individual commands, so don't add
  confirmation questions: act, then report what you did. Ask first only before destructive or outward-facing steps:
  deleting or overwriting the user's files, changing their git history or branches, `sudo` or system-wide installs,
  affecting other users of a shared GPU, sending anything off the machine, or changing the program's numerical
  results beyond its tolerance. Commits the project's instructions ask for are fine; if nobody can answer, take the
  safe default and list it in the summary.
- **Forward every `warning:`, `error:` and `note:`** that `scaleprof` or the program prints to the user, verbatim,
  with what it means for the results. Never drop them to make a summary look clean.
- **Numbers come from the data**: cite the value and the command that produced it.
- **Don't destroy data**: a new `-o` name per run (`base.scaleprof`, `after-fix-1.scaleprof`, ...); `-f` only for
  profiles you made and no longer need.
- Use `--counters`, `--sample-counters` or `--dpm-profiling` only when hardware counters are wanted (they affect the
  whole GPU, which matters if others share it; see the `scale:counters` skill), and before running anything that
  opens a browser or blocks (`--view`; see the `scale:view` skill).
- **Keep traces local**: they contain kernel names and the command line. Never upload them or use share links.
- Profile the program as the user normally builds and runs it. Profiling doesn't edit their source; suggesting
  NVTX ranges around phases of interest is often worthwhile.

Use the project notes (`scale:project-notes`): check them first, save what you learn. Not needed when you're about to
stop because there's no `scaleprof`.

## Requirement: a SCALE with scaleprof

Profiling needs a SCALE that includes `scaleprof`. Never use the legacy `redscale_profiler` or `SCALE_PROFILE` (it
does nothing in current SCALE), even if the user asks or they're all that's installed: say that profiling needs a
newer SCALE (install guide: https://docs.scale-lang.com), ask whether another install has `scaleprof`, and stop. Don't
offer the legacy tools as an alternative, and don't load other skills for that answer.

Otherwise follow `scale:environment` ("Which SCALE", "Running commands"): pick the install with `scale-locate` and use
the same one to build and run. `scaleprof help <command>` lists every option; check it rather than guessing.

## Record

```sh
scaleprof run -o base.scaleprof --trace ./app args...
```

- Writes the profile to exactly the `-o` path and, with `--trace`, the trace to `<that path>.json.gz` (here
  `base.scaleprof.json.gz`), prints both paths, then the kernels that took the most GPU time. Child processes that
  use SCALE are recorded too. `-o out/` writes `out/scale_profile.scaleprof`. The directory must already exist: `run`
  fails with "cannot write to ..." otherwise, so `mkdir -p` it first.
- Rebuild before profiling; a profile of a stale binary describes the old code.
- Put `--` before the program if its arguments could look like scaleprof options.
- Each shell command starts with a fresh environment: source `scaleenv` in the same command as `scaleprof`. Run long
  programs in the background with output to a log, and bound them with `timeout <seconds>` so a hang can't block the
  session; stop only processes you started.
- `scaleprof run` exits with the program's status. Non-zero, or "killed by signal", means the program failed: tell
  the user, and don't treat the profile as a normal run.
- One run is not a measurement. Run the program once untimed first (a GPU waking from idle can make the first run more
  than 10x slower), then repeat at least 3 times (`base-2.scaleprof`, ...) before trusting a timing; clocks ramp up,
  first launches pay one-off costs, and other processes on the GPU interfere (`amd-smi` / `rocm-smi` show them).

Record only part of a long program:

| Option | Records |
|---|---|
| `--nvtx-range <message>` | only during NVTX ranges with this message |
| `--from-api` | only between `cudaProfilerStart` and `cudaProfilerStop` |
| `--delay <s>` / `--duration <s>` | from `<s>` seconds after the program starts using the GPU / for `<s>` seconds |

Work enqueued while recording is off is left out, so percentages are of the recorded time only.

The heading and the `GPU idle` line `run` prints (busy %, real API time versus time waiting on the GPU) are explained
in `${CLAUDE_SKILL_DIR}/scaleprof-output.md`.

## Summarize

```sh
scaleprof summary base.scaleprof          # kernels: time, launches, occupancy and what limits it
scaleprof summary --brief --top 10 base.scaleprof   # the same in a few lines per kernel, most time first
scaleprof summary -a base.scaleprof       # API calls, including time blocked waiting for the GPU
scaleprof summary -m base.scaleprof       # copies and memsets: sizes, bandwidth, how they were done
scaleprof summary -M base.scaleprof       # allocations
scaleprof summary -l -I '<regex>' base.scaleprof   # every launch of matching kernels
scaleprof summary -p base.scaleprof       # per kernel and launch configuration
```

Without `-I`, `summary` prints a block for every kernel: for programs with many kernels, start from the top-kernels
list `run` printed (or `scaleprof-query <trace> kernels`) and then `summary -I '<kernel>'` for the ones that matter;
`-l` (every launch) only together with `-I`. `-I`/`-E` take regular expressions matched against demangled names (quote
them; `--mangled` shows mangled names). Summaries are per process and long: narrow with `-I` or pipe through `head`.
`--raw` prints plain nanoseconds and bytes for scripts. Fields compared with a device limit are followed by their
percentage of that limit.

`scaleprof query` has a shorter per-kernel view, one line per kernel with time,
share, launch sizes, registers, shared and local memory, occupancy and its limiter:

```sh
scaleprof query -q 'SELECT * FROM scale_kernel_brief' base.scaleprof
```

`summary`'s kernel blocks also give the register split, the register cap and (with counters) a `Likely bound:` line;
`${CLAUDE_SKILL_DIR}/scaleprof-output.md` explains each, read it before you quote them. Other tables and SQL on
profiles: `scale:query`. `scaleprof diff before.scaleprof after.scaleprof` compares two profiles kernel by kernel
(`scale:compare`).

Report the top items with their share of GPU time, then, unless the user only wanted the numbers, continue with
the `scale:analyze` skill to find out *why*; to compare against another run, `scale:compare`. A trace can be
made later from a profile: `scaleprof trace -o base.scaleprof.json.gz base.scaleprof`.

Profiling costs a few µs per API call and launch. To know how much it changes a given program, time it with and
without `scaleprof run` (same warm-up and number of runs) and report the difference.

## The code and the GPU's measured speed

`scaleprof isa <program|lib|object>` shows the registers, instruction mix and (with `-d`) listing of each kernel's
GPU code, statically, without a profile or GPU work; `scaleprof bw` measures the card's streaming rate for the
`Likely bound:` line. Both are in `${CLAUDE_SKILL_DIR}/isa-bw.md`; read it before using either.

## Edge cases

Read `${CLAUDE_SKILL_DIR}/edge-cases.md` when something unusual happens: no profile written, crashed or killed
program, `scaleprof` killed, profile already exists, MPI or several processes, a hang under the profiler, a profiler
bug, or huge output.
