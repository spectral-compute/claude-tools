# Performance bugs

Severe slowness is a SCALE bug too, and should be reported like a wrong result. Treat it as one when, after the checks
below:

- a kernel, copy or API call is **about 2x or more slower with SCALE than with a reference on the same GPU** (HIP on
  the AMD GPU, or NVIDIA's `nvcc` vs SCALE on the NVIDIA GPU), and it matters for the program's runtime; or
- something is **pathologically slow** regardless of a reference: an API call taking milliseconds where microseconds
  are normal (launches, event records, small allocations), host-device copies far below the link's bandwidth from
  pinned memory (measured against the slowest PCIe link on the path, see `scaleprof:analyze` (from the `scaleprof`
  plugin, if installed)'s method, step 5, and ideally against HIP on the same GPU), a simple kernel far below what the
  hardware can do (e.g. a streaming kernel at a small fraction of peak memory bandwidth), or time growing over a run
  without a reason in the program; or
- across different GPUs, the gap stays large after normalizing for hardware (e.g. achieved bandwidth or throughput
  as a fraction of each GPU's peak is several times lower with SCALE).

Before calling it SCALE's, rule out:

- **Unequal comparisons**: different algorithm, library, launch configuration, data size, compiler flags (fast-math,
  `-O` level) or precision between the two builds; a hipify port that changed the code.
- **Measurement artefacts**: no warm-up (first launches include one-off costs), too few runs (compare the spread),
  profiler overhead on one side only, counters enabled, other processes on the GPU, clocks not ramped up.
- **Program behaviour that is slow on any AMD stack**: e.g. warp-size-dependent code on 64-wide-warp GPUs (try SCALE's
  native warp size mode, see `scale:scale-tuning` (from the `scale` plugin, if installed)), compute-capability checks
  picking a slow generic path, managed memory without XNACK. These are tuning issues, unless HIP on the same GPU
  doesn't suffer from them with equivalent code.

For the reproducer, write a microbenchmark: the slow operation alone with synthetic data, warm-up, timed with CUDA
events over many iterations, printing the time per operation (and bandwidth or throughput where meaningful). Run it
with SCALE and, where possible, with the reference toolchain (a HIP version of the same few lines, or NVIDIA's `nvcc`),
and put both numbers in the report. Include `scaleprof summary` output for the reproducer if it helps show where the
time goes.

