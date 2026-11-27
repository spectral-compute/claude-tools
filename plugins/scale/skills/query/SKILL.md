---
name: query
description: Query scaleprof traces (.json/.json.gz) with SQL using Perfetto's trace_processor, including the trace layout (tables, categories, args, flows, counter tracks) and tested queries. Use whenever numbers are needed from a scaleprof trace beyond what `scaleprof summary` prints (e.g. "how long is the GPU idle", "what happens in each iteration", "which syncs block"), or to write ad-hoc PerfettoSQL against one.
argument-hint: "<trace> [question]"
---

# Querying scaleprof traces with Perfetto's trace_processor

If arguments were given: `$ARGUMENTS` (a trace, optionally followed by a question to answer from it).

Interpreting the numbers is the `scale:analyze` skill's job; this one is about getting them.

`scaleprof` traces (`.json` or `.json.gz`, Chrome JSON format) can be queried with SQL using Perfetto's
`trace_processor`, the engine behind the Perfetto UI. Use it instead of reading trace JSON directly: traces get big,
and SQL gives exact aggregates.

## Profiles: `scaleprof query`

Where `scaleprof help query` works, use it first: it takes profiles directly (no `trace` step), ships its own trace
processor, and includes tables for the common questions:

```sh
scaleprof query -q 'SELECT * FROM scale_kernel_brief' base.scaleprof     # one line per kernel
scaleprof query -q 'SELECT * FROM scale_gpu_utilisation' base.scaleprof  # GPU busy and idle, and why
scaleprof diff before.scaleprof after.scaleprof                          # per kernel, before and after
```

| Table | Rows |
|---|---|
| `scale_kernel_brief` | one per kernel: rounded time, launch sizes, `arch_vgprs`, `agpr_range`, `vgprs_allocated`, memory, occupancy and limiter |
| `scale_kernel_summary`, `scale_kernel` | per kernel, and per launch, in nanoseconds and full names |
| `scale_kernel_counter` | one per launch and counter (`--counters` runs) |
| `scale_api_call`, `scale_memop`, `scale_work`, `scale_nvtx`, `scale_dependency` | calls, copies and fills, both, NVTX ranges, arrows |
| `scale_gpu_idle`, `scale_gpu_utilisation` | idle gaps: host late to call (`late_enqueue`), inside the call (`in_api_call`), or work already queued |

- `SELECT * FROM <table> LIMIT 0` shows a table's columns; `share/scaleprof/sql/*.sql` in the SCALE install documents
  each one.
- `arch_vgprs` is what the code uses; `vgprs_allocated` is the padded allocation occupancy is worked out from.
- `agpr_range` is `vgprs_allocated - arch_vgprs` (also in `scale_kernel_summary`). It includes allocation padding,
  so kernels with no AGPRs can show a small non-zero value: an upper bound on
  the AGPRs. `-fcuda-remarks` has the exact figures. `occupancy_limited_by` reads like `VGPRs (256 arch + up to 96
  AGPR/padding = 352)` when VGPRs limit and the allocation exceeds arch.
- `scale_gpu_utilisation` is where `scaleprof run`'s "busy %" comes from (kernel and copy intervals, first to last
  work), so the two agree.
- Counter values are per launch, so `avg()` of a percentage is a mean of ratios; `scaleprof summary`'s average comes
  from summed inputs and can differ.
- `--session <name>` keeps a profile loaded for many queries, as `trace_processor server` does below.

The rest of this skill is for traces, installs without `scaleprof query`, and the trace processor's own tables.

## Getting it

```sh
command -v trace_processor trace_processor_shell || ls ~/.local/share/perfetto/prebuilts/ 2>/dev/null
```

If only `trace_processor_shell` or a cached `~/.local/share/perfetto/prebuilts/trace_processor_shell-*` exists, use
that path wherever `trace_processor` appears below (`scaleprof-query` and `scaleprof-compare` find it themselves, or
take `TRACE_PROCESSOR=<path>`). These commands need a recent version (`trace_processor help` lists `query` and
`server`). If it's missing or too old, install it as described in `${CLAUDE_SKILL_DIR}/../setup/SKILL.md` (user-level
download of Google's official tool) and say so.
Perfetto's own GPU workflows use tables (`gpu_slice`, `gpu_track`, `gpu_counter_track`) that JSON traces don't
fill; for scaleprof traces use the layout and queries here.

## Using it

```sh
# One query (loads the trace each time; fine for small traces or one-off questions):
trace_processor query --quiet base.scaleprof.json.gz "SELECT name, COUNT(*) FROM slice GROUP BY name"

# Many queries: load once into a background session, query it, stop it when done.
trace_processor server unix --name base --daemonize base.scaleprof.json.gz
trace_processor query --quiet --remote base "SELECT ..."
scaleprof-query base kernels gpu-idle          # the skill's queries work on sessions too
trace_processor server kill base
```

- `--quiet` drops the load/timing lines. Run by Claude Code, `query` prints compact markdown tables and caps long
  results (first and last rows, with a footer). Aggregate or `LIMIT` instead of raising the caps. `--format csv` gives
  plain CSV for scripts.
- Errors come back as one JSON line with the failing location and often a hint.
- Sessions stop by themselves after 30 minutes idle. Kill the ones you start when done.
- `trace_processor help agent` has more tips for scripted use.
- Don't pass URLs or Perfetto share links of user traces to it; work on local files.

## How scaleprof traces look in SQL

All times are **nanoseconds** (`ts`, `dur`), on the host's `CLOCK_MONOTONIC`.

| What | Where |
|---|---|
| Host API calls | `slice` with `category = 'API'`, on host thread tracks; `category = 'sync'` if the call blocked waiting for the GPU |
| Kernels | `category = 'kernel'`; name is the demangled kernel name |
| Copies and memsets | `category = 'memory'`; names like `Memcpy host to GPU 0`, `Memset GPU 0`. Slices named `... (host part)` are host-side work for a copy, on the process track |
| NVTX | `category = 'NVTX'`; pushed ranges on their thread, start/end ranges on the process track, marks as instants |
| Failed API calls | instants with `category = 'error'`, named after the error |
| Host threads | `thread` rows of the program's process, named `<name> (<tid>)` or `Thread <tid>` |
| GPUs | a `process` per GPU, named `GPU <n> at <pci address>: <arch or NVTX name>` |
| Streams | `thread` rows of a GPU's process, named `Stream <n>`, `Legacy default stream`, or their NVTX name; work that overlapped on one stream gets extra `(lane N)` threads |
| Arrows | `flow` (`slice_out` → `slice_in`); kind is `extract_arg(arg_set_id, 'cat')`: `API call`, `Stream wait`, `Implicit sync`, `Synchronize`, `Graph dependency` |
| Counter tracks | `counter` joined with `counter_track`: `<GPU> memory bytes` (memory in use per process), `Kernels running` per GPU, and one track per sampled counter with `--sample-counters` (e.g. `MemUnitBusy %`, `FETCH_SIZE B/s`) |
| Run information | `metadata` rows named `json_metadata.*`: command line, SCALE and driver versions, CPU, Linux, GPU clocks and memory |

Slice arguments are under `args.`; read one with `extract_arg(arg_set_id, '<key>')`:

- API calls: `args.API call` (an id linking the call to its work), `args.error`, `args.error message`,
  `args.waited for`, `args.blocked`.
- Errors: `args.API` (the call that failed), `args.error message`.
- Kernels: `args.config.grid`, `args.config.block` (as `XxYxZ` strings), `args.config.VGPRs per thread`,
  `args.config.arch VGPRs per thread` (gfx90a and later CDNA), `args.config.SGPRs per warp`, `args.config.static shared memory (B)`, `args.config.dynamic shared memory (B)`,
  `args.config.local memory per thread (B)`, `args.occupancy.theoretical (%)`, `args.occupancy.limited by`,
  `args.launch` (nth launch of that kernel), `args.stream`, `args.queued (µs)`, `args.graph`, `args.graph node`,
  and with `--counters`, `args.counters.<name> (<unit>)`.
- Copies: `args.bytes`, `args.direction` (`HtoD`, `DtoH`, `DtoD`, `HtoH`), `args.src`, `args.dst`,
  `args.implementation`, `args.staged in pinned memory`, `args.bandwidth (GB/s)`.

To see exactly which keys a trace has:

```sql
SELECT DISTINCT s.category, a.key FROM slice s JOIN args a USING (arg_set_id) ORDER BY 1, 2;
```

## PerfettoSQL tips

- Discover rather than guess: `SELECT * FROM slice LIMIT 0` shows a table's columns.
- Join slices to their thread with `JOIN thread_track tt ON s.track_id = tt.id JOIN thread USING (utid)`, and threads
  to processes with `upid`. Join on `utid`/`upid`, not `tid`/`pid`.
- Keys with spaces or `µ` work in `extract_arg` as written: `extract_arg(arg_set_id, 'args.queued (µs)')`.
- Whole numbers are stored in `args.int_value` and fractions in `args.real_value`; when reading the `args` table
  directly, use `COALESCE(real_value, int_value)`. `extract_arg` handles both.
- Use `GLOB` (case-sensitive) or `regexp(pattern, text)` for name matching; kernel names are long C++ signatures, so
  match a stable part: `name GLOB 'gemm*'`.
- `dur = -1` is a slice that never ended; `dur = 0` is an instant. Exclude both from sums.
- Divide by `1e3`/`1e6` for µs/ms in the final `SELECT` only, so intermediate arithmetic stays exact.
- `scaleprof-query` shows at most 40 rows per result (first and last rows, with a footer); narrow the query, or set
  `SCALEPROF_QUERY_MAX_ROWS=0` when you really need every row.
- Tested queries are in `${CLAUDE_SKILL_DIR}/queries.sql`; `scaleprof-query <trace> <section>...` runs them (no
  arguments lists the sections). They are a starting point; copy one into a file and adapt it for follow-up questions,
  and keep the queries you used so the user can re-run them.

## Comparing two traces

Use `scaleprof-compare <before> <after>` and the `scale:compare` skill.

To look at a trace interactively, the user can run `/scale:view <trace>`.
