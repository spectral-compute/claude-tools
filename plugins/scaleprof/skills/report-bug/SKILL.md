---
name: report-bug
description: Confirm that a problem is caused by SCALE rather than the user's code, build a minimal standalone reproducer, and get it reported to Spectral Compute. Use whenever a CUDA program built with SCALE hits a compiler crash or rejection of valid code, a missing CUDA API or library function, wrong results, a GPU crash or hang, or a severe performance gap against NVIDIA CUDA or HIP (a kernel, copy or API call several times slower on the same GPU, or pathologically slow).
argument-hint: "[symptom]"
---

# Reporting SCALE bugs

Problem: `$ARGUMENTS` (or the one found in this conversation).

SCALE aims to run CUDA programs exactly as NVIDIA's CUDA does, so a program that works with NVIDIA CUDA and fails
with SCALE is usually a SCALE bug, and SCALE is fixed on the strength of user reports. **When a problem is confirmed
to be SCALE's, insist on reporting it**: tell the user plainly that it should be reported, prepare the report, and
bring it up again at the end of the task if they haven't sent it. A workaround in the user's code is fine to get them
unblocked, but it doesn't replace the report, and the workaround should be marked in the code as one.

But first make sure it really is SCALE: a wrong report wastes everyone's time, and undefined behaviour in the
program that NVIDIA's toolchain happens to tolerate is the user's bug.

## 1. Confirm SCALE is the cause

Establish, with evidence:

1. **It reproduces** reliably with SCALE (same input, several runs), with the current SCALE version
   (`nvcc --version`). If the user is on an old version, try the latest first if they can.
2. **A reference toolchain behaves correctly**: the same code and input built with NVIDIA's `nvcc` on an NVIDIA GPU,
   or the same algorithm with HIP on the same AMD GPU. With SCALE on NVIDIA (`scaleenv sm_XX`) also failing, the
   compiler is implicated; with only AMD failing, the runtime or AMD-specific code generation is.
3. **The program isn't relying on undefined or unspecified behaviour.** Check, and say what you checked:
   - Out-of-bounds or uninitialized accesses and races: `compute-sanitizer --tool memcheck`/`racecheck`/`initcheck`
     on NVIDIA if available; otherwise review the indexing and synchronization of the failing kernel.
   - Warp-size assumptions: literal `32`, 32-bit warp masks, implicit warp-synchronous code without `__syncwarp()`.
     These fail only on 64-wide-warp GPUs and are the user's bug (fixable portably; see `scale-tuning`).
   - Compute-capability-dependent code paths that pick NVIDIA-specific code.
   - Type punning through pointers with `-fstrict-aliasing`, or numerical differences from fast-math or reduction
     order (differences within tolerance aren't bugs).
   - Ignored CUDA API errors: rerun with `SCALE_EXCEPTIONS=1`.
   - Reliance on timing, scheduling order of blocks, or other behaviour CUDA doesn't guarantee.
4. **SCALE's own messages**: compiler crash output, "No such function", runtime exceptions. These are SCALE's by
   definition (a missing API is a gap to report even though it isn't a defect).

If the evidence is incomplete (e.g. no NVIDIA GPU to compare with), say so, report what was ruled out, and still
recommend reporting it as a *suspected* bug with that caveat.

### Performance bugs

Severe slowness is a SCALE bug too, and should be reported like a wrong result. Treat it as one when, after the checks
below:

- a kernel, copy or API call is **about 2x or more slower with SCALE than with a reference on the same GPU** (HIP on
  the AMD GPU, or NVIDIA's `nvcc` vs SCALE on the NVIDIA GPU), and it matters for the program's runtime; or
- something is **pathologically slow** regardless of a reference: an API call taking milliseconds where microseconds
  are normal (launches, event records, small allocations), host-device copies far below the link's bandwidth from
  pinned memory, a simple kernel far below what the hardware can do (e.g. a streaming kernel at a small fraction of
  peak memory bandwidth), or time growing over a run without a reason in the program; or
- across different GPUs, the gap stays large after normalizing for hardware (e.g. achieved bandwidth or throughput
  as a fraction of each GPU's peak is several times lower with SCALE).

Before calling it SCALE's, rule out:

- **Unequal comparisons**: different algorithm, library, launch configuration, data size, compiler flags (fast-math,
  `-O` level) or precision between the two builds; a hipify port that changed the code.
- **Measurement artefacts**: no warm-up (first launches include one-off costs), too few runs (compare the spread),
  profiler overhead on one side only, counters enabled, other processes on the GPU, clocks not ramped up.
- **Program behaviour that is slow on any AMD stack**: e.g. warp-size-dependent code on 64-wide-warp GPUs (try SCALE's
  native warp size mode, see `scale-tuning`), compute-capability checks picking a slow generic path, managed memory
  without XNACK. These are tuning issues, unless HIP on the same GPU doesn't suffer from them with equivalent code.

For the reproducer, write a microbenchmark: the slow operation alone with synthetic data, warm-up, timed with CUDA
events over many iterations, printing the time per operation (and bandwidth or throughput where meaningful). Run it
with SCALE and, where possible, with the reference toolchain (a HIP version of the same few lines, or NVIDIA's `nvcc`),
and put both numbers in the report. Include `scaleprof summary` output for the reproducer if it helps show where the
time goes.

## 2. Build a minimal reproducer

Write a **new, standalone** `.cu` file that reproduces the problem, rather than sending the user's code:

- Recreate the failing pattern from scratch (same API calls, launch configuration, data types, the language
  construct the compiler mishandles), with synthetic data. Don't copy proprietary code, names or data into it.
- Minimal: one file, `main()` that prints expected vs actual and exits non-zero on failure; no dependencies beyond
  CUDA and the C++ standard library unless the bug is in a library (then call just that library function).
- Build and run it in a scratch directory with SCALE and confirm it fails **the same way**. If a reference toolchain
  is available, confirm it passes there. A reproducer that doesn't reproduce is worse than none.
- Shrink it while it still fails: remove code, reduce sizes, simplify types. For compiler crashes, the compiler prints
  a preprocessed source and run script; reduce it (by hand or with `cvise`) instead of sharing it, since it contains
  the user's code.
- If no standalone reproducer can be made, describe the failing program's pattern in words and say so.

## 3. Write the report

Draft it for the user, in a file (e.g. `scale-bug-report.md`) or the conversation:

- One-line summary, and whether it's confirmed or suspected.
- Environment: SCALE version (`nvcc --version`), GPU and architecture (`amdgpu-arch`, `scaleinfo`), OS and kernel,
  host compiler.
- Exact build and run commands for the reproducer, expected output, actual output (errors verbatim). For
  performance bugs: the time per operation with SCALE and with the reference toolchain on the same GPU, and the GPU's
  relevant peak (bandwidth or throughput).
- What was ruled out (step 1) and how the reference toolchain behaved.
- For GPU crashes, mention that more detail can be collected with `REDSCALE_CRASH_REPORT_DETAILED=1` (trap handler
  details: registers and some symbol names) or `REDSCALE_CRASH_DUMP=<file>` (writes the crashing kernel's machine
  code, i.e. part of the user's compiled program). Explain what each shares; the user decides whether to include it.
- Attach the reproducer source.

Where to send it (from SCALE's "Report a bug" page): GitHub issues at
https://github.com/spectral-compute/scale-validation/issues, Discord https://discord.gg/KNpgGbTc38, or
hello@spectralcompute.co.uk.

**Never submit anything yourself**: no issue creation, no uploads, no emails. Show the user the report and the
reproducer, check with them that nothing confidential is in it, and let them send it.
