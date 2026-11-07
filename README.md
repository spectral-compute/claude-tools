# SCALE closed-loop development and profiling for Claude Code (experimental)

An experimental Claude Code marketplace for closed-loop CUDA development with [SCALE](https://docs.scale-lang.com):
Claude builds, checks, profiles, optimizes and re-measures your code on AMD GPUs, and turns SCALE problems it finds
into minimal bug reports. It's a testbed for these workflows, so it moves fast and changes shape; that's why it lives
here rather than in [spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools), the place for
stable plugins. `scale-lsp` started there and is carried here in an adapted form.

| Plugin | Description |
|---|---|
| [scale-all](plugins/scale-all) | Everything below in one install |
| [scale](plugins/scale) | Port, optimize and compare CUDA programs on AMD GPUs with SCALE. Installs scaleprof, scale-lsp and scale-core |
| [scaleprof](plugins/scaleprof) | Profile CUDA programs on AMD GPUs with SCALE's `scaleprof` |
| [scale-core](plugins/scale-core) | Shared base: SCALE bug reports, licensing etiquette, per-project notes, install and Nix detection |
| [scale-lsp](plugins/scale-lsp) | SCALE's clangd language server for `.cu` files, with inline PTX diagnostics |

Install everything:

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-all@scale
```

`scale-lsp` needs a `.clangd` file in your project (Claude can write it: `/scale-lsp:configure`); see
[its README](plugins/scale-lsp/README.md). If claude-tools' `scale-lsp` is enabled as well, Claude is told at session
start to suggest disabling one of the two copies.
