---
name: configure
description: Set up SCALE's clangd language server for a CUDA project - write the project's .clangd for the right SCALE install and GPU target, and check that it parses. Use when the user wants code navigation, hover or diagnostics for CUDA (.cu/.cuh) files with SCALE, when LSP diagnostics on .cu files are missing or full of header errors, or when no .clangd exists yet in a CUDA project being worked on with SCALE - e.g. "set up clangd", "go-to-definition doesn't work in .cu files", "enable the language server".
argument-hint: "[project dir]"
---

# Configure SCALE's clangd for a project

Project: `$ARGUMENTS` (default: the current project). This plugin runs SCALE's clangd for `.cu`/`.cuh` and C/C++
files through `${CLAUDE_SKILL_DIR}/../../bin/scale-clangd`, which finds SCALE's `clangd` itself (`SCALE_CLANGD`, the
active `scaleenv`'s install, or the first SCALE install found). clangd still needs to know how to compile the files:
that's the project's `.clangd`.

If the `scale` plugin is installed, check `scale-project-notes show` first (`scale:project-notes`) for the install, target and
`.clangd` status, and record the result afterwards.

1. **Pick the install and target.** The active `scaleenv` (`SCALE_ENV` is the target; the install is
   `$CUDA_PATH/../..`), else what `scale-locate` reports (with the `scale` plugin), else `/opt/scale`. Target:
   the one the project builds for, else `amdgpu-arch` (or `nvptx-arch` for NVIDIA).
2. **Write `.clangd`** in the project root from `${CLAUDE_SKILL_DIR}/../../examples/clangd`, replacing
   `<SCALE_INSTALL>` and `<TARGET_ARCH>`. If a `.clangd` already exists, don't overwrite it: show the differences and
   apply only the missing `CompileFlags` entries with the user's agreement. Add include paths the build uses
   (`-I...`, defines) under `CompileFlags.Add`; a `compile_commands.json` from the build overrides `.clangd` for the
   files it covers.
3. **Check it**: `<install>/llvm/bin/clangd --check=<one of the project's .cu files>`. It should end with
   `All checks completed, 0 errors` for code that builds with SCALE; fix flags until it does.
4. **Tell the user** to restart Claude Code so the language server picks up the config, and that diagnostics inside
   inline PTX are only reported with `Compiler: <install>/llvm/bin/clang++` instead of `nvcc` (which can report
   spurious standard-library errors instead); see this plugin's README.

If `.cu` files get no language server at all ("No LSP server available for file type: .cu"), reinstalling the plugin
usually fixes it (anthropics/claude-code#14803).
