# SCALE Claude Plugins

Claude Code plugins for SCALE, mainly `scaleprof` profiling. Experimental, written by Claude, not human-reviewed.
Not part of [spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools) for that reason.

| Plugin | Description |
|---|---|
| [scale-all](plugins/scale-all) | Everything below in one install |
| [scale](plugins/scale) | Port, optimize and compare CUDA programs on AMD GPUs with SCALE. Installs scaleprof, scale-lsp and scale-core |
| [scaleprof](plugins/scaleprof) | Profile CUDA programs on AMD GPUs with SCALE's `scaleprof` |
| [scale-core](plugins/scale-core) | Shared base: the SCALE environment, bug reports, licensing etiquette, per-project notes |
| [scale-lsp](plugins/scale-lsp) | SCALE's clangd language server for `.cu` files, with inline PTX diagnostics |

## Skills

Claude uses most of them on its own when they fit; all can also be run with `/<plugin>:<skill>`. Skills marked
"on request" only run when you invoke them or ask for them, since they build, run, download or change GPU state.

| Skill | What it does |
|---|---|
| `scaleprof:profile` | Record a profile with `scaleprof` and summarize where the time goes |
| `scaleprof:analyze` | Work out why a program is slow from a profile or trace |
| `scaleprof:compare` | Compare two runs: did a change help, and where |
| `scaleprof:query` | Answer questions from a trace with SQL (Perfetto's `trace_processor`) |
| `scaleprof:regression` | Find which commit or SCALE version made a program slower (on request) |
| `scaleprof:counters` | Hardware counters for chosen kernels (on request) |
| `scaleprof:setup` | Check the environment for profiling; install `trace_processor` (on request) |
| `scaleprof:view` | Open a trace in the Perfetto UI (on request) |
| `scaleprof:report` | Save an investigation as a markdown report (on request) |
| `scale:porting` | Get a CUDA project building, correct and fast with SCALE |
| `scale:debug` | Track down crashes, hangs and wrong results on AMD |
| `scale:cmake` | Build CMake projects with SCALE |
| `scale:optimize` | Speed up CUDA code one measured, correctness-checked change at a time |
| `scale:scale-tuning` | SCALE/AMD specifics: compiler flags, warp size, extensions, managed memory |
| `scale:cross-compare` | Compare NVIDIA CUDA, SCALE and HIP builds of a project (on request) |
| `scale:improve` | The whole loop on a project: build, check, profile, optimize, re-measure (on request) |
| `scale:try-repo` | Clone a CUDA project from a URL and try it with SCALE (on request) |
| `scale-core:environment` | Which SCALE install to use and how to run commands with it; GPU, shared machines, Nix |
| `scale-core:report-bug` | Confirm a problem is SCALE's, build a minimal reproducer, draft a report for you to send |
| `scale-core:project-notes` | Per-project notes, so gathered facts are reused across sessions |
| `scale-core:licensing` | How the free-edition licence is handled |
| `scale-lsp:configure` | Write and check the project's `.clangd` for SCALE's language server |

Agents: `scaleprof-analyst` (trace analysis) and `scale-repro` (bug reproducers) keep noisy work out of the
conversation. Helper commands are listed in each plugin's README.

Install everything:

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-all@scale
```

`scale-lsp` needs a `.clangd` file in your project (Claude can write it: `/scale-lsp:configure`); see
[its README](plugins/scale-lsp/README.md). If claude-tools' `scale-lsp` is enabled as well, Claude is told at session
start to suggest disabling one of the two copies.

## Other harnesses

Claude Code is the primary target; elsewhere it's best effort. Skills use the Agent Skills `SKILL.md` format, but
some rely on Claude Code features (plugin `bin/` helpers on `PATH`, `${CLAUDE_SKILL_DIR}`, subagents, plugin
dependencies).

- **Codex**: `codex plugin marketplace add <this repo>` reads `.agents/plugins/marketplace.json`. Codex has no plugin
  dependencies, so install `scale-core` along with the others you want.
- **Gemini CLI / Antigravity**: each plugin directory has a `gemini-extension.json` and can be installed as an
  extension.
- **OpenCode and others reading Agent Skills**: link `plugins/*/skills/*` into a skills directory such as
  `~/.agents/skills`.
- Outside Claude Code the plugins' `bin/` helpers aren't on `PATH` automatically; the skills tell the agent to add
  them to `PATH` in its own shell.
- `AGENTS.md`/`GEMINI.md` (symlinks to `CLAUDE.md`) describe the repo for agents working on it.

## Development

Run `scripts/check` before pushing: it validates every plugin and checks cross-plugin references, versions and the
helper scripts. All plugins share one version.
