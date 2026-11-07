---
name: cross-compare
description: Build and run the user's CUDA project with several toolchains - NVIDIA CUDA (nvcc), SCALE on NVIDIA, SCALE on AMD, HIP on AMD - and compare build diagnostics, correctness and performance fairly. Builds the project several times and runs it on GPUs, so only on the user's request.
argument-hint: "[toolchains to compare, e.g. scale-amd hip]"
disable-model-invocation: true
---

# Comparing CUDA, SCALE and HIP builds

Requested comparison: `$ARGUMENTS`. If unspecified, list what's available on this machine (below) and ask which
pairs to compare and what the benchmark is.

## The configurations

| Name | Build | Runs on | Profile with |
|---|---|---|---|
| `cuda` | NVIDIA's `nvcc` (no scaleenv) | NVIDIA GPU | `nsys` |
| `scale-nv` | `source <scale>/bin/scaleenv sm_XX`, SCALE's `nvcc` with NVIDIA's runtime | NVIDIA GPU | `nsys` |
| `scale-amd` | `source <scale>/bin/scaleenv gfxXXXX` | AMD GPU | `scaleprof` (`profile` skill) |
| `hip` | the project's HIP port or backend (`hipcc`, or `hipify-perl`/`hipify-clang` output) | AMD GPU | `rocprofv3` |

Detect what exists: `nvidia-smi`, `nvptx-arch`, `amdgpu-arch`, `command -v hipcc rocprofv3 nsys`, SCALE in
`/opt/scale` (ask if elsewhere). Don't install toolchains without asking.

**Which comparisons are fair:**

- **Same GPU, different toolchain** compares software: `cuda` vs `scale-nv` (compilers), `scale-amd` vs `hip`
  (whole stack on AMD). These answer "is SCALE doing a good job?".
- **Different GPUs** (`cuda` vs `scale-amd`) compares hardware *and* software together. Never report it as "SCALE is
  X% slower/faster" without the GPU models, their memory bandwidth and peak throughput, and clocks/power state;
  prefer expressing results relative to each GPU's peak (e.g. achieved bandwidth as % of peak).
- A `hip` build made with hipify is a different program: check whether hipify changed algorithms, library calls
  (cuBLAS → hipBLAS/rocBLAS) or launch parameters before attributing differences to the toolchain.

## 1. Build each configuration separately

- One build directory per configuration (`build-cuda/`, `build-scale-amd/`, ...), never reusing or modifying the
  user's own build directory or build files. Fresh shells per configuration, so environments don't leak (each
  `scaleenv` in its own `bash -c '...'`).
- Same build type and flags everywhere (e.g. Release, same `-O`), except what the toolchain requires. Record the
  exact commands.
- Collect warnings and errors per configuration and compare: SCALE's diagnostics are stricter and often find real
  bugs (warp-mask truncation, implicit conversions) that the others accept; report those to the user.
- If a configuration fails to build valid code, or with "No such function", that's a SCALE gap or bug for
  `scale-*`: follow `report-bug`.

## 2. Correctness first

Run the same tests/inputs on every configuration and compare outputs (exact for integers, agreed tolerance for
floating point). Don't compare the performance of a configuration that gives wrong results. Disagreements: work out
which configuration is wrong; if it's SCALE and the cause is confirmed, `report-bug`.

## 3. Performance

- Same benchmark, input and settings; warm-up run first; at least 3 timed runs per configuration; report median and
  spread. Make sure nothing else is using the GPUs (`nvidia-smi`, `amd-smi`).
- End-to-end time first (the user's metric), then per-kernel GPU time to explain it:
  - `scale-amd`: `scaleprof run -o scale.scaleprof --trace ./app ...`, then `scaleprof summary` or
    `scaleprof-query scale.scaleprof.json.gz kernels`.
  - `hip`: `rocprofv3 --kernel-trace --memory-copy-trace --stats -d rocprof-out -f csv -- ./app ...`
    (kernel statistics in the `*kernel_stats.csv` output).
  - `cuda` / `scale-nv`: `nsys profile --trace=cuda,nvtx -o nsys-run ./app ...`, then
    `nsys stats --report cuda_gpu_kern_sum,cuda_api_sum --format csv nsys-run.nsys-rep`.
  - Profilers add different overheads; compare kernel times across tools, but end-to-end times only from runs
    without profilers.
- Match kernels across configurations by name (demangled; HIP and CUDA builds usually keep the same kernel names).
  Present one table: kernel, launches and total time per configuration, ratio.
- Explain the big differences with the `analyze` method (memory-, compute- or latency-bound on each GPU, occupancy,
  launch overhead). A kernel, copy or API call about 2x or more slower with `scale-amd` than with `hip` on the same
  GPU, or with `scale-nv` than `cuda`, is a probable SCALE performance bug: follow `report-bug` (it lists what to rule
  out first) and make sure it gets reported.

## Report

1. Configurations: toolchain versions, GPUs, exact build and run commands.
2. Build: errors and warnings per configuration, and which matter.
3. Correctness: agreement per configuration.
4. Performance: end-to-end median and spread per configuration; per-kernel table; which comparisons are
   like-for-like and which compare different hardware.
5. **Where each configuration wins**: see below.
6. Findings and next steps (optimizations via `optimize`/`scale-tuning`, bugs via `report-bug`).

### Where each configuration wins

Make the strengths of each toolchain easy to find, SCALE's included, with the same evidence standard for wins and
losses:

- **Performance wins**: kernels, phases or end-to-end times where a configuration is faster than another *on the same
  GPU* by more than the run-to-run spread, with the numbers. Cross-GPU results only as relative-to-peak figures, and
  labelled as hardware comparisons.
- **Correctness and code-quality wins**: real bugs found by one toolchain's diagnostics or runtime checks that others
  missed (e.g. SCALE warnings about warp-mask truncation, errors surfaced by `SCALE_EXCEPTIONS=1`), each confirmed by
  looking at the code.
- **Porting effort**: what each configuration needed to build and run correctly: source changes (count and nature),
  build-system changes, workarounds. E.g. SCALE building the unmodified CUDA source vs a hipify port that needed
  manual fixes, or the reverse. Only what actually happened in this comparison.
- **Coverage**: features or library calls that worked in one configuration and not another.

Rules: list losses as prominently as wins; no wins from runs that failed correctness, from unequal settings (different
flags, inputs, or profiler on one side only), or within noise; and no extrapolation beyond the code and GPUs tested.
If SCALE loses somewhere, say so and say why if the data shows it: that's where `optimize`, `scale-tuning` or a
performance report via `report-bug` comes in.

Results stay with the user. Before they publish comparison numbers, suggest they state the full configuration and
check the licence terms of the tools and libraries involved.
