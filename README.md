# SCALE Claude Plugins

Experimental Claude Code plugins for working on CUDA code with [SCALE](https://docs.scale-lang.com): profiling with
`scaleprof`, porting and optimization help, and drafting SCALE bug reports.

These were written by Claude and haven't been reviewed by a human yet. Expect rough edges and frequent changes; use
them at your own risk and check what they do. That's also why they live here rather than in
[spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools). `scale-lsp` is an adapted copy of
the plugin there.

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
