---
name: debug
description: Systematically debug a CUDA program that crashes, hangs, errors or gives wrong results with SCALE on an AMD GPU - make errors visible, find the failing call or kernel, classify the symptom, narrow it to a minimal case, then fix the program or hand a SCALE bug to report-bug. Use when the user says e.g. "it crashes on AMD", "works with nvcc but not SCALE", "illegal memory access", "the kernel hangs", "results are wrong/different on AMD", "cudaErrorLaunchFailure".
argument-hint: "[program or symptom]"
---

# Debugging CUDA programs on SCALE

**SCALE** (https://docs.scale-lang.com) compiles unmodified CUDA for AMD GPUs. Problem: `$ARGUMENTS`.

Work from the outside in, and keep evidence for each step (command, output) so the conclusion can be checked. Check
`scale:project-notes` first; record what you find there.

## 1. Rule out the system

Follow `scale:environment` ("GPU"): if `scaleinfo` or a minimal CUDA program also fails, it's the machine
(driver, `/dev/kfd`, install), not the program. Make sure the program is built and run with the intended install.

## 2. Reproduce and make errors visible

- Find the smallest command and input that still fail, and run it bounded with `timeout`.
- Run with `SCALE_EXCEPTIONS=1`: every CUDA API error then throws with a description at the failing call, instead of
  surfacing later (`=2` prints instead). For a backtrace of where it was raised:
  `SCALE_EXCEPTIONS=1 gdb -batch -ex run -ex bt --args ./app ...`.
- Kernel errors are asynchronous: they show up at a later API call. To find the failing kernel, temporarily add
  `cudaDeviceSynchronize()` + `cudaGetLastError()` after launches (or after each phase, then narrow), in a debug branch
  or copy.
- Build with `-g -lineinfo` so backtraces have source lines.

## 3. Classify the symptom

| Symptom | Where to look |
|---|---|
| Build or link error, compiler crash | `scale:porting` ("Fix what the compiler finds"); a compiler crash on valid code is SCALE's |
| `cudaErrorSharedObjectSymbolNotFound` (302) at the first launch | `scale:porting` ("Error 302 at the first launch") |
| "device not licensed" | `scale:environment` ("GPU"): licensing, not a bug |
| Host crash (segfault, abort) | `gdb -batch -ex run -ex bt --args ./app ...`; check API errors first (step 2) |
| Illegal address / launch failure in a kernel | Out-of-bounds indexing, wrong sizes, use-after-free, uninitialised pointers; on NVIDIA, `compute-sanitizer --tool memcheck` finds these quickly |
| Hang | `gdb -p <pid> -batch -ex 'thread apply all bt 20' \| head -200`; kernels spinning on flags written by other blocks or streams (no forward-progress guarantee), `__syncthreads()` in divergent code, warp-synchronous code assuming 32 lanes |
| Wrong or different results | Below |

## 4. Wrong results

1. Compare with a reference (NVIDIA build or known-good output) stage by stage: dump intermediate buffers after
   each kernel and find the first one that differs.
2. Usual causes, most common first:
   - **Warp size**: literal `32`, 32-bit warp masks from `__ballot_sync`/`__activemask`, shuffles assuming 32 lanes;
     wrong only on 64-wide-warp GPUs (GFX9/CDNA) in builds for the native warp size; SCALE's `nvcc` emulates 32 by
     default. See `scale:scale-tuning`.
   - **Uninitialized memory** that happens to be zero on NVIDIA (`compute-sanitizer --tool initcheck` there).
   - **Races** (shared memory without barriers, missing stream ordering); `compute-sanitizer --tool racecheck` on
     NVIDIA.
   - **Floating-point differences**: contraction, fast-math, reduction order. Check the flags the build uses
     (`scale:porting`, step 3); small differences within tolerance aren't bugs.
   - **Compute-capability-dependent code paths** taking a different branch on AMD.
3. If the program does nothing undefined and still behaves differently than with NVIDIA CUDA, it's probably SCALE's:
   continue with `scale:report-bug`.

## 5. Fix and confirm

Fix the program's own bugs portably (they should build and behave the same with NVIDIA's `nvcc`), in a branch or
copy, and confirm with the original reproducer and the project's tests. Remove temporary debug synchronisations
afterwards. Summarize: symptom, root cause with evidence, fix, and how it was verified.
