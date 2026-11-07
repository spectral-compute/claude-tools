# scaleprof plugin for Claude Code

Teaches Claude to profile CUDA programs running on AMD GPUs with [SCALE](https://docs.scale-lang.com)'s `scaleprof`:
record, summarize, query traces with Perfetto's `trace_processor`, work out what limits performance, and compare runs.

Most people want `scale-all` (or `scale`) instead: it includes this one and adds porting, optimization,
cross-toolchain comparisons, SCALE bug reports and SCALE's language server.

## Install

```
/plugin marketplace add https://code.spectralcompute.com/luna/_claude-plugins.git
/plugin install scale-all@scale    # everything (scale, scaleprof, scale-lsp)
/plugin install scaleprof@scale    # profiling only
```

## Skills

Claude uses these automatically when they fit the conversation; you can also run them directly.

| Skill | What it does |
|---|---|
| `/scaleprof:profile <program> [args]` | Record a profile and summarize where the time goes |
| `/scaleprof:analyze [profile or trace]` | Find why the program is slow and what to change |
| `/scaleprof:compare <before> <after>` | Check whether a change really helped, and where |
| `/scaleprof:query <trace> [question]` | Answer questions from a trace with SQL |

These run when you invoke them or ask Claude for them in your own words; Claude doesn't start them on its own (it
suggests them). Once requested they work autonomously; Claude only stops to ask before destructive or
outward-facing steps:

| Skill | What it does |
|---|---|
| `/scaleprof:setup` | Check SCALE, scaleprof and the GPU; install Perfetto's `trace_processor` into `~/.local` if missing |
| `/scaleprof:counters <kernel-regex> <program> [args]` | Collect hardware counters for chosen kernels (serializes them and can fix GPU clocks for all users) |
| `/scaleprof:view <trace>` | Open a trace in the Perfetto UI, including over SSH |
| `/scaleprof:report [file.md]` | Save the investigation as a re-runnable markdown report |

The `scaleprof-analyst` agent does trace analysis in its own context, so large query output doesn't fill the
conversation.

## Commands

Helpers on Claude's PATH (also usable from your shell at `<plugin>/bin`):

- `scaleprof-locate [<dir or scaleprof>...]`: the active `scaleenv`, SCALE installs with their version and kind of
  build (release, nightly, development, debug symbols), the edition, and which have a working `scaleprof`.
- `scaleprof-query <trace> <section>...`: tested SQL queries over a trace (kernels, GPU idle time and gaps, what the
  host did during gaps, blocking calls, launch latency, copies, NVTX breakdown, counters, ...). No arguments lists
  them.
- `scaleprof-compare <before> <after>`: overall and per-kernel/per-copy differences between two traces.
- `scale-project-notes path|show|stamp`: per-project notes in `~/.local/state/scale-claude/` so facts gathered once
  (installs, GPU, build and benchmark commands, ...) are reused in later sessions; `show` says whether the environment
  changed since they were recorded.

## Requirements

- A SCALE version that includes `scaleprof` (older versions' `redscale_profiler` is not supported, and the
  `SCALE_PROFILE` environment variable no longer does anything; see the
  [install guide](https://docs.scale-lang.com/stable/manual/tutorials/how-to-install/) to update), and an AMD GPU.
- For trace queries: Perfetto's `trace_processor` (needs Python 3); `/scaleprof:setup` installs it.

Traces and reports contain kernel names and command lines. Everything stays on your machine.
