# scale-lsp plugin for Claude Code

> Part of the experimental [SCALE Claude Plugins](../../README.md) marketplace for closed-loop development and profiling.

Runs SCALE's clangd as Claude Code's language server for CUDA (`.cu`, `.cuh`) and C/C++ files: go-to-definition,
references, hover and diagnostics, including diagnostics inside inline PTX `asm` blocks.

Based on `scale-lsp` from [spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools) (MIT).

## Install

Installed with the `scale` and `scale-all` plugins, or on its own:

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-lsp@scale
```

If you also have `scale-lsp` enabled from another marketplace (such as `spectral-compute`), a session-start hook tells
Claude to suggest disabling one of the two; it prints nothing otherwise.

## Skill

`/scale-lsp:configure [project dir]` writes the project's `.clangd` for your SCALE install and GPU target and checks
that it parses. Claude also uses it on its own when `.cu` files have no or broken language-server diagnostics.

## Which clangd

SCALE ships its clangd in `<install>/llvm/bin/clangd`, which `scaleenv` doesn't put on `PATH`. The plugin starts it
through `bin/scale-clangd`, which uses, in order: `SCALE_CLANGD` if set; the install of the active `scaleenv` (if
Claude Code was started inside one); the first SCALE install found in `/opt/scale*`, `/usr/local/scale*` or
`~/scale*`; otherwise a `clangd` on `PATH`, with a warning (stock clangd has no SCALE-specific diagnostics).

## Project setup

clangd needs to know how to compile your files. Ask Claude to set it up (`/scale-lsp:configure`), or copy
[`examples/clangd`](examples/clangd) to your project root as `.clangd` and fill in the install path and GPU target. Check it with:

```sh
<SCALE_INSTALL>/llvm/bin/clangd --check=path/to/kernel.cu
```

It should end with `All checks completed, 0 errors` for code that builds with SCALE. Then restart Claude Code.

- With SCALE's `nvcc` as the compiler driver (as in the template), clangd sees the same headers and flags as a real
  build. In our testing, diagnostics inside inline PTX were only reported with `Compiler:
  <SCALE_INSTALL>/llvm/bin/clang++` (same `Add` flags), which can report spurious standard-library errors instead.
- A `compile_commands.json` from your build overrides `.clangd` for the files it covers; nvcc flags in it are
  stripped by the template's `Remove` list.
- Nested `.clangd` files override per directory (see the [clangd config docs](https://clangd.llvm.org/config)).

## Troubleshooting

- **`No LSP server available for file type: .cu`**: reinstall the plugin (`/plugin uninstall`, `/plugin install`);
  see anthropics/claude-code#14803.
- **Missing headers or bad flags**: run `clangd --check` as above and adjust `.clangd`.
- **No PTX diagnostics**: they need SCALE 1.4 or later, and see the compiler-driver note above.
