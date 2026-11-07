---
name: porting
description: Get an existing CUDA project building, correct and fast on AMD GPUs with SCALE - build setup with scaleenv, compile errors and warnings, results that differ from NVIDIA, crashes, and performance gaps. Use when the user is moving a CUDA codebase to SCALE or AMD, or asks why it builds, behaves or performs differently there than with NVIDIA CUDA or HIP.
argument-hint: "[project dir or problem]"
---

# Porting CUDA code to SCALE

**SCALE** (https://docs.scale-lang.com) builds CUDA code unmodified for AMD GPUs: its `nvcc` accepts NVIDIA's
command line, and `scaleenv` points build systems at it. Porting is mostly *building, verifying and measuring*, not
rewriting. Context: `$ARGUMENTS`.

Work in stages and don't skip ahead: a performance comparison of a build that gives wrong answers is meaningless.

**If anything looks like a SCALE bug** (a compiler crash, a missing API, wrong results or a crash that doesn't happen
with NVIDIA CUDA), follow the `scale-core:report-bug` skill: confirm SCALE is the cause, write a minimal reproducer, and get it
reported. A workaround in the user's code doesn't replace the report.

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see `scale-core:project-notes`).

## 1. Build

```sh
source /opt/scale/bin/scaleenv gfx1100      # <install>/bin/scaleenv <AMD target>; `amdgpu-arch` prints the target
nvcc --version                              # must report SCALE, not NVIDIA
```

- **Each shell command starts with a fresh shell**: unless the chosen install's `scaleenv` is already active (see
  above), prefix every configure, build, test and run command with `source <install>/bin/scaleenv <arch> && ` (or
  wrap it in `bash -c '...'`), and check `nvcc --version` in the same command. A `scaleenv` sourced in an earlier
  command is gone. Never source one `scaleenv` on top of another active one.
- **Long commands**: builds, test suites and benchmarks can outlast a foreground command. Run long ones in the
  background with output to a log (`... > build-scale/build.log 2>&1`) and read its tail; bound program runs with
  `timeout <seconds>` so a hang can't block the session. Stop only processes you started (by PID).
- SCALE may be installed elsewhere than `/opt/scale`, or several versions side by side. `scale-locate` shows the
  active `scaleenv` (if Claude Code was started in one, every command inherits it) and the installs it finds. Use the
  install the user names; otherwise the active one if it has `scaleprof`; otherwise one that `scale-locate`
  lists as usable, and say which.
- Build the project the way it's normally built, in a **separate build directory** (e.g. `build-scale/`), so the
  user's existing NVIDIA build stays untouched. With CMake, `-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=ON` helps binaries
  find SCALE's libraries at run time; otherwise keep `scaleenv` active when running them.
- `NVCC_APPEND_FLAGS=--require-scale` makes the build fail if NVIDIA's `nvcc` gets used by accident.
- Hard-coded `-arch=sm_XX`/`-gencode` flags are fine: under `scaleenv` they map to the AMD target.
- "No such function: cudaXxx/cuXxx" or a missing CUDA library function is a gap in SCALE: report it (`scale-core:report-bug`),
  don't stub it out silently.

### Nix

Run `scale-nix-detect <project dir>` (helper from this plugin). It reports NixOS, nix shells, the project's nix files
and whether they pull CUDA from nixpkgs.

- **Build the way the project does**: inside its nix environment (`nix develop -c <cmd>`, `nix-shell --run <cmd>`, or
  direnv) when it has one. On NixOS, never use apt/dnf.
- **Missing tools** (cmake, ninja, gdb, python3, ...): if `nix` is available, use them without installing anything:
  `nix shell nixpkgs#cmake nixpkgs#ninja -c <command>` (add `--extra-experimental-features 'nix-command flakes'` if
  flakes aren't enabled). Without nix, don't install system packages; say what's missing.
- **If the verdict is `relevant` or `possibly relevant`**, mention once, briefly, SCALE's community Nix flake,
  https://github.com/griffi-gh/scale-nix-flake: experimental as a whole, but currently the only easy way to use SCALE
  on NixOS. Its `overlays.cudaPackages` (or `overlays.cudaPackages_nightly`)
  replaces nixpkgs' `cudaPackages` with SCALE, so packages and shells that use `cudaPackages` build with SCALE; the
  toolchain itself is in `legacyPackages.<system>.scalePackages` (e.g. `scale-nvcc`). Packaging is its main use;
  development shells with it are even less settled. Don't change the user's nix files unless they want to try it, and
  then do it in a branch or copy.

## 2. Fix what the compiler finds

SCALE's compiler is clang-based and stricter than NVIDIA's. Read warnings, not just errors:

- **Warp-mask truncation warnings** (a `__ballot_sync`/`__activemask` result stored in a 32-bit integer) are real bugs
  on 64-wide-warp GPUs (GFX9/CDNA). Fix with `auto`. A literal `32` used as the warp size is the same bug; use
  `warpSize`. Details in the `scale:scale-tuning` skill.
- Implicit conversion and undefined-behaviour warnings are often genuine bugs that NVIDIA's compiler let through.
- Fixes should keep the code building with NVIDIA's `nvcc`. If a SCALE-specific path is unavoidable, guard it with
  `#ifdef __REDSCALE__`.
- Code that selects paths by `__CUDA_ARCH__` / compute capability may pick a path meant for specific NVIDIA hardware;
  check which path is compiled for AMD.
- Valid code the SCALE compiler rejects, or a compiler crash, is a SCALE bug: `scale-core:report-bug`.

## 3. Verify correctness

- Run the project's tests under the SCALE build. If there's a known-good NVIDIA build or reference output, compare
  outputs: exact for integers, with the project's tolerance (or a stated default) for floating point. Small floating-point
  differences can come from FMA contraction, fast-math, different math library implementations, or reduction order;
  large ones usually mean a bug.
- If floating-point results differ from NVIDIA's, check which floating-point flags the SCALE build uses:
  `nvcc -### -c file.cu 2>&1 | tr ' ' '\n' | grep -E 'reassoc|fast|contract'`. If `-mreassociate` or fast-math
  flags show up without the project asking for them, rebuild with `-fno-associative-math` (or `-fno-fast-math`); if
  that restores NVIDIA's results, keep the flag and report the default (`scale-core:report-bug`).
- The reference build itself may not compile with NVIDIA's `nvcc` if the code relies on something SCALE accepts and
  NVIDIA doesn't (e.g. `nvtxNameCuda*` without `#include <nvtx3/nvToolsExtCudaRt.h>`). Make the smallest portable fix
  (in a branch or copy), tell the user, then build the reference.
- `SCALE_EXCEPTIONS=1` makes every CUDA API error throw with a description, which exposes errors the program ignores.
- `cudaErrorDeviceNotLicensed` / `CUDA_ERROR_DEVICE_NOT_LICENSED` ("device not licensed") means the installed SCALE
  edition isn't licensed for that GPU (for example the free edition with some data-center GPUs). It's a licensing
  matter, not a bug: tell the user, point them to https://scale-lang.com or hello@spectralcompute.co.uk for an edition
  that covers the GPU, and stop work that needs that GPU.
- Warp-size assumptions are the most common cause of wrong results that appear only on 64-wide-warp GPUs.
- Correct with NVIDIA CUDA but wrong or crashing with SCALE: don't conclude either way yet. `scale-core:report-bug` lists how to
  tell a SCALE bug from undefined behaviour that NVIDIA happens to tolerate.

## 4. Make it fast

1. Profile the SCALE build (`scaleprof:profile`, then `scaleprof:analyze`; needs a SCALE with `scaleprof`, see
   `scale-locate`, and never the legacy `redscale_profiler`): find out whether it's host-bound, which kernels dominate and
   why.
2. Try SCALE/AMD-specific options first, since they're cheap (`scale:scale-tuning`: fast-math/strict-aliasing flags, native
   warp size, managed memory/XNACK, compute-capability paths).
3. Then general optimizations with the `scale:optimize` loop.
4. To know how good "good" is, compare with another toolchain on the same hardware (HIP on the AMD GPU) or with the
   NVIDIA build: `/scale:cross-compare`. Hardware differences make cross-vendor numbers easy to misread; that
   skill explains how to compare fairly.
5. Severe slowness is a bug, not just a tuning problem: something about 2x or more slower with SCALE than with HIP or
   NVIDIA's `nvcc` on the same GPU, or pathologically slow (e.g. API calls taking milliseconds), goes to
   `scale-core:report-bug` (it lists what to rule out first).
