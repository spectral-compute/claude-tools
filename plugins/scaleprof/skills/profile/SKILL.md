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

- **Work autonomously.** Claude Code's permission prompts already cover individual commands, so don't add
  confirmation questions: act, then report what you did. Ask first only before destructive or outward-facing steps:
  deleting or overwriting the user's files, changing their git history or branches, `sudo` or system-wide installs,
  affecting other users of a shared GPU, sending anything off the machine, or changing the program's numerical
  results beyond its tolerance.
- **Forward every `warning:`, `error:` and `note:`** that `scaleprof` or the program prints to the user, verbatim,
  with what it means for the results. Never drop them to make a summary look clean.
- **Numbers come from the data**: cite the value and the command that produced it.
- **Don't destroy data**: a new `-o` name per run (`base.scaleprof`, `after-fix-1.scaleprof`, ...); `-f` only for
  profiles you made and no longer need.
- Use `--counters`, `--sample-counters` or `--dpm-profiling` only when hardware counters are wanted (they affect the
  whole GPU, which matters if others share it; see the `scaleprof:counters` skill), and before running anything that opens a browser or blocks (`--view`; see the `scaleprof:view` skill).
- **Keep traces local**: they contain kernel names and the command line. Never upload them or use share links.
- Profile the program as the user normally builds and runs it. Profiling doesn't edit their source; suggesting
  NVTX ranges around phases of interest is often worthwhile.

## Project notes (reuse across sessions)

Facts that take effort to gather are kept in per-project notes, managed with `scale-project-notes` (a markdown file in
`~/.local/state/scale-claude/`, outside the project; local only, never shared):

- **First**, `scale-project-notes show`. Reuse what still applies instead of re-detecting it. If it says the
  environment changed, re-check the environment facts (installs, `scaleprof`, GPU, edition) and update them. Project
  facts (build, run and benchmark commands, tolerances) still apply unless they fail or the project has changed a lot
  since the noted commit.
- **After gathering something**, update the file (`scale-project-notes path` gives it) with short bullets, then run
  `scale-project-notes stamp`.
- **Worth keeping**: the SCALE install and target used, usable `scaleprof`, edition and whether the free-licence note
  was already shown (show it once per project, not per session), shared-machine verdict, GPU product and its peak
  memory bandwidth, PCIe link limits, Nix verdict, build/test/benchmark commands that worked, correctness check and
  tolerance, baseline numbers with their commit, SCALE bugs already reported or drafted (don't redo them), `.clangd`
  status.
- Facts only: no secrets, source code or data. If the user asks to forget, delete the file.

## Requirement: a SCALE with scaleprof

```sh
scaleprof-locate      # active scaleenv, SCALE installs, and which have a working scaleprof (helper from this plugin)
```

- **Active scaleenv**: if Claude Code was started inside a `scaleenv`, `scaleprof-locate` shows its target and
  install, and every command already runs in it. Use that install unless it has no `scaleprof` or the user wants
  another one. Don't source a second `scaleenv` on top of it; to use a different install, run in a clean environment:
  `env -i HOME="$HOME" PATH=/usr/bin:/bin bash -c 'source <install>/bin/scaleenv <target> && ...'`.

- Use only a `scaleprof` that `scaleprof-locate` lists as usable, from the same SCALE install the program is built and
  run with. If the program's install lacks it but another install has it, rebuild the program with that install in a
  separate build directory and say so; don't mix installs.
- **Never use `redscale_profiler`** (the legacy profiler of older SCALE versions) **or the `SCALE_PROFILE` environment
  variable**, even if they are installed next to `scaleprof`. Ignore them completely and don't offer them as an
  alternative.
- **`SCALE_PROFILE` is dead.** Current SCALE ignores it apart from a warning (``SCALE_PROFILE is not supported; use
  `scaleprof run` ``) and records nothing; in older versions it drove the legacy profiler. Never set it. If a user's script or
  environment sets it, tell them it does nothing now and that `scaleprof run` replaces it.
- **If no install has `scaleprof`, stop all profiling work immediately** and tell the user their SCALE version
  predates `scaleprof`:
  - Ask whether they have another SCALE install that includes `scaleprof` (`scaleprof-locate <dir>` checks a given
    directory).
  - Otherwise they need a newer SCALE: point them to the installation instructions at
    https://docs.scale-lang.com/stable/manual/tutorials/how-to-install/ (package installs upgrade through their package
    manager; tarball installs are replaced with a newer tarball). Don't run the upgrade yourself.
  Nothing in this plugin that records or summarizes profiles continues until a SCALE with `scaleprof` is available.

`scaleprof-locate` also says whether an install is a nightly or development build (debug symbols, compiler
assertions). Those are fine to profile with, but can run slower than a release: say which build the numbers came
from.

Then, unless a suitable `scaleenv` is already active, in each shell command:
`source <install>/bin/scaleenv <gpu-arch> && scaleprof ...` (each command starts with a fresh shell; `scaleenv` works
from bash/zsh, so from fish use `bash -c '...'`). `scaleprof help <command>` lists
every option; check it rather than guessing, since options differ between SCALE versions.

## Record

```sh
scaleprof run -o base.scaleprof --trace ./app args...
```

- Writes the profile to exactly the `-o` path and, with `--trace`, the trace to `<that path>.json.gz` (here
  `base.scaleprof.json.gz`), prints both paths, then the kernels that took the most GPU time. Child processes that
  use SCALE are recorded too. `-o out/` writes `out/scale_profile.scaleprof`.
- Put `--` before the program if its arguments could look like scaleprof options.
- Each shell command starts with a fresh environment: source `scaleenv` in the same command as `scaleprof`. Run long
  programs in the background with output to a log, and bound them with `timeout <seconds>` so a hang can't block the
  session; stop only processes you started.
- `scaleprof run` exits with the program's status. Non-zero, or "killed by signal", means the program failed: tell
  the user, and don't treat the profile as a normal run.
- One run is not a measurement. Run the program once untimed first (a GPU waking from idle can make the first run
  more than 10x slower), then repeat at least 3 times (`base-2.scaleprof`, ...) before trusting a timing; clocks ramp up,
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
the `scaleprof:analyze` skill to find out *why*; to compare against another run, `scaleprof:compare`. A trace can be
made later from a profile: `scaleprof trace -o base.scaleprof.json.gz base.scaleprof`.

Profiling costs a few µs per API call and launch. To know how much it changes a given program, time it with and
without `scaleprof run` (same warm-up and number of runs) and report the difference.

## Edge cases

- **"no profile was written: no process used SCALE"**: the program didn't run on SCALE (wrong binary, another CUDA
  runtime on its library path, or it never used the GPU). Building it with SCALE is covered by `scale:porting` (from the `scale` plugin, if installed).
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
  try a shorter `--duration`. If it runs fine without `scaleprof`, it's a profiler problem: `scale:report-bug`.
- **Profiler bugs**: `scaleprof` crashing, or a trace that contradicts itself (work overlapping on one stream lane,
  arrows pointing backwards in time, totals that disagree with `scaleprof summary`) is a SCALE bug too:
  `scale:report-bug`.
- **Huge output**: never `cat` or `Read` a trace into context; query it (the `scaleprof:query` skill). `scaleprof dump`
  prints every record; use it only with `grep`/`head`.
