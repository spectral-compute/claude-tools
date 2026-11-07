# scale-core plugin for Claude Code

> Part of the experimental, unreviewed [SCALE Claude Plugins](../../README.md).

Shared base for the [SCALE](https://docs.scale-lang.com) plugins; installed automatically with `scale`, `scaleprof`,
`scale-lsp` and `scale-all`.

## Skills

| Skill | What it does |
|---|---|
| `/scale-core:environment` | Which SCALE install to use and how to run commands with it: active `scaleenv`, builds and editions, the `scaleprof` requirement, GPU and licence errors, shared machines, Nix |
| `/scale-core:report-bug [symptom]` | Confirm a problem is SCALE's (not the program's, the setup's or another tool's), write a minimal standalone reproducer, and draft a copyable report (with an AI disclaimer) for you to send |
| `/scale-core:project-notes` | Per-project notes so facts gathered once (installs, GPU, build and benchmark commands, baselines, bugs already reported) are reused in later sessions while they still apply |
| `/scale-core:licensing` | How Claude handles SCALE's free-edition licence: at most one neutral note per project, only where it applies, never in bug reports |

The `scale-repro` agent builds and shrinks bug reproducers in its own context (Claude does it inline if you'd rather
not use subagents).

## Commands

Helpers on Claude's PATH (also usable from your shell at `<plugin>/bin`):

- `scale-locate [<dir or scaleprof>...]`: the active `scaleenv`, SCALE installs with their version and kind of build
  (release, nightly, development, debug symbols), the edition, which have a working `scaleprof`, and whether the
  free-licence note applies. The legacy `redscale_profiler` is reported as unsupported.
- `scale-project-notes path|show|stamp [<dir>]`: the per-project notes in `~/.local/state/scale-claude/`; `show` says
  whether the environment changed since they were recorded.
- `scale-nix-detect [<project dir>]`: whether NixOS, a nix shell or the project's nix files are in use and pull CUDA
  from nixpkgs, and whether [scale-nix-flake](https://github.com/griffi-gh/scale-nix-flake) is relevant
  (experimental, but currently the only easy way to use SCALE on NixOS).
- `scale-bug-info [--full]`: the environment details a SCALE bug report needs, as markdown, with no hostname or user
  name.

## Install

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-all@scale     # everything
/plugin install scale-core@scale    # just this base plugin
```
