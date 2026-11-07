---
name: setup
description: Check that SCALE, scaleprof, the AMD GPU and Perfetto's trace_processor are ready for profiling, and install trace_processor if it's missing. Use only when the user explicitly asks to check or set up their environment for profiling - e.g. "is my setup ready to profile", "check my SCALE install", "install trace_processor" - or runs /scaleprof:setup; never on your own initiative - suggest it instead.
---

# Setting up for scaleprof profiling

> **On request.** Run it when the user ran `/scaleprof:setup`, asked for it, or started a
> `/scale:improve` (from the `scale` plugin, if installed) or `/scale:try-repo` run that includes it; don't start it on your own initiative
> (suggest it instead). Once requested, go ahead without asking for confirmation.

Check each item, fix what can be fixed at user level (e.g. installing `trace_processor` into `~/.local`), and report a
short table of what's OK, what you fixed and what needs the user (system-level changes, a newer SCALE).

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see
`scale-core:project-notes`).

## 1. SCALE, scaleprof and the GPU

Run the checks in `scale-core:environment` ("Which SCALE", "scaleprof, never the legacy profiler", "GPU", "Is the
machine shared?") and report them as a short table: installs and their builds, the one to use, whether it has
`scaleprof`, the edition, GPU architecture(s), and whether other processes use the GPUs. If `SCALE_PROFILE` is set in
the current environment (`env | grep '^SCALE_PROFILE'`), say so: it does nothing any more.

## 2. Perfetto trace_processor (for trace queries)

```sh
command -v trace_processor trace_processor_shell
ls ~/.local/share/perfetto/prebuilts/ 2>/dev/null
```

If only a cached `~/.local/share/perfetto/prebuilts/trace_processor_shell-*` exists, use it directly
(`TRACE_PROCESSOR=<that path>`). If nothing exists, download it (it's a user-level install of Google's official tool)
and say so:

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

## 3. Code intelligence (optional)

For go-to-definition, hover and SCALE compiler diagnostics (including inline PTX) when Claude edits `.cu` files, the
`scale-lsp` plugin (installed with `scale` and `scale-all`) runs SCALE's clangd. Its `scale-lsp:configure` (from the
`scale-lsp` plugin, if installed) skill writes and checks the project's `.clangd`. With only `scaleprof` installed,
suggest `/plugin install scale-all@scale`.

## 4. Smoke test (optional, if the user has a program ready)

```sh
scaleprof run -o setup-check.scaleprof --trace ./app args...
scaleprof-query setup-check.scaleprof.json.gz kernels
```

Forward any warnings, then delete the `setup-check.scaleprof*` files you created.
