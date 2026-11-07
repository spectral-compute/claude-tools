# scale-all plugin for Claude Code

> Part of the experimental, unreviewed [SCALE Claude Plugins](../../README.md).

Installs everything in one go; no skills of its own. It depends on:

- [`scale`](../scale): all the skills (profiling, debugging, porting, CMake, optimization, comparisons, bug reports).
- [`scale-lsp`](../scale-lsp): SCALE's clangd language server for `.cu` files, with diagnostics inside inline PTX.
  Needs a `.clangd` file in the project; see its README.

## Install

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-all@scale
```
