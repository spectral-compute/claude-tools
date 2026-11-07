# scaleprof plugin for Claude Code

Teaches Claude to profile CUDA programs running on AMD GPUs with [SCALE](https://docs.scale-lang.com)'s `scaleprof`,
query the traces with Perfetto's `trace_processor`, and work out what limits performance.

## Skills

Claude uses these automatically when they fit the conversation; you can also run them directly.

| Skill | What it does |
|---|---|
| `/scaleprof:profile <program> [args]` | Record a profile and summarize where the time goes |
| `/scaleprof:analyze [profile or trace]` | Find why the program is slow and what to change |
| `/scaleprof:compare <before> <after>` | Check whether a change really helped, and where |
| `/scaleprof:query <trace> [question]` | Answer questions from a trace with SQL |

These only run when you invoke them, because they change system or GPU state, open a browser, or write files:

| Skill | What it does |
|---|---|
| `/scaleprof:setup` | Check SCALE, scaleprof and the GPU; install Perfetto's `trace_processor` (asks first) |
| `/scaleprof:counters <kernel-regex> <program> [args]` | Collect hardware counters for chosen kernels (serializes them and can fix GPU clocks for all users) |
| `/scaleprof:view <trace>` | Open a trace in the Perfetto UI, including over SSH |
| `/scaleprof:report [file.md]` | Save the investigation as a re-runnable markdown report |

The `scaleprof-analyst` agent does trace analysis in its own context, so large query output doesn't fill the
conversation. Claude uses it for big investigations.

## Commands

The plugin puts two helpers on Claude's PATH (also usable from your shell at `<plugin>/bin`):

- `scaleprof-query <trace> <section>...`: tested SQL queries over a trace (kernels, GPU idle time and gaps, what the
  host did during gaps, blocking calls, launch latency, copies, NVTX breakdown, counters, ...). No arguments lists
  them.
- `scaleprof-compare <before> <after>`: overall and per-kernel/per-copy differences between two traces.

## Requirements

- SCALE with `scaleprof`, and an AMD GPU.
- For trace queries: Perfetto's `trace_processor` (needs Python 3); `/scaleprof:setup` installs it.

Traces and reports contain kernel names and command lines. Everything stays on your machine: the plugin never
uploads traces.
