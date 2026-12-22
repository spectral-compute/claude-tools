---
name: scale-tuning
description: SCALE-specific performance and portability knowledge for CUDA code on AMD GPUs - compiler flags (fast-math, strict aliasing), warp size 32 vs 64, warp masks, compute-capability checks, SCALE language extensions, managed memory/XNACK, SCALE error and leak checking, inspecting generated code. Use when tuning or porting CUDA code built with SCALE, when code behaves or performs differently on AMD than on NVIDIA, or when choosing SCALE build options - e.g. "which flags should I use", "is warp size 64 a problem", "why does __ballot misbehave on AMD".
argument-hint: "[file or question]"
---

# Tuning CUDA code for SCALE on AMD GPUs

**SCALE** (https://docs.scale-lang.com) compiles unmodified CUDA and HIP for AMD and NVIDIA GPUs with its own `nvcc`. Code tuned for
NVIDIA usually runs well, but some assumptions don't carry over. Topic: `$ARGUMENTS`.

This describes SCALE as a user sees it in public releases. When the work is on SCALE's own source, that source
and its documentation take precedence over anything here, which may lag behind.

Always measure (the `scale:profile` / `scale:analyze` skills) before and after; follow the loop in the
`scale:optimize` skill. Keep changes compatible with NVIDIA's `nvcc` unless the user only targets SCALE: guard
SCALE-only code with `#ifdef __REDSCALE__`.

## Compiler flags

SCALE's `nvcc` is clang-based: clang's flags, diagnostic and floating-point pragmas and attributes work in it. It
aims to match NVIDIA's behaviour by default, which leaves some optimisations off. If results differ from NVIDIA's,
check the floating-point flags actually used: `nvcc -### -c file.cu 2>&1 | tr ' ' '\n' | grep -E
'reassoc|fast|contract'` (see `scale:porting`, step 3). Opt-ins, each to be measured, and kept only if results stay
within the project's tolerance (they can change results or expose undefined behaviour); say which you kept:

- `-use_fast_math`: same meaning as NVIDIA's (faster, less precise math functions, sqrt and division; denormals
  flushed to zero; FMA contraction).
- `-ffast-math` and other clang floating-point flags: more aggressive (assume no NaN/Inf, reassociation). Can be
  limited to regions with clang's floating-point pragmas, or applied per file. Math library calls keep their accuracy
  but drop handling of cases the flags rule out (e.g. infinities).
- `-fstrict-aliasing`: lets the compiler assume pointers to unrelated types don't alias. Can be a big win; breaks code
  that type-puns through pointers (undefined behaviour that NVIDIA's compiler happens to tolerate). Fix the punning
  (`memcpy`, `__float_as_int`, unions where allowed) rather than avoiding the flag. HIP's compiler has it on by
  default, so code that also has a HIP port often works with it unchanged.
- `-Xcompiler -fno-slp-vectorize`: stops the compiler packing scalar arithmetic into pairs of vector registers. In a
  kernel that already needs most of its registers (the build remarks show VGPRs near the cap, AGPRs or spills), the
  packing and the moves it adds can cost registers and occupancy. Try it there and keep it only if it measures
  faster; results don't change.

A quick experiment the SCALE docs suggest: build with `-ffast-math -fstrict-aliasing`, run the tests, and see whether
anything breaks or speeds up. Report both outcomes; keep the flags only if results stay correct, and say so.

## Facts from kernel launches

Recent SCALE compilers pass facts from a file's kernel launches into the kernel's device code: the largest block size
it's launched with, and which pointer arguments always get distinct allocations (so they can be treated as not
aliasing). Only for a kernel whose every launch the compiler sees in that file:

- It has internal linkage: `static` or in an anonymous namespace (only if no other file launches it). For `__global__`
  templates, `-static-global-template-stub=true` (on by default in CUDA 13 mode) does this for the host-side stubs.
- It's launched only with `<<<...>>>` in that file: handing it to `cudaLaunchKernel` or taking its address counts as a
  launch the compiler can't see.
- The file is built without `-rdc=true` (with it, template stubs stay shared between files).

`-fcuda-remarks` says which kernels get no facts and why ("other translation units can launch it", "a use of it could
launch it unseen").

## Looking at the generated code

When a kernel is unexpectedly slow, inspect what SCALE generates: get the exact compile command (`make VERBOSE=1`,
`ninja -v`), then add `-S --cuda-device-only` for the device assembly or `-emit-llvm` for LLVM IR. `-save-temps`
keeps all intermediates. Compare before and after a change rather than reading one listing in isolation.

To see the code that is actually in a built program, library or object, use `scaleprof isa` (static, no GPU work;
`isa --diff <old> <new>` for two builds): `scale:profile`, `isa-bw.md`. The assembly from `-S` can differ from it.

`nvcc -fcuda-remarks -c kernel.cu` prints remarks useful for tuning at compile time, before any profiler run: each
kernel's resource usage (registers, LDS, occupancy; `kernel-resource-usage`), stack sizes ("N stack bytes in function
..."; `stack-frame-layout`) and empty kernels. It composes with `--resource-usage` and `-keep`, and is a cheap way to
prune variants. It needs a SCALE recent enough to have it; older ones reject the flag.

A wave-uniform load (same address for every lane, e.g. a table entry or coefficient) can stay a vector load, which
costs registers and issue slots. `-fcuda-remarks` reports each one that the compiler could not make scalar and names
what blocks it, and `scaleprof isa` counts them. The usual blocker is a `__syncthreads()` before the load: load
before the barrier, or pass data no thread writes during the kernel as a `const T* __restrict__` kernel parameter,
which the compiler treats as read-only for the whole kernel, so such loads can be scalar loads even after a barrier.
A small table can also be passed by value in a struct kernel argument: its entries are then kernel arguments, which
are always read with scalar loads.

Write warp shuffles, reductions and scans as plain CUDA (`__shfl*_sync`, `__reduce*_sync`, shuffle loops): the
compiler maps them to AMD's DPP and permute instructions where it can and recognises warp reduction and prefix-sum
loops. Start there rather than with inline assembly or hand-written DPP. For a hot scan, check the ISA: if its stages
are `ds_bpermute_b32` rather than `_dpp`, a hand-written `__builtin_amdgcn_update_dpp` scan is worth trying and
measuring. A floating-point sum built from shuffles is only recognised when
reassociation is allowed (`-ffast-math`, or `#pragma clang fp reassociate(on)` around it). That changes rounding, so
the opt-in rules above apply: measure, re-run the correctness check, and keep it only within the project's tolerance.

The compiler also translates CUDA matrix code (`mma`/`wmma`) to AMD's matrix instructions (MFMA, gfx908 and
later). Where the compiler has that pass,
`-Rpass=wavefront-matrix-mulacc -Rpass-missed=wavefront-matrix-mulacc -Rpass-analysis=wavefront-matrix-mulacc` report
how matrix code was mapped and what was missed.

## Warp size

- AMD GFX9/CDNA GPUs (e.g. MI-series) have 64-wide warps (wavefronts); RDNA GPUs (GFX10-12) run 32-wide.
- SCALE's `nvcc` emulates 32-wide warps by default, so code that assumes 32 works. Most code is unaffected, but on
  64-wide GPUs some patterns (e.g. control flow sending alternating 32-thread halves different ways) get slow.
- Native mode, `-DSCALE_WARP_SIZE=SCALE_WARP_SIZE_NATIVE`, removes the emulation cost but requires warp-size-agnostic
  code:
  - Use `warpSize`, never a literal `32`, for warp-related sizes and indices.
  - Hold warp masks (`__ballot_sync`, `__activemask`, ...) in `auto` variables: on SCALE they are `cudaLaneMask_t`
    (as wide as the warp), on NVIDIA `unsigned`. SCALE's compiler warns when a mask is truncated to 32 bits: treat
    those warnings as bugs.
  - Shuffle-based reductions should loop from `warpSize / 2` down.
- Three numbers, three meanings: host-side queries (`cudaGetDeviceProperties().warpSize`, `cudaDevAttrWarpSize`, and so
  `scaleinfo`) always report 32 on SCALE, since the host can't know how the device code was compiled; device-side
  `warpSize` follows the compile mode (32 emulated, 64 native on wave64 GPUs); `scaleprof summary`'s "Warp size" is
  the hardware's wave (64 on CDNA). Reason about occupancy and block sizes from the hardware number.
- Code built in either mode links together. Measure before switching: the gain depends on the code.
- Block sizes should be multiples of the hardware warp size (64 on wave64 GPUs).

## Compute capability checks

CUDA code often picks code paths with `__CUDA_ARCH__` or the reported compute capability (e.g. "use the fast path on
sm_80+"). On SCALE these numbers are mapped to the AMD target and don't describe the AMD hardware, so a program may
take a slower generic path, or a path built around NVIDIA-only features. When a kernel is unexpectedly slow, check
which branch it compiles and runs, and consider selecting paths by measured performance or by `__REDSCALE__`.

## SCALE language extensions

Guard with `#ifdef __REDSCALE__` to keep NVIDIA builds working.

- `[[clang::loop_unroll N]]`: like `#pragma unroll N`, but `N` can be a template parameter, so unroll depth can be
  tuned per instantiation (trade-off: ILP vs registers).
- `__builtin_provable(cond)`: compile-time-true only where the optimiser can prove `cond`; lets a function take a
  fast path for provably special cases without runtime branches or templates. Both paths must give identical results.

## Managed memory

On AMD, managed memory (`cudaMallocManaged`) pages only migrate between host and GPU if XNACK is enabled:
`SCALE_AMD_XNACK=1`, supported on most GFX9 GPUs (including MI-series), not on GFX10/11, and requiring correct BIOS
settings (SVM/HMM) with every AMD GPU in the system supporting it. Without it, managed memory behaves like pinned host
memory: GPU access to it goes over PCIe every time. Either way, `cudaMemPrefetchAsync` and `cudaMemAdvise` help more
on AMD than on NVIDIA. Measure with and without `SCALE_AMD_XNACK=1`: it doesn't speed up every program.

## Checking correctness on SCALE

The environment variables below are SCALE runtime features, so they only work for SCALE on AMD (on NVIDIA,
SCALE-built programs use NVIDIA's runtime; see `scale:environment`).

- `SCALE_EXCEPTIONS=1 ./app`: every CUDA API error throws a descriptive exception (`=2` prints it and continues), so
  ignored error codes surface. Use it after every change that touches API calls.
- `SCALE_DETECT_LEAKS=1 ./app`: reports leaked internal GPU work resources (e.g. undestroyed graphs/events) at exit.
- SCALE's compiler warnings are clang's, stricter than NVIDIA's: build with warnings visible and fix real issues
  (warp-mask truncation, implicit conversions) before tuning.
- Inline PTX is compiled for AMD by SCALE; it's supported, but hand-tuned PTX for NVIDIA hardware may not be the
  fastest form on AMD. Compare with plain CUDA C++ when such a kernel is hot.

## When SCALE itself misbehaves

Compiler crashes, valid code rejected, missing APIs, results or crashes that differ from NVIDIA CUDA after ruling out
the program's own undefined behaviour: follow the `scale:report-bug` skill.

## Code intelligence

The `scale-lsp` plugin (installed with `scale-all`) runs SCALE's clangd language server: go-to-definition, references, hover and SCALE
compiler diagnostics (including inside inline PTX) for `.cu` files. Use it while editing CUDA code. If the project has
no `.clangd` yet, set it up with the `scale-lsp:configure` (from the `scale-lsp` plugin, if installed) skill.
