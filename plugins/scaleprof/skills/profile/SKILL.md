---
name: profile
description: Record a profile of a CUDA program running on an AMD GPU with SCALE's `scaleprof`, and summarize where the time goes. Use when the user wants to profile, time or find hot spots in a CUDA/SCALE program on an AMD GPU, or asks which kernels, copies or API calls take the time.
argument-hint: "<program> [args...]"
---

# Profiling a program with scaleprof

**SCALE** (by Spectral Compute, https://docs.scale-lang.com) is a CUDA-compatible toolkit: its `nvcc` compiles
unmodified CUDA programs for AMD GPUs, and its runtime implements the CUDA APIs on them. **`scaleprof`** is SCALE's
profiler: it records API calls, kernels, copies, synchronization, NVTX ranges, allocations and optionally hardware
counters of programs running on SCALE on AMD GPUs, prints summaries, and writes Chrome JSON traces for
[Perfetto](https://ui.perfetto.dev). It doesn't profile programs running on NVIDIA GPUs (use Nsight there).

If arguments were given, the program to profile is: `$ARGUMENTS`

## Rules

- **Forward every `warning:`, `error:` and `note:`** that `scaleprof` or the program prints to the user, verbatim,
  with what it means for the results. Never drop them to make a summary look clean.
- **Numbers come from the data**: cite the value and the command that produced it.
- **Don't destroy data**: a new `-o` name per run (`base.scaleprof`, `after-fix-1.scaleprof`, ...); `-f` only for
  profiles you made and no longer need.
- **Ask before** using `--counters`, `--sample-counters` or `--dpm-profiling` (they affect the whole GPU; see the
  `counters` skill), and before running anything that opens a browser or blocks (`--view`; see the `view` skill).
- **Keep traces local**: they contain kernel names and the command line. Never upload them or use share links.
- Profile the program as the user normally builds and runs it. Don't edit their source without asking; suggesting
  NVTX ranges around phases of interest is often worthwhile.

## Setup

```sh
command -v scaleprof || ls /opt/scale/bin/scaleprof
```

- If `scaleprof` isn't on PATH, activate SCALE's environment as the user does to run the program, e.g.
  `source /opt/scale/bin/scaleenv gfx1100` (bash/zsh; from fish use `bash -c '...'`). Each shell command starts
  fresh, so source it in the same command as the `scaleprof` call. Ask the user where SCALE is if not in `/opt/scale`.
- `scaleprof help <command>` lists every option; check it rather than guessing, since options can differ between
  SCALE versions. `/scaleprof:setup` checks the whole environment.

## Record

```sh
scaleprof run -o base.scaleprof --trace ./app args...
```

- Writes the profile to exactly the `-o` path and, with `--trace`, the trace to `<that path>.json.gz` (here
  `base.scaleprof.json.gz`), prints both paths, then the kernels that took the most GPU time. Child processes that
  use SCALE are recorded too. `-o out/` writes `out/scale_profile.scaleprof`.
- Put `--` before the program if its arguments could look like scaleprof options.
- `scaleprof run` exits with the program's status. Non-zero, or "killed by signal", means the program failed: tell
  the user, and don't treat the profile as a normal run.
- One run is not a measurement. Repeat 2-3 times (`base-2.scaleprof`, ...) before trusting a timing; clocks ramp up,
  first launches pay one-off costs, and other processes on the GPU interfere (`amd-smi` / `rocm-smi` show them).

Record only part of a long program:

| Option | Records |
|---|---|
| `--nvtx-range <message>` | only during NVTX ranges with this message |
| `--from-api` | only between `cudaProfilerStart` and `cudaProfilerStop` |
| `--delay <s>` / `--duration <s>` | from `<s>` seconds after the program starts using the GPU / for `<s>` seconds |

Work enqueued while recording is off is left out, so percentages are of the recorded time only.

## Summarize

```sh
scaleprof summary base.scaleprof          # kernels: time, launches, occupancy and what limits it
scaleprof summary -a base.scaleprof       # API calls, including time blocked waiting for the GPU
scaleprof summary -m base.scaleprof       # copies and memsets: sizes, bandwidth, how they were done
scaleprof summary -M base.scaleprof       # allocations
scaleprof summary -l -I '<regex>' base.scaleprof   # every launch of matching kernels
scaleprof summary -p base.scaleprof       # per kernel and launch configuration
```

`-I`/`-E` take regular expressions matched against demangled names (quote them; `--mangled` shows mangled names).
Summaries are per process and long: narrow with `-I` or pipe through `head`.

Report the top items with their share of GPU time, then, unless the user only wanted the numbers, continue with
the `analyze` skill to find out *why*. A trace can be made later from a profile:
`scaleprof trace -o base.json.gz base.scaleprof`.

## Edge cases

- **"no profile was written: no process used SCALE"**: the program didn't run on SCALE (wrong binary, another CUDA
  runtime on its library path, or it never used the GPU).
- **Crashed or killed program**: the profile keeps what was recorded except roughly the last few milliseconds, and
  scaleprof warns that a process exited before finishing its profile. If the crash came right after the GPU work,
  there may be no kernels at all: say data is missing, not that nothing ran.
- **`scaleprof` itself killed**: per-process parts are left as `<name>.<pid>.scaleprof`; combine them with
  `scaleprof join -o <name>.scaleprof <parts>...`.
- **Profile already exists**: `run` refuses without `-f`; choose a new name.
- **MPI / several processes**: one profile per rank, then combine:
  `mpirun -n 4 sh -c 'scaleprof run -o out/rank$OMPI_COMM_WORLD_RANK.scaleprof ./app'`, then
  `scaleprof trace -o all.json.gz out/rank*.scaleprof` (or `scaleprof join`). `summary` reads one profile at a time.
- **Program hangs under the profiler**: stop it, tell the user, and retry without counter options; if it still hangs,
  try a shorter `--duration` and report it as a possible profiler issue.
- **Huge output**: never `cat` or `Read` a trace into context; query it (the `query` skill). `scaleprof dump`
  prints every record; use it only with `grep`/`head`.
