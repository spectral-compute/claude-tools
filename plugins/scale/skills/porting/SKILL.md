---
name: porting
description: Get an existing CUDA project building, correct and fast on AMD GPUs with SCALE - build setup with scaleenv, CMake, compile errors and warnings, results that differ from NVIDIA, crashes, and performance gaps. Use when the user is moving a CUDA codebase to SCALE or AMD, or asks why it builds, behaves or performs differently there - e.g. "build my CUDA project for AMD", "compile this with SCALE", "it works with nvcc but not SCALE", "get this running on my Radeon/MI300".
argument-hint: "[project dir or problem]"
---

# Porting CUDA code to SCALE

**SCALE** (https://docs.scale-lang.com) builds CUDA code unmodified for AMD GPUs: its `nvcc` accepts NVIDIA's
command line, and `scaleenv` points build systems at it. Porting is mostly *building, verifying and measuring*, not
rewriting. Context: `$ARGUMENTS`.

This describes SCALE as a user sees it in public releases. When the work is on SCALE's own source, that source
and its documentation take precedence over anything here, which may lag behind.

Work in stages and don't skip ahead: a performance comparison of a build that gives wrong answers is meaningless.

**If anything looks like a SCALE bug** (a compiler crash, a missing API, wrong results or a crash that doesn't happen
with NVIDIA CUDA), follow the `scale:report-bug` skill: confirm SCALE is the cause, write a minimal reproducer,
and get it reported. A workaround in the user's code doesn't replace the report.

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see
`scale:project-notes`).

## 1. Build

CMake projects: see `scale:cmake` for configuring, architectures and stale build directories.

```sh
source /opt/scale/bin/scaleenv gfx1100      # <install>/bin/scaleenv <AMD target>; `amdgpu-arch` prints the target
nvcc --version                              # must report SCALE, not NVIDIA
```

- Pick the install and run every command as described in `scale:environment` ("Which SCALE", "Running
  commands"): each command starts with a fresh shell, so source `scaleenv` in it unless one is already active, and
  run long builds in the background.
- Build the project the way it's normally built, in a **separate build directory** (e.g. `build-scale/`), so the
  user's existing NVIDIA build stays untouched. With CMake, `-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=ON` helps binaries
  find SCALE's libraries at run time; otherwise keep `scaleenv` active when running them.
- `NVCC_APPEND_FLAGS=--require-scale` makes the build fail if NVIDIA's `nvcc` gets used by accident.
- Hard-coded `-arch=sm_XX`/`-gencode` flags are fine: under `scaleenv` they map to the AMD target. SCALE's `nvcc` also
  accepts AMD targets directly (`-arch gfx1100`). Code that picks paths by compute capability, multi-arch builds and
  NVRTC can be steered with a ccmap file (`SCALE_CCMAP`, or `~/.scale/ccmap.conf`), which maps compute capabilities
  to AMD targets; see SCALE's "Compute Capability Mapping" docs.
- **CMake caches the compiler and what it detected.** Never switch an existing build directory between NVIDIA's
  `nvcc` and SCALE's; use one build directory per toolchain. If configure fails after a toolchain change (compiler
  checks failing, `No known features for CXX compiler`), start a fresh build directory rather than deleting parts of
  `CMakeFiles`.
- "No such function: cudaXxx/cuXxx" or a missing CUDA library function is a gap in SCALE: report it
  (`scale:report-bug`), don't stub it out silently.

### Nix

If the system or project uses Nix (`scale-nix-detect <project dir>`), build inside the project's nix environment and
follow `scale:environment` ("Nix"), including when to mention SCALE's Nix flake.

### Error 302 at the first launch

`cudaErrorSharedObjectSymbolNotFound` (302) at the first kernel launch means the GPU code of that binary or library
failed to load because a device symbol is undefined. It's module-wide: every kernel in it fails, not just the one
using the symbol. Find the symbol:

```sh
mkdir -p keep && nvcc <usual flags> -keep -keep-dir=keep -c file.cu -o /dev/null
<install>/llvm/bin/llvm-nm keep/*-gfx*.o | grep ' U ' | c++filt   # device object; SCALE's llvm-nm, not the system one
```

An undefined function from the program (a device function defined in another file without `-rdc=true`, a missing
definition) is the program's to fix; an undefined CUDA API or library function is a SCALE gap
(`scale:report-bug`).

## 2. Fix what the compiler finds

SCALE's compiler is clang-based and stricter than NVIDIA's. Read warnings, not just errors:

- **Warp-mask truncation warnings** (a `__ballot_sync`/`__activemask` result stored in a 32-bit integer) are real bugs
  on 64-wide-warp GPUs (GFX9/CDNA) when building for the native warp size. SCALE's `nvcc` emulates 32-wide warps by
  default, where such code works. Fix with `auto`. A literal `32` used as the warp size is the same bug; use
  `warpSize`. Details in the `scale:scale-tuning` skill.
- Implicit conversion and undefined-behaviour warnings are often genuine bugs that NVIDIA's compiler let through.
- Fixes should keep the code building with NVIDIA's `nvcc`. If a SCALE-specific path is unavoidable, guard it with
  `#ifdef __REDSCALE__`.
- Code that selects paths by `__CUDA_ARCH__` / compute capability may pick a path meant for specific NVIDIA hardware;
  check which path is compiled for AMD.
- Valid code the SCALE compiler rejects, or a compiler crash, is a SCALE bug: `scale:report-bug`.

## 3. Verify correctness

- Run the project's tests under the SCALE build. If there's a known-good NVIDIA build or reference output, compare
  outputs: exact for integers, with the project's tolerance (or a stated default) for floating point. Small
  floating-point differences can come from FMA contraction, fast-math, different math library implementations, or
  reduction order; large ones usually mean a bug.
- If floating-point results differ from NVIDIA's, check which floating-point flags the SCALE build uses:
  `nvcc -### -c file.cu 2>&1 | tr ' ' '\n' | grep -E 'reassoc|fast|contract'`. If `-mreassociate` or fast-math
  flags show up without the project asking for them, rebuild with `-fno-associative-math` (or `-fno-fast-math`); if
  that restores NVIDIA's results, keep the flag and report the default (`scale:report-bug`).
- The reference build itself may not compile with NVIDIA's `nvcc` if the code relies on something SCALE accepts and
  NVIDIA doesn't (e.g. `nvtxNameCuda*` without `#include <nvtx3/nvToolsExtCudaRt.h>`). Make the smallest portable fix
  (in a branch or copy), tell the user, then build the reference.
- `SCALE_EXCEPTIONS=1` makes every CUDA API error throw with a description, which exposes errors the program ignores.
- `cudaErrorDeviceNotLicensed` / `CUDA_ERROR_DEVICE_NOT_LICENSED` ("device not licensed") means the installed SCALE
  edition isn't licensed for that GPU (for example the free edition with some data-center GPUs). It's a licensing
  matter, not a bug: tell the user, point them to https://scale-lang.com or hello@spectralcompute.com for an edition
  that covers the GPU, and stop work that needs that GPU.
- Built for the native warp size (`-DSCALE_WARP_SIZE=SCALE_WARP_SIZE_NATIVE`, or SCALE's `clang`), warp-size assumptions
  are the most common cause of wrong results that appear only on 64-wide-warp GPUs.
- Crashes, hangs or wrong results: debug them with `scale:debug`.
- Correct with NVIDIA CUDA but wrong or crashing with SCALE: don't conclude either way yet. `scale:report-bug`
  lists how to tell a SCALE bug from undefined behaviour that NVIDIA happens to tolerate.

## 4. Make it fast

1. Profile the SCALE build (`scale:profile`, then `scale:analyze`; needs a SCALE with `scaleprof`, see
   `scale-locate`, and never the legacy `redscale_profiler`): find out whether it's host-bound, which kernels dominate
   and why.
2. Try SCALE/AMD-specific options first, since they're cheap (`scale:scale-tuning`: fast-math/strict-aliasing flags,
   native warp size, managed memory/XNACK, compute-capability paths).
3. Then general optimisations with the `scale:optimize` loop.
4. To know how good "good" is, compare with another toolchain on the same hardware (HIP on the AMD GPU) or with the
   NVIDIA build: `/scale:cross-compare`. Hardware differences make cross-vendor numbers easy to misread; that
   skill explains how to compare fairly.
5. Severe slowness is a bug, not just a tuning problem: something about 2x or more slower with SCALE than with HIP or
   NVIDIA's `nvcc` on the same GPU, or pathologically slow (e.g. API calls taking milliseconds), goes to
   `scale:report-bug` (it lists what to rule out first).
