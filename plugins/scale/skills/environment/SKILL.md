---
name: environment
description: How to find and use the right SCALE install and run commands with it - installs and the active scaleenv, kinds of builds and editions, SCALE on AMD vs NVIDIA, the scaleprof requirement (never the legacy redscale_profiler or SCALE_PROFILE), GPU checks and "device not licensed" errors, shared machines, Nix, and running long commands. Use before building, running or profiling anything with SCALE, and for setup questions - e.g. "which SCALE am I using", "how do I use scaleenv", "nvcc isn't SCALE's", "no GPU found", "SCALE on NixOS".
---

# The SCALE environment

**SCALE** (https://docs.scale-lang.com) compiles unmodified CUDA for AMD GPUs; its `nvcc` replaces NVIDIA's, and
`scaleenv` points build systems at it. Check the project notes first (`scale:project-notes`): most of this only
needs detecting once per project.

This describes SCALE as a user sees it in public releases. When the work is on SCALE's own source, that source
and its documentation take precedence over anything here, which may lag behind.

## SCALE on AMD vs SCALE on NVIDIA

SCALE's compiler targets both vendors, but its runtime is only used on AMD:

| | Build | Runtime and libraries | GPU |
|---|---|---|---|
| NVIDIA CUDA | NVIDIA's `nvcc` | NVIDIA's | NVIDIA |
| **SCALE on NVIDIA** | SCALE's `nvcc` (`scaleenv sm_XX`) | **NVIDIA's** CUDA runtime and libraries | NVIDIA |
| **SCALE on AMD** | SCALE's `nvcc` (`scaleenv gfxXXXX`) | **SCALE's** runtime and libraries | AMD |

So everything that lives in SCALE's runtime applies to SCALE on AMD only:

- **`scaleprof`** records through SCALE's runtime: it profiles SCALE-on-AMD programs only. For SCALE on NVIDIA (or
  NVIDIA CUDA), use NVIDIA's tools (`nsys`, `ncu`, `compute-sanitizer`).
- **Runtime environment variables** (`SCALE_EXCEPTIONS`, `SCALE_DETECT_LEAKS`, `SCALE_AMD_XNACK`,
  `REDSCALE_CRASH_*`) do nothing on NVIDIA.
- SCALE on NVIDIA therefore still needs a real NVIDIA CUDA install: `scaleenv sm_XX` points `CUDACXX` at SCALE's
  compiler but the CUDA paths at NVIDIA's toolkit. SCALE on AMD needs nothing from NVIDIA.
- On NVIDIA, a difference between SCALE's and NVIDIA's builds points at SCALE's compiler (code generation, headers,
  flags), since the runtime is NVIDIA's own. On AMD it can be the compiler or the runtime.

## Which SCALE

```sh
scale-locate      # active scaleenv, SCALE installs and their builds, edition, which have a working scaleprof
```

- **Active scaleenv**: if Claude Code was started inside a `scaleenv`, `scale-locate` shows its target and install,
  and every command inherits it. Use that install unless the user wants another, or it lacks `scaleprof` and you need
  to profile.
- **Choosing**: the install the user names; otherwise the active one; otherwise one `scale-locate` lists as usable.
  Say which. Build, run and profile a program with the same install; don't mix installs.
- **Kinds of builds**: `scale-locate` marks nightly and development builds (`debug symbols`, `compiler assertions
  on`). They're fine to use but can run slower than a release: say which build any timing came from. Debug symbols
  make crash and hang backtraces more useful (`scale:report-bug`).
- **Edition**: the `Edition:` and `Free-licence reminder:` lines feed `scale:licensing`; follow them rather than
  working it out yourself.
- **No SCALE at all**: ask where it is (default `/opt/scale`), or point to the install guide,
  https://docs.scale-lang.com/stable/manual/tutorials/how-to-install/.

## scaleprof, never the legacy profiler

`scaleprof` is very recent, so many SCALE installs, including recent releases, don't have it yet. Expect that case
and handle it as below rather than treating it as a broken install.

- Profile only with a `scaleprof` that `scale-locate` lists as usable, from the program's install. If that install
  lacks it but another has it, rebuild the program with that install in a separate build directory and say so.
- **Never use `redscale_profiler`** (the legacy profiler of older SCALE versions) **or the `SCALE_PROFILE` environment
  variable**, even if they're installed next to `scaleprof` or the user asks for them. Ignore them and don't offer
  them, not even as something the user could run themselves. Answer as in the last bullet below: profiling needs a
  SCALE with `scaleprof`.
- **`SCALE_PROFILE` is dead.** Current SCALE ignores it apart from a warning (``SCALE_PROFILE is not supported; use
  `scaleprof run` ``) and records nothing. Never set it; if a script or the environment sets it, tell the user it does
  nothing now and that `scaleprof run` replaces it.
- **No install has `scaleprof` (`scale-locate` exit 1; on exit 2 run that `scaleprof help run` yourself and decide):
  stop all profiling work** and tell the user their SCALE predates it. Ask whether they have another install with it
  (`scale-locate <dir>` checks one); otherwise point them to the install guide above (package installs upgrade through
  their package manager; tarball installs are replaced with a newer tarball). Don't run the upgrade yourself.

## Running commands

- **Each shell command starts with a fresh shell.** Unless the chosen install's `scaleenv` is already active, prefix
  every configure, build, test, run and `scaleprof` command with `source <install>/bin/scaleenv <target> && ` (bash or
  zsh; from fish, wrap in `bash -c '...'`), and check `nvcc --version` reports SCALE in the same command. Never source
  a `scaleenv` on top of another active one; to use a different install, start clean:
  `env -i HOME="$HOME" PATH=/usr/bin:/bin bash -c 'source <install>/bin/scaleenv <target> && ...'`.
- **Long commands**: builds, test suites and benchmarks can outlast a foreground command. Run them in the background
  with output to a log and read its tail; bound program runs with `timeout <seconds>` so a hang can't block the
  session. Stop only processes you started (by PID).
- **Helper commands** (`scale-locate`, `scale-project-notes` and the other plugins' helpers) live in each plugin's
  `bin/`.
  Claude Code puts them on `PATH`; other harnesses may not. If `command -v scale-locate` finds nothing, add the
  plugins' `bin/` directories to `PATH` in your own commands (`export PATH="<plugins dir>/<plugin>/bin:$PATH"` at the
  start of each, or use your harness's way of setting the agent's environment), or call them by full path.
- **Keep output small**: it all lands in the conversation. Send build and test output to a log and read
  `tail -40` or `grep -E 'error|warning' log | sort | uniq -c | sort -rn | head`; use `--quiet` flags; pipe listings
  and long reports through `head` or `grep`; never `cat` traces, profiles, `scaleprof dump` output or whole logs.
  Re-run with more detail only when the short version isn't enough, and don't repeat detection the project notes
  already answer.
- **Tools differ between SCALE versions**: check `scaleprof help <command>` and friends rather than guessing options.

## GPU

Check the GPU is usable before debugging anything else: run `scaleinfo` (lists the devices SCALE sees). If it, or a
minimal CUDA program, fails or crashes at startup, the problem is the system, not the program: check that the
`amdgpu` driver is loaded (`lsmod | grep amdgpu`) and that `/dev/kfd` exists and is accessible, and run `scalediag`
(ships with SCALE; it looks for common driver, kernel and BIOS-setting problems).

```sh
amdgpu-arch 2>/dev/null || amd-smi static --asic 2>/dev/null | grep -E 'MARKET_NAME|TARGET_GRAPHICS_VERSION'
```

`cudaErrorDeviceNotLicensed` / `CUDA_ERROR_DEVICE_NOT_LICENSED` ("device not licensed") means the installed SCALE
edition isn't licensed for that GPU (for example the free edition with some data-center GPUs). It's a licensing
matter, not a bug: tell the user, point them to https://scale-lang.com or hello@spectralcompute.co.uk for an edition
that covers the GPU, and stop work that needs that GPU.

## Is the machine shared?

```sh
who | awk '{print $1}' | sort -u                      # users logged in
amd-smi process 2>/dev/null || rocm-smi --showpids    # processes using the GPUs
systemctl list-units --type=service --state=running 2>/dev/null | grep -iE 'runner|slurm|kube|docker'
```

- **Reasonably sure it isn't shared** (only this user, no other users' GPU processes, no CI runners, schedulers or
  container services using the GPUs, or the user says it's theirs): treat it as the user's own machine and don't
  belabour GPU-state caveats.
- **Shared or unclear**: timings are noisy, and anything that changes GPU state for everyone (hardware counters with
  fixed clocks) happens only when the user or the project's instructions ask for it, and then through the machine's
  lock or queue, never around it (`scale:counters`); otherwise skip it and list it in the summary. A GPU fault
  from crashing code can reset the GPU and take other users' jobs on it down too, so don't rerun known-crashing GPU
  code there more than needed.

## Nix

```sh
scale-nix-detect <project dir>   # NixOS, nix shells, the project's nix files, whether they pull CUDA from nixpkgs
```

- **Build the way the project does**: inside its nix environment (`nix develop -c <cmd>`, `nix-shell --run <cmd>`, or
  direnv) when it has one. On NixOS, never use apt/dnf.
- **Missing tools** (cmake, ninja, gdb, python3, ...): with `nix` available, use them without installing anything:
  `nix shell nixpkgs#cmake nixpkgs#ninja -c <command>` (add `--extra-experimental-features 'nix-command flakes'` if
  flakes aren't enabled). Without nix, don't install system packages; say what's missing.
- **If the verdict is `relevant` or `possibly relevant`**, mention once, briefly, SCALE's community Nix flake,
  https://github.com/griffi-gh/scale-nix-flake: experimental as a whole, but currently the only easy way to use SCALE
  on NixOS. Its `overlays.cudaPackages` (or `overlays.cudaPackages_nightly`) replaces nixpkgs' `cudaPackages` with
  SCALE, so packages and shells that use `cudaPackages` build with SCALE; the toolchain itself is in
  `legacyPackages.<system>.scalePackages` (e.g. `scale-nvcc`). Packaging is its main use; development shells with it
  are even less settled. Don't change the user's nix files unless they want to try it, and then in a branch or copy.
