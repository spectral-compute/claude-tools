---
name: cmake
description: Set up and fix CMake builds of CUDA projects with SCALE - picking up SCALE's nvcc, CUDA architectures for AMD targets, find_package(CUDAToolkit), rpath, separable compilation, compile_commands.json, and stale build directories. Use when the user's CMake project should build with SCALE or fails to configure/build with it, e.g. "set up CMake for SCALE", "CMake can't find CUDA", "what should CMAKE_CUDA_ARCHITECTURES be for AMD", "it still uses NVIDIA's nvcc".
argument-hint: "[project dir or problem]"
---

# CMake with SCALE

**SCALE** (https://docs.scale-lang.com) presents itself to build systems as a CUDA toolkit, so most CMake projects
build unchanged inside `scaleenv`. Project or problem: `$ARGUMENTS`. Check `scale:project-notes` for the
configure and build commands that already worked; record new ones.

This describes SCALE as a user sees it in public releases. When the work is on SCALE's own source, that source
and its documentation take precedence over anything here, which may lag behind.

## Configure

```sh
source <install>/bin/scaleenv <target> && cmake -S . -B build-scale -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=ON
```

- **One build directory per toolchain and target.** CMake caches the compiler and what it detected; never reuse an
  NVIDIA build directory for SCALE or the other way round. After a toolchain change, failures like `No known features
  for CXX compiler` mean a stale directory: start a fresh one rather than deleting parts of `CMakeFiles`.
- **Check the compiler**: `grep CMAKE_CUDA_COMPILER: build-scale/CMakeCache.txt` should point into the SCALE install.
  CMake identifies it as NVIDIA's (SCALE's `nvcc` presents itself that way for compatibility); `nvcc --version` in
  the same environment shows it's SCALE. `scaleenv` also makes builds fail if NVIDIA's `nvcc` is used by accident.
- **`find_package(CUDAToolkit)`** finds the SCALE target directory that `scaleenv` points `CUDA_PATH` at; projects
  using the old `FindCUDA` module work too.
- **Run time**: `CMAKE_INSTALL_RPATH_USE_LINK_PATH=ON` lets built binaries find SCALE's libraries without
  `scaleenv`; otherwise keep `scaleenv` active when running them.

## CUDA architectures

- Under `scaleenv <amd target>`, compute capabilities map to that AMD target, so the project's existing
  `CMAKE_CUDA_ARCHITECTURES` or `-arch=sm_XX` flags work as they are. Build one AMD target per build directory.
- To name the AMD target explicitly, pass it where the project passes `-arch` (SCALE's `nvcc` accepts e.g.
  `-arch gfx1100`). Projects that choose code paths by compute capability can be steered with a ccmap file (see
  `scale:porting`).

## Common fixes

- **Separable compilation** (device functions defined in other files, `extern __device__`): enable it as on NVIDIA
  (`CUDA_SEPARABLE_COMPILATION ON` / `-rdc=true`). Missing it shows up as error 302 at the first launch
  (`scale:porting`, "Error 302 at the first launch").
- **Host-only translation units including CUDA headers** need the same include paths the CUDA targets get; link
  `CUDA::cudart` (from `CUDAToolkit`) rather than hard-coding library paths.
- **Hard-coded NVIDIA paths** (`/usr/local/cuda/...`) in the project bypass `scaleenv`; replace them with
  `CUDAToolkit` variables (portable, works with NVIDIA too).
- **Language server**: `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` writes `compile_commands.json`; see
  `scale-lsp:configure` (from the `scale-lsp` plugin, if installed).
- Run long builds in the background with output to a log (`scale:environment`, "Running commands").
