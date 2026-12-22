# scale plugin for Claude Code

> Part of the experimental, unreviewed [SCALE Claude Plugins](../../README.md).

Skills for working with [SCALE](https://docs.scale-lang.com), which compiles CUDA and HIP for AMD and NVIDIA GPUs:
profiling with `scaleprof` (AMD only), debugging, porting and CMake, optimization, cross-toolchain comparisons and SCALE bug reports. The full skill list is
in the [main README](../../README.md); all are also available as `/scale:<skill>`.

## Install

```sh
claude plugin marketplace add spectral-compute/claude-tools
claude plugin install scale-all@scale
```

Then restart Claude Code. This includes the `scale-lsp` language server; for the skills only, install `scale@scale`
instead of `scale-all@scale`.

## Agents

`scaleprof-analyst` (trace analysis) and `scale-repro` (bug reproducers) do noisy work in their own context; Claude
does it inline if you'd rather not use subagents.

## Commands

Helpers on Claude's PATH (also usable from your shell at `<plugin>/bin`):

- `scale-locate [<dir or scaleprof>...]`: the active `scaleenv`, SCALE installs with their version and kind of build,
  the edition, and which have a working `scaleprof`.
- `scale-project-notes path|show|stamp [<dir>]`: per-project notes in `~/.local/state/scale-claude/`.
- `scale-nix-detect [<project dir>]`: whether Nix is in use and whether
  [scale-nix-flake](https://github.com/griffi-gh/scale-nix-flake) is relevant (experimental, but currently the only
  easy way to use SCALE on NixOS).
- `scale-bug-info [--full]`: environment details for a SCALE bug report, with no hostname or user name.
- `scaleprof-query <trace> <section>...`: tested SQL queries over a scaleprof trace; no arguments lists them.
- `scaleprof-compare <before> <after>`: overall and per-kernel/per-copy differences between two traces.

## Requirements

- SCALE and an AMD GPU. Profiling needs a SCALE version that includes `scaleprof`; it's very recent, so many installs
  don't have it yet. The legacy `redscale_profiler` isn't supported and `SCALE_PROFILE` no longer does anything; see
  the [install guide](https://docs.scale-lang.com/stable/manual/tutorials/how-to-install/) to update.
- For trace queries: Perfetto's `trace_processor` (needs Python 3); `/scale:setup` installs it.

Traces and reports contain kernel names and command lines. Everything stays on your machine.
