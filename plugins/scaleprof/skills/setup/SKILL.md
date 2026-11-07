---
name: setup
description: Check that SCALE, scaleprof, the AMD GPU and Perfetto's trace_processor are ready for profiling, and install trace_processor if it's missing. Use only when the user explicitly asks to check or set up their environment for scaleprof, or install trace_processor (or runs /scaleprof:setup); never on your own initiative - suggest it instead.
---

# Setting up for scaleprof profiling

> **Explicit request only.** Unless the user ran `/scaleprof:setup`, check that they explicitly asked for this, and before acting tell them in one line that it may download Perfetto's trace_processor; continue once they agree (an explicit request that already acknowledges this counts). Agreement to a `/scaleprof:improve` or `/scaleprof:try-repo` run that includes this step also counts. If they
didn't ask, offer it instead of running it.

Check each item, report a short table of what's OK and what isn't, and fix only what the user agrees to.

## 1. SCALE and scaleprof

```sh
scaleprof-locate
```

- Shows the active `scaleenv` (target and install, inherited by every command if Claude Code was started inside it),
  then every SCALE install found and whether it has a working `scaleprof`. Extra install directories or `scaleprof`
  binaries can be passed as arguments. Report the result as a short table.
- Under each install it prints what can be told about the build: package and version, `nightly` or `untagged
  development build`, `debug symbols`, `compiler assertions on`. Nightly and development builds are fine to use, but
  builds with assertions or debug checks can run slower than a release, so say which build any timing came from.
  Debug symbols make crash and hang backtraces much more useful for bug reports (`scaleprof:report-bug`).
- The `Edition:` line says which package repository is configured (free or licensed). The free edition is licensed
  for non-commercial use (see SCALE's licence); mention that once if it seems relevant, without judging the use.
- **Never use or suggest `redscale_profiler` or `SCALE_PROFILE`** (the legacy profiler of older SCALE versions), even
  if present.
- No install with `scaleprof`: say this plugin needs a SCALE version that includes it, then:
  - Ask whether they have another SCALE install that includes `scaleprof` (`scaleprof-locate <dir>` checks a given
    directory).
  - Otherwise they need a newer SCALE: point them to the installation instructions at
    https://docs.scale-lang.com/stable/manual/tutorials/how-to-install/ (package installs upgrade through their package
    manager; tarball installs are replaced with a newer tarball). Don't run the upgrade yourself.
- No SCALE at all: ask where it is installed (default `/opt/scale`), or point to the install page above. Its
  environment is activated with `source <prefix>/bin/scaleenv <gpu-arch>` in bash/zsh (from fish, through
  `bash -c '...'`); the program should be built and run in that environment.

## 2. GPU

```sh
scaleprof counters | head -3      # works only if an AMD GPU is usable
amdgpu-arch 2>/dev/null || amd-smi static --asic 2>/dev/null | grep -E 'MARKET_NAME|TARGET_GRAPHICS_VERSION'
```

`cudaErrorDeviceNotLicensed` / `CUDA_ERROR_DEVICE_NOT_LICENSED` ("device not licensed") means the installed SCALE
edition isn't licensed for that GPU (for example the free edition with some data-center GPUs). It's a licensing
matter, not a bug: tell the user, point them to https://scale-lang.com or hello@spectralcompute.co.uk for an edition
that covers the GPU, and stop work that needs that GPU.

Report the GPU architecture(s) (e.g. `gfx1100`), and whether other processes are using them (`amd-smi process` or
`rocm-smi --showpids`): profiles taken while other work runs are noisy, and counters include that work.

## 3. Perfetto trace_processor (for trace queries)

```sh
command -v trace_processor trace_processor_shell
ls ~/.local/share/perfetto/prebuilts/ 2>/dev/null
```

If only a cached `~/.local/share/perfetto/prebuilts/trace_processor_shell-*` exists, use it directly
(`TRACE_PROCESSOR=<that path>`). If nothing exists, explain what will happen and **ask before downloading** (unless the
user already agreed to this download in the conversation):

```sh
mkdir -p ~/.local/bin
curl -fsSLo ~/.local/bin/trace_processor https://get.perfetto.dev/trace_processor
chmod +x ~/.local/bin/trace_processor
~/.local/bin/trace_processor --version
```

- `trace_processor` is Google's official launcher script (needs Python 3). On first run it downloads the native
  `trace_processor_shell` from Google's storage, checks its SHA-256, and caches it in
  `~/.local/share/perfetto/prebuilts/`; later runs are offline. It processes traces locally and doesn't upload them.
- If `~/.local/bin` isn't on PATH, tell the user to add it or to set `TRACE_PROCESSOR=~/.local/bin/trace_processor`
  (used by `scaleprof-query` and `scaleprof-compare`).
- No internet on this machine: run the launcher once on a connected machine and copy the cached
  `trace_processor_shell-*` binary across; it takes the same commands.

## 4. Code intelligence (optional)

For go-to-definition, hover and SCALE compiler diagnostics (including inline PTX) when Claude edits `.cu` files,
suggest the SCALE language server plugin from https://github.com/spectral-compute/claude-tools (plugin
`scale-lsp`; needs SCALE's `clangd` on PATH and a `.clangd` file in the project, see its README).

## 5. Smoke test (optional, if the user has a program ready)

```sh
scaleprof run -o setup-check.scaleprof --trace ./app args...
scaleprof-query setup-check.scaleprof.json.gz kernels
```

Forward any warnings. Delete `setup-check.scaleprof*` afterwards only if the user agrees.
