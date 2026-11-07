# scale-all plugin for Claude Code

> Part of the experimental [SCALE Claude Plugins](../../README.md) marketplace for closed-loop development and profiling.

Installs everything for [SCALE](https://docs.scale-lang.com) in Claude Code in one go. It has no skills of its own;
it depends on:

- [`scale`](../scale): porting, SCALE-specific tuning, measured optimization, CUDA/SCALE/HIP comparisons, the
  autonomous improve and try-a-repo workflows, and SCALE bug reports.
- [`scaleprof`](../scaleprof): profiling with SCALE's `scaleprof`.
- [`scale-core`](../scale-core): SCALE bug reports, licensing etiquette, per-project notes, install and Nix
  detection (shared by the others).
- [`scale-lsp`](../scale-lsp): SCALE's clangd language server for `.cu` files, with diagnostics inside inline PTX.
  Needs a `.clangd` file in the project; see its README.

## Install

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-all@scale
```
