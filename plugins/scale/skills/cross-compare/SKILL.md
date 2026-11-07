---
name: cross-compare
description: Build and run the user's CUDA project with several toolchains - NVIDIA CUDA (nvcc), SCALE on NVIDIA, SCALE on AMD, HIP on AMD - and compare build diagnostics, correctness and performance fairly. Use only when the user explicitly asks for such a comparison - e.g. "how does SCALE compare to CUDA/HIP", "benchmark it against nvcc", "is SCALE faster than HIP for this" - or runs /scale:cross-compare; never on your own initiative - suggest it instead.
argument-hint: "[toolchains to compare, e.g. scale-amd hip]"
---

# Comparing CUDA, SCALE and HIP builds

> **On request.** Run it when the user ran `/scale:cross-compare`, asked for it, or started a
> `/scale:improve` or `/scale:try-repo` run that includes it; don't start it on your own initiative
> (suggest it instead). Once requested, go ahead without asking for confirmation.

Requested comparison: `$ARGUMENTS`. If unspecified, compare every configuration available on this machine (below),
with the project's own benchmark or tests, and say which.

**Needs a SCALE with `scaleprof`**: check with `scale-locate` (rules in `scale-core:environment`). Never
use the legacy `redscale_profiler` or `SCALE_PROFILE`, even if present; if no install has `scaleprof`, stop and tell
the user (update instructions in `scale-core:environment`).

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see
`scale-core:project-notes`).

## The configurations

| Name | Build | Runs on | Profile with |
|---|---|---|---|
| `cuda` | NVIDIA's `nvcc` (no scaleenv) | NVIDIA GPU | `nsys` |
| `scale-nv` | `source <scale>/bin/scaleenv sm_XX`, SCALE's `nvcc` with NVIDIA's runtime | NVIDIA GPU | `nsys` |
| `scale-amd` | `source <scale>/bin/scaleenv gfxXXXX` | AMD GPU | `scaleprof` (`scaleprof:profile` skill) |
| `hip` | the project's HIP port or backend (`hipcc`, or `hipify-perl`/`hipify-clang` output) | AMD GPU | `rocprofv3` |

Detect what exists: `nvidia-smi`, `nvptx-arch`, `amdgpu-arch`, `command -v hipcc rocprofv3 nsys`, SCALE in
(`scale-locate` finds it). Don't install toolchains system-wide; use only what's there, or
`nix shell` for missing tools when nix is available (see `scale-core:environment`, "Nix").

**Which comparisons are fair:**

- **Same GPU, different toolchain** compares software: `cuda` vs `scale-nv` (compilers), `scale-amd` vs `hip`
  (whole stack on AMD). These answer "is SCALE doing a good job?".
- **Different GPUs** (`cuda` vs `scale-amd`) compares hardware *and* software together. Never report it as "SCALE is
  X% slower/faster" without the GPU models, their memory bandwidth and peak throughput, and clocks/power state;
  prefer expressing results relative to each GPU's peak (e.g. achieved bandwidth as % of peak).
- A `hip` build made with hipify is a different program: check whether hipify changed algorithms, library calls
  (cuBLAS → hipBLAS/rocBLAS) or launch parameters before attributing differences to the toolchain.

## 1. Build each configuration separately

- Subagents: delegate heavy, noisy steps (trace analysis to `scaleprof-analyst`, reproducers to `scale-repro`) so the
  conversation keeps only results. If the user doesn't want subagents (or they aren't available), do the same work
  inline and keep the conversation lean: aggregate in SQL instead of dumping rows, read only the tail of logs, and
  summarize long outputs.
- One build directory per configuration (`build-cuda/`, `build-scale-amd/`, ...), never reusing or modifying the
  user's own build directory or build files. Fresh shells per configuration, so environments don't leak (each
  `scaleenv` in its own `bash -c '...'`).
- Run hipify on a copy of the sources (e.g. `hip-port/`), never in place. NVTX has no HIP mapping: replace it with
  roctx (`#include <roctracer/roctx.h>`, `roctxRangePushA`/`roctxRangePop`, link `-lroctx64`) and count that as
  porting effort.
- `scale-nv` needs SCALE's NVIDIA targets (`<scale>/targets/sm_*`); skip it if the install has none.
- If the NVIDIA reference doesn't compile because the code relies on something SCALE accepts (see
  `scale:porting`, step 3), make the smallest portable fix (in a branch or copy) and note it.
- Long builds and runs: in the background with a log, and program runs bounded with `timeout` (as in
  `scale-core:environment`, "Running commands").
- Same build type and flags everywhere (e.g. Release, same `-O`), except what the toolchain requires. Record the
  exact commands.
- Collect warnings and errors per configuration and compare: SCALE's diagnostics are stricter and often find real
  bugs (warp-mask truncation, implicit conversions) that the others accept; report those to the user.
- If a configuration fails to build valid code, or with "No such function", that's a SCALE gap or bug for
  `scale-*`: follow `scale-core:report-bug`.

## 2. Correctness first

Run the same tests/inputs on every configuration and compare outputs (exact for integers, the project's tolerance for
floating point). Don't compare the performance of a configuration that gives wrong results. Disagreements: work out
which configuration is wrong; if it's SCALE and the cause is confirmed, `scale-core:report-bug`.

## 3. Performance

- Same benchmark, input and settings; warm-up run first; at least 3 timed runs per configuration; report median and
  spread. Make sure nothing else is using the GPUs (`nvidia-smi`, `amd-smi`).
- End-to-end time first (the user's metric), then per-kernel GPU time to explain it:
  - `scale-amd`: `scaleprof run -o scale.scaleprof --trace ./app ...`, then `scaleprof summary` or
    `scaleprof-query scale.scaleprof.json.gz kernels`.
  - `hip`: `rocprofv3 --kernel-trace --memory-copy-trace --stats -d rocprof-out -f csv -- ./app ...`
    (kernel statistics in the `*kernel_stats.csv` output; read its header and top rows with `head -25`).
  - `cuda` / `scale-nv`: `nsys profile --trace=cuda,nvtx -o nsys-run ./app ...`, then
    `nsys stats --report cuda_gpu_kern_sum,cuda_api_sum --format csv nsys-run.nsys-rep | head -60` (rows are sorted
    by time, so the top ones matter).
  - Profilers add different overheads; compare kernel times across tools, but end-to-end times only from runs
    without profilers.
- Match kernels across configurations by name (demangled; HIP and CUDA builds usually keep the same kernel names).
  Present one table: kernel, launches and total time per configuration, ratio.
- Explain the big differences with the `scaleprof:analyze` method (memory-, compute- or latency-bound on each GPU,
  occupancy, launch overhead). A kernel, copy or API call about 2x or more slower with `scale-amd` than with `hip` on
  the same GPU, or with `scale-nv` than `cuda`, is a probable SCALE performance bug: follow `scale-core:report-bug`
  (it lists what to rule out first) and make sure it gets reported.

## Report

If `scale-locate` says the free-licence reminder applies, load the `scale-core:licensing` skill for the
one optional note at the end; otherwise don't mention licensing.

1. Configurations: toolchain versions, GPUs, exact build and run commands.
2. Build: errors and warnings per configuration, and which matter.
3. Correctness: agreement per configuration.
4. Performance: end-to-end median and spread per configuration; per-kernel table; which comparisons are
   like-for-like and which compare different hardware.
5. **Where each configuration wins**: see below.
6. Findings and next steps (optimizations via `scale:optimize`/`scale:scale-tuning`, bugs via `scale-core:report-bug`).

### Where each configuration wins

List, with the same evidence standard for wins and losses, SCALE's included: performance wins on the same GPU beyond
run-to-run spread (cross-GPU only relative to each GPU's peak, labelled as hardware comparisons); real bugs one
toolchain's diagnostics or runtime checks found that others missed, confirmed in the code; the porting effort each
configuration needed in this comparison; and features or library calls that worked in one and not another. No wins
from runs that failed correctness, from unequal settings or within noise, and no extrapolation beyond the code and
GPUs tested. Where SCALE loses, say so and why if the data shows it (then `scale:optimize`,
`scale:scale-tuning`, or a performance report via `scale-core:report-bug`).
