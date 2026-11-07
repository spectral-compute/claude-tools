# SCALE plugins for Claude Code

## scaleprof

Teaches Claude to profile CUDA programs running on AMD GPUs with SCALE's `scaleprof`, query the traces with
Perfetto's `trace_processor`, and work out what limits performance.

Install from this directory (or a clone of it):

```
/plugin marketplace add /path/to/scaleprof-plugin
/plugin install scaleprof@scale
```

Then ask Claude to profile a program, e.g. "profile ./app with scaleprof and tell me why it's slow". The skill is
also available as `/scaleprof:scaleprof`.

Requirements: a SCALE installation that includes `scaleprof`, an AMD GPU, and for trace queries Perfetto's
`trace_processor` (Claude will offer to download it; it needs Python 3).

The plugin adds `scaleprof-query` to the PATH of Claude's shell: it runs the skill's tested SQL queries against a
trace (`scaleprof-query <trace> <section>...`; no arguments lists the sections).
