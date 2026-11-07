# SCALE Claude Plugins

Claude Code plugins for SCALE, mainly `scaleprof` profiling. Experimental, written by Claude, not human-reviewed.
Not part of [spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools) for that reason.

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

## Development

Run `scripts/check` before pushing: it validates every plugin and checks cross-plugin references, versions and the
helper scripts. All plugins share one version.
