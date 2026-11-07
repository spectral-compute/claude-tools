# scaleprof plugin for Claude Code

Teaches Claude to profile and optimize CUDA programs running on AMD GPUs with [SCALE](https://docs.scale-lang.com):
record with `scaleprof`, query traces with Perfetto's `trace_processor`, work out what limits performance, and
apply optimizations one measured, correctness-checked step at a time.

## Install

```
/plugin marketplace add ssh://git@forgejo.spectral.vpn/luna/_claude-plugin-scaleprof-wip.git
/plugin install scaleprof@scale
```

## Skills

Claude uses these automatically when they fit the conversation; you can also run them directly.

| Skill | What it does |
|---|---|
| `/scaleprof:profile <program> [args]` | Record a profile and summarize where the time goes |
| `/scaleprof:analyze [profile or trace]` | Find why the program is slow and what to change |
| `/scaleprof:compare <before> <after>` | Check whether a change really helped, and where |
| `/scaleprof:query <trace> [question]` | Answer questions from a trace with SQL |
| `/scaleprof:optimize [file, kernel or goal]` | Speed up CUDA code: one change at a time, correctness-checked and measured, with a catalogue of techniques by bottleneck |
| `/scaleprof:porting [project or problem]` | Get a CUDA project building, correct and fast with SCALE on AMD |
| `/scaleprof:report-bug [symptom]` | Confirm a problem is SCALE's (not undefined behaviour in the program), write a minimal standalone reproducer, and draft the report for you to send |
| `/scaleprof:scale-tuning [file or question]` | SCALE/AMD specifics: fast-math and strict-aliasing flags, warp size 32/64, compute-capability checks, SCALE extensions, managed memory, error checking |

These run when you invoke them or ask Claude for them in your own words; Claude doesn't start them on its own
(it suggests them), because they build or run code, change GPU state, download, open a browser, or write files.
Once requested, they work autonomously: Claude only stops to ask before destructive or outward-facing steps
(deleting or overwriting your files, touching your git history, system-wide installs, affecting other users of a
shared GPU, sending anything off the machine):

| Skill | What it does |
|---|---|
| `/scaleprof:improve [goal]` | Autonomous whole loop for a CUDA project new to SCALE: setup, build, correctness, profile, cross-check, optimize, re-measure, report. Runs without interrupting you: it works on its own branch or copy and never uses sudo, touches your branches, uploads or submits anything |
| `/scaleprof:try-repo <git-url> [goal]` | Autonomously clone a CUDA project into `~/scale-trials/`, build and run it with SCALE (this executes the project's code), cross-check, profile, and optionally improve it, towards your goal |
| `/scaleprof:setup` | Check SCALE, scaleprof and the GPU; install Perfetto's `trace_processor` into `~/.local` if missing |
| `/scaleprof:counters <kernel-regex> <program> [args]` | Collect hardware counters for chosen kernels (serializes them and can fix GPU clocks for all users) |
| `/scaleprof:view <trace>` | Open a trace in the Perfetto UI, including over SSH |
| `/scaleprof:cross-compare [toolchains]` | Build and run the project with NVIDIA CUDA, SCALE (NVIDIA and AMD) and HIP; compare diagnostics, correctness and performance fairly |
| `/scaleprof:report [file.md]` | Save the investigation as a re-runnable markdown report |

The `scaleprof-analyst` agent does trace analysis in its own context, so large query output doesn't fill the
conversation. Claude uses it for big investigations.

## Commands

The plugin puts four helpers on Claude's PATH (also usable from your shell at `<plugin>/bin`):

- `scaleprof-query <trace> <section>...`: tested SQL queries over a trace (kernels, GPU idle time and gaps, what the
  host did during gaps, blocking calls, launch latency, copies, NVTX breakdown, counters, ...). No arguments lists
  them.
- `scaleprof-compare <before> <after>`: overall and per-kernel/per-copy differences between two traces.
- `scaleprof-locate [<dir or scaleprof>...]`: shows the active `scaleenv`, lists SCALE installs with their version and kind of build (release, nightly, development, debug symbols), the edition, and which have a working `scaleprof` (the plugin requires one;
  the legacy `redscale_profiler` of older SCALE versions is not supported).
- `scale-bug-info [--full]`: the environment details a SCALE bug report needs (versions, OS, driver, GPUs, relevant
  environment variables), as markdown, with no hostname or user name.

## Related

For code navigation and SCALE compiler diagnostics (including inline PTX) while Claude edits CUDA, install the SCALE
language server plugin `scale-lsp` from [spectral-compute/claude-tools](https://github.com/spectral-compute/claude-tools).

## Requirements

- A SCALE version that includes `scaleprof` (older versions' `redscale_profiler` is not supported; see the
  [install guide](https://docs.scale-lang.com/stable/manual/tutorials/how-to-install/) to update), and an AMD GPU.
- For trace queries: Perfetto's `trace_processor` (needs Python 3); `/scaleprof:setup` installs it.

Traces and reports contain kernel names and command lines. Everything stays on your machine: the plugin never
uploads traces.
