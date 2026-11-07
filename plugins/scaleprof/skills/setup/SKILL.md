---
name: setup
description: Check that SCALE, scaleprof, the AMD GPU and Perfetto's trace_processor are ready for profiling, and install trace_processor if it's missing.
disable-model-invocation: true
---

# Setting up for scaleprof profiling

Check each item, report a short table of what's OK and what isn't, and fix only what the user agrees to.

## 1. SCALE and scaleprof

```sh
command -v scaleprof || ls /opt/scale/bin/scaleprof
scaleprof help run | head -5
```

- Not found: ask where SCALE is installed (default `/opt/scale`). Its environment is activated with
  `source <prefix>/bin/scaleenv <gpu-arch>` in bash/zsh (from fish, through `bash -c '...'`); the program should be
  built and run in that environment. SCALE's install guide: https://docs.scale-lang.com.
- `scaleprof` missing from an otherwise working SCALE install, or `scaleprof help run` lacking `--trace`: the SCALE
  version is too old for this plugin.

## 2. GPU

```sh
scaleprof counters | head -3      # works only if an AMD GPU is usable
amd-smi list 2>/dev/null || rocm-smi --showproductname 2>/dev/null
```

Report the GPU architecture(s) (e.g. `gfx1100`), and whether other processes are using them (`amd-smi process` or
`rocm-smi --showpids`): profiles taken while other work runs are noisy, and counters include that work.

## 3. Perfetto trace_processor (for trace queries)

```sh
command -v trace_processor trace_processor_shell
ls ~/.local/share/perfetto/prebuilts/ 2>/dev/null
```

If missing, explain what will happen and **ask before downloading**:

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
