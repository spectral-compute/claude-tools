---
name: scaleprof
description: Profile CUDA programs running on AMD GPUs with SCALE's `scaleprof`, and find out why they are slow. Use when the user wants to profile, time or speed up a CUDA/SCALE program on an AMD GPU; asks which kernels, copies, syncs or API calls take the time; wants hardware counters (occupancy, cache hits, memory traffic); has a `.scaleprof` profile or a scaleprof `.json`/`.json.gz` trace to analyse; or wants to compare performance before and after a change.
---

# GPU profiling with scaleprof

**SCALE** (by Spectral Compute, https://docs.scale-lang.com) is a CUDA-compatible toolkit: its `nvcc` compiles
unmodified CUDA programs for AMD GPUs, and its runtime implements the CUDA APIs on them. **`scaleprof`** is SCALE's
profiler. It records API calls, kernels, memory copies, synchronization, NVTX ranges, allocations and (optionally)
hardware counters of programs running on SCALE on AMD GPUs, prints summaries, and writes traces in Chrome JSON format
for [Perfetto](https://ui.perfetto.dev). It does not profile programs running on NVIDIA GPUs (use Nsight there).

Files in this skill:
- `${CLAUDE_SKILL_DIR}/analysis.md`: how to go from profile data to a cause. **Read it before diagnosing anything.**
- `${CLAUDE_SKILL_DIR}/perfetto.md`: getting and using Perfetto's `trace_processor` to query traces with SQL.
- `${CLAUDE_SKILL_DIR}/queries.sql`: tested queries; run them with `scaleprof-query <trace> <section>...` (on PATH
  when this plugin is enabled; run it with no arguments to list sections).

## Ground rules

1. **Forward every `warning:`, `error:` and `note:` that `scaleprof` or the program prints** to the user, verbatim,
   with what it means for the results (e.g. a skipped counter, a truncated profile, a program that exited non-zero, a
   `--kernel-name` that matched nothing). Never drop them to make the summary look clean.
2. **Numbers come from the data.** Every claim cites the value and the command or query that produced it. Keep
   measurements separate from hypotheses, and say how confident you are and what would confirm it. See `analysis.md`.
3. **Don't change the GPU's state or other people's results without asking.** `--counters` and `--sample-counters`
   read GPU-wide counters; on GFX11+ (RDNA3/4) `scaleprof run` also fixes the clocks of the GPUs it counts on for the
   whole run (`--dpm-profiling`). That affects every program on those GPUs. On a shared machine, ask first, and
   never use `--dpm-profiling always` unprompted.
4. **Don't destroy data.** Use a new `-o` name for each run (`base.scaleprof`, `after-fix-1.scaleprof`, ...). Use `-f` only to overwrite a
   profile you made yourself and no longer need.
5. **Keep traces local.** Traces contain kernel names and the program's command line (which may include paths or
   secrets). Don't upload them, paste them into web tools, or open them through Perfetto share links. The Perfetto UI
   and `trace_processor` both process traces locally.
6. **Don't run blocking commands in the foreground.** `scaleprof view`, `run --view` and `trace --view` serve the
   trace until Ctrl-C. Give the user the command to run instead, or run it in the background and tell them the URL.
7. Profile the program the user cares about, built the way they normally build it (optimized, same flags). Don't
   modify their source to profile it unless they agree; adding NVTX ranges is a good suggestion to make.

## Setup

```sh
command -v scaleprof || ls /opt/scale/bin/scaleprof   # default install location
```

- If `scaleprof` isn't on PATH, activate SCALE's environment the way the user builds/runs the program, e.g.
  `source /opt/scale/bin/scaleenv gfx1100` (bash/zsh only; from fish, run commands through `bash -c '...'`). Ask
  the user where SCALE is installed if it's not in `/opt/scale`. Each shell command starts fresh, so source
  `scaleenv` in the same command as the `scaleprof` call.
- `scaleprof counters` lists the first GPU's counters (`scaleprof counters gfx90a` for another architecture);
  `scaleprof help <command>` shows every option of a command. Check `help` rather than guessing options: they can differ between SCALE versions.
- The program must be built with SCALE for the GPU it will run on. If `scaleprof run` warns that no process used
  SCALE, the program isn't running on SCALE (wrong binary, a different CUDA runtime on its library path, or it never
  used the GPU).

## The loop

### 1. Record a baseline

```sh
scaleprof run -o base.scaleprof --trace ./app args...
```

- Writes the profile to exactly the `-o` path, and with `--trace` the trace to `<that path>.json.gz` (here
  `base.scaleprof.json.gz`); it prints both paths. Then it prints the kernels that took the most GPU time. Child
  processes that use SCALE are recorded too.
- Put `--` before the program if its arguments could be mistaken for scaleprof options. `-o` can be a directory
  (`-o out/`), which gets the default name `scale_profile.scaleprof`.
- `scaleprof run` exits with the program's exit status. Non-zero, or "killed by signal", means the program failed:
  tell the user, and don't analyse its performance as if it were a normal run.
- Run it 2-3 times before trusting a timing. Clocks ramp up, the first launch of each kernel pays one-off costs,
  and other processes on the GPU interfere (check `amd-smi` / `rocm-smi` for other users if timings jump around).

Limit what is recorded when the program is long or only part of it matters:

| Option | Records |
|---|---|
| `--nvtx-range <message>` | only during NVTX ranges with this message (best if the program has NVTX ranges) |
| `--from-api` | only between `cudaProfilerStart` and `cudaProfilerStop` |
| `--delay <s>` / `--duration <s>` | from `<s>` seconds after the program starts using the GPU / for `<s>` seconds |

Work enqueued while recording is off is left out, so a summary's percentages are of the recorded time only.

### 2. Summarize

```sh
scaleprof summary base.scaleprof          # kernels: time, launches, occupancy and what limits it
scaleprof summary -a base.scaleprof       # API calls, including time blocked waiting for the GPU
scaleprof summary -m base.scaleprof       # copies and memsets: sizes, bandwidth, how they were done
scaleprof summary -M base.scaleprof       # allocations
scaleprof summary -l -I '<regex>' base.scaleprof   # every launch of matching kernels
scaleprof summary -p base.scaleprof       # per kernel and launch configuration
```

`-I`/`-E` take regular expressions matched against demangled names; quote them. Summaries are per process. Output is
long: pipe through `head`, or narrow it with `-I`, rather than reading everything.

### 3. Find the cause

Follow `analysis.md`. It starts from whole-program questions (is the GPU even busy?) and narrows down; most of its
checks are queries on the trace, run with `scaleprof-query base.scaleprof.json.gz <section>...`. For a trace you
will query many times, start a session once (see `perfetto.md`).

If there's no trace yet, make one from the profile: `scaleprof trace -o base.json.gz base.scaleprof`.

### 4. Look inside a kernel with hardware counters (only when needed)

```sh
scaleprof counters                 # sets (basic, compute, memory, occupancy) and counters this GPU has
scaleprof counters -d              # with descriptions
scaleprof run -o ctr.scaleprof --counters basic --kernel-name '<regex>' --launch-skip 1 --launch-count 5 ./app args...
scaleprof summary -I '<regex>' ctr.scaleprof
```

- Counters are read around each selected launch, and **counted kernels run alone** (serialized), so timings from a
  counter run are not representative. On GFX11+ the clocks are also fixed at a lower level. Take times from
  runs without counters; take counter values from counter runs.
- Always narrow with `--kernel-name` and `--launch-count`; skip the first launch with `--launch-skip 1` to avoid
  warm-up effects.
- "skipping X: ... has N counters, used by Y" means not everything fits in the hardware at once. Collect the skipped
  counters in another run, by name: `--counters WRITE_SIZE`.
- Counters are GPU-wide: work from other processes on the same GPU is counted too.
- A program whose kernels wait for kernels on other streams without events (spin-waiting on flags) can hang when
  counted, because counted kernels run alone. Stop it and drop `--counters` or narrow `--kernel-name`.
- `--sample-counters basic --sample-interval 200` samples counters every 200 µs without serializing anything. The
  samples only appear in the trace (as counter tracks), not in `summary`. Can't be combined with `--counters`.

What the counters mean, and how to turn them into a diagnosis, is in `analysis.md`.

### 5. Change one thing, re-measure, compare

Rebuild, then `scaleprof run -o after.scaleprof --trace ./app args...` with the same arguments and input. Compare
`summary` outputs (or the `kernels`/`api`/`gpu-idle` queries) for both. Report the change with the run-to-run spread
you observed; a difference smaller than that spread is not a result.

## Reading timings correctly

- Kernel and copy times are measured on the GPU; API times on the host. Arrows in the trace (and the `flow` table)
  connect each API call to the work it enqueued.
- `cudaLaunchKernel` is normally a few µs. When the GPU falls behind, launches wait for room in the queue, so they can
  take as long as the work queued before them. Long launches usually mean the GPU is the bottleneck, not the launch.
- Calls in the `sync` category blocked waiting for the GPU (`cudaStreamSynchronize`, `cudaMemcpy`, ...). Their time is
  the GPU work they waited for, not host overhead.
- A pageable-memory `cudaMemcpyAsync` can block just like `cudaMemcpy`; it shows up in the `sync` category.
- The first API call of the program includes initialization, and the first launch of each kernel is often much
  slower than later ones. Exclude both when judging steady-state performance.
- Work on different streams runs concurrently and competes for the GPU, so a kernel can be slower in the real program
  than alone.
- The GPU clocks in the trace's metadata are a snapshot from when the program started (often idle clocks), not the
  clocks during the run.

## Edge cases

- **Crashed or killed program:** the profile keeps what was recorded, minus roughly the last few milliseconds, and
  `scaleprof` warns that a process exited before finishing its profile. If the crash came right after the GPU work,
  the profile can contain no kernels at all: say the data is missing, not that nothing ran.
- **`scaleprof` itself killed:** each process's partial profile is left next to the output as
  `<name>.<pid>.scaleprof`; combine them with `scaleprof join -o <name>.scaleprof <parts>...`.
- **"no profile was written: no process used SCALE":** see Setup.
- **Profile exists:** `run` refuses to overwrite without `-f`; pick a new name instead.
- **Multiple processes / MPI:** give each rank its own profile, then combine:
  `mpirun -n 4 sh -c 'scaleprof run -o out/rank$OMPI_COMM_WORLD_RANK.scaleprof ./app'` followed by
  `scaleprof trace -o all.json.gz out/rank*.scaleprof` (or `scaleprof join`). `summary` takes one profile at a time.
- **Huge traces:** never `cat` or `Read` a trace into context. Aggregate with SQL (`perfetto.md`), or shrink the
  recording with `--nvtx-range`, `--from-api`, `--delay`/`--duration`.
- **Mangled names:** `--mangled` on `summary`/`trace`/`dump` shows them, e.g. to match symbols in the binary.
- **Viewing:** `scaleprof view base.scaleprof.json.gz` serves the trace on 127.0.0.1:9001 and opens Perfetto in a
  browser; over SSH, the user must forward the port first (`ssh -L 9001:127.0.0.1:9001 <host>`). Port 9001 is also
  `trace_processor server http`'s default, so don't run both at once.
- **`scaleprof dump <profile>`** prints every record; use it only with `head`/`grep`, for questions nothing else
  answers.

## Reporting

For a quick question, answer with the numbers and the command that produced them. For an investigation, finish with:

1. **Verdict**: what limits performance, with the measurements that show it.
2. **Evidence**: the key numbers (share of GPU time, idle %, bandwidth vs peak, occupancy and its limiter, ...), each
   with its source command/query.
3. **Recommendation**: the concrete change, and the expected effect if it can be estimated.
4. **Caveats**: warnings from the tools, run-to-run variance, things not measured, hypotheses not yet confirmed.
5. **How to confirm**: the experiment to run next (often: make the change and re-profile).

If the investigation took many steps, offer to save this as a markdown report including the commands and queries,
so it can be re-run.
