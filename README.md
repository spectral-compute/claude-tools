# SCALE Claude Plugins

Claude Code plugins for SCALE, mainly `scaleprof` profiling. Experimental, written by Claude, not human-reviewed.
Not part of [spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools) for that reason.

| Plugin | Description |
|---|---|
| [scale-all](plugins/scale-all) | Everything below in one install |
| [scale](plugins/scale) | All the skills: profiling with `scaleprof`, debugging, porting, CMake, optimization, comparisons, bug reports |
| [scale-lsp](plugins/scale-lsp) | SCALE's clangd language server for `.cu` files, with inline PTX diagnostics |

## Skills

Claude uses most of them on its own when they fit; all can also be run with `/<plugin>:<skill>` (e.g. `/scale:profile`). Skills marked
"on request" only run when you invoke them or ask for them, since they build, run, download or change GPU state.

| Skill | What it does |
|---|---|
| `scale:profile` | Record a profile with `scaleprof` and summarize where the time goes |
| `scale:analyze` | Work out why a program is slow from a profile or trace |
| `scale:compare` | Compare two runs: did a change help, and where |
| `scale:query` | Answer questions from a trace with SQL (Perfetto's `trace_processor`) |
| `scale:regression` | Find which commit or SCALE version made a program slower (on request) |
| `scale:counters` | Hardware counters for chosen kernels (on request) |
| `scale:setup` | Check the environment for profiling; install `trace_processor` (on request) |
| `scale:view` | Open a trace in the Perfetto UI (on request) |
| `scale:report` | Save an investigation as a markdown report (on request) |
| `scale:porting` | Get a CUDA project building, correct and fast with SCALE |
| `scale:debug` | Track down crashes, hangs and wrong results on AMD |
| `scale:cmake` | Build CMake projects with SCALE |
| `scale:optimize` | Speed up CUDA code one measured, correctness-checked change at a time |
| `scale:scale-tuning` | SCALE/AMD specifics: compiler flags, warp size, extensions, managed memory |
| `scale:cross-compare` | Compare NVIDIA CUDA, SCALE and HIP builds of a project (on request) |
| `scale:improve` | The whole loop on a project: build, check, profile, optimize, re-measure (on request) |
| `scale:try-repo` | Clone a CUDA project from a URL and try it with SCALE (on request) |
| `scale:environment` | Which SCALE install to use and how to run commands with it; GPU, shared machines, Nix |
| `scale:report-bug` | Confirm a problem is SCALE's, build a minimal reproducer, draft a report for you to send |
| `scale:project-notes` | Per-project notes, so gathered facts are reused across sessions |
| `scale:licensing` | How the free-edition licence is handled |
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

- **Codex**: `codex plugin marketplace add <this repo>` reads `.agents/plugins/marketplace.json`; install `scale` (and
  `scale-lsp` if wanted).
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

Evals (skill triggering and key behaviours) live in `plugins/scale/evals/`; they make real model calls:

```sh
claude plugin eval plugins/scale --ablation none --runs 1 -j 4 --no-publish --trust-plugin
```
