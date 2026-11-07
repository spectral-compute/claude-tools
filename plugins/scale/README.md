# scale plugin for Claude Code

Teaches Claude to port, optimize and compare CUDA programs on AMD GPUs with [SCALE](https://docs.scale-lang.com),
and to report SCALE bugs properly. Installing it also installs `scaleprof` (the profiling skills) and `scale-lsp`
(SCALE's language server).

## Install

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale@scale
```

## Skills

Claude uses these automatically when they fit the conversation; you can also run them directly.

| Skill | What it does |
|---|---|
| `/scale:porting [project or problem]` | Get a CUDA project building, correct and fast with SCALE on AMD |
| `/scale:optimize [file, kernel or goal]` | Speed up CUDA code: one change at a time, correctness-checked and measured, with a catalogue of techniques by bottleneck |
| `/scale:scale-tuning [file or question]` | SCALE/AMD specifics: fast-math and strict-aliasing flags, warp size 32/64, compute-capability checks, SCALE extensions, managed memory, error checking |
| `/scale:report-bug [symptom]` | Confirm a problem is SCALE's (not the program's or the setup's), write a minimal standalone reproducer, and draft a copyable report for you to send |

These run when you invoke them or ask Claude for them in your own words; Claude doesn't start them on its own (it
suggests them). Once requested they work autonomously; Claude only stops to ask before destructive or
outward-facing steps (deleting or overwriting your files, touching your git history, system-wide installs, affecting
other users of a shared GPU, sending anything off the machine):

| Skill | What it does |
|---|---|
| `/scale:improve [goal]` | The whole loop for a CUDA project new to SCALE: setup, build, correctness, profile, cross-check, optimize, re-measure, report. Works on its own branch or copy; never uses sudo, touches your branches, uploads or submits anything |
| `/scale:try-repo <git-url> [goal]` | Clone a CUDA project into `~/scale-trials/`, build and run it with SCALE (this executes the project's code), cross-check, profile, and optionally improve it, towards your goal |
| `/scale:cross-compare [toolchains]` | Build and run the project with NVIDIA CUDA, SCALE (NVIDIA and AMD) and HIP; compare diagnostics, correctness and performance fairly |

The profiling skills (`/scaleprof:profile`, `analyze`, `compare`, `query`, `counters`, `view`, `setup`,
`report`) come from `scaleprof`; see its README.

The `scale-repro` agent builds and shrinks bug reproducers in its own context (Claude does it inline if you'd rather
not use subagents).

## Commands

- `scale-nix-detect [<project dir>]`: whether NixOS, a nix shell or the project's nix files are in use and pull CUDA
  from nixpkgs. On such setups the skills build inside the project's nix environment, use `nix shell` for missing
  tools, and mention [scale-nix-flake](https://github.com/griffi-gh/scale-nix-flake) (SCALE as a drop-in
  `cudaPackages` overlay; experimental, but currently the only easy way to use SCALE on NixOS).
- `scale-bug-info [--full]`: the environment details a SCALE bug report needs (versions, OS, driver, GPUs, relevant
  environment variables), as markdown, with no hostname or user name.

## Dependencies

Installing `scale` also installs `scaleprof` (profiling) and [`scale-lsp`](../scale-lsp), SCALE's clangd language
server for `.cu` files with diagnostics inside inline PTX (needs a `.clangd` file in the project; see its README).