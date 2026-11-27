---
name: analyze
description: Find out why a CUDA program running on SCALE/AMD is slow from a scaleprof profile or trace, and what to change. Use when the user asks why a program or kernel is slow, whether it's GPU- or host-bound, memory- or compute-bound, what limits occupancy, why the GPU is idle, or what to optimize, or has a `.scaleprof` profile or scaleprof `.json`/`.json.gz` trace to interpret - e.g. "why is this slow", "what's the bottleneck", "look at this profile" - and to decide what to change when optimising a kernel. Not for programs running on NVIDIA GPUs (scaleprof doesn't record those).
argument-hint: "[profile.scaleprof | trace.json.gz]"
---

# Analysing scaleprof data

If arguments were given, analyse: `$ARGUMENTS`. Otherwise use the profile/trace from this conversation, or record
one first with the `scale:profile` skill.

Read `${CLAUDE_SKILL_DIR}/method.md` and follow it: it goes from whole-program questions (is the GPU even busy?) down
to single kernels, with the evidence for each pattern and the usual fix. Most checks are SQL queries on the trace, run
with `scaleprof-query <trace> <section>...` (on PATH with this plugin; no arguments lists the sections). For ad-hoc
SQL, the trace layout and `trace_processor` usage are in the `scale:query` skill. If there's only a profile, make
a trace: `scaleprof trace -o base.scaleprof.json.gz base.scaleprof`.

Where `scaleprof help query` works it answers the common questions from the profile alone (`scale:query`). What `run`'s
heading, `Likely bound:` and the register figures mean: `${CLAUDE_SKILL_DIR}/../profile/scaleprof-output.md`; `scaleprof isa`:
`isa-bw.md` there.

For a big trace or an investigation spanning several runs, consider delegating the query work to the
`scaleprof-analyst` agent so the raw query output stays out of the conversation. If the user doesn't want subagents
(or they aren't available), do the same work inline and keep the conversation lean: aggregate in SQL instead of
dumping rows, read only the tail of logs, and summarise long outputs.

**Needs a SCALE with `scaleprof`**: check with `scale-locate` (rules in `scale:environment`). Never
use the legacy `redscale_profiler` or `SCALE_PROFILE`, even if present; if no install has `scaleprof`, stop and tell
the user (update instructions in `scale:environment`).

Start with `scale-project-notes show` and reuse what still applies; save what you learn (see
`scale:project-notes`), unless you're about to stop because there's no `scaleprof`.

## Rules

- **Forward tool warnings** (`warning:`, `error:`, `note:`) to the user with what they mean for the conclusions.
- **Every claim cites a number from this data** and the command or query that produced it. Label hypotheses as
  hypotheses, with what would confirm them.
- **Don't mix runs**: timings from counter runs, other inputs or other GPUs aren't comparable.
- **Hardware counters change how the program runs** (counted kernels run alone, clocks are fixed GPU-wide, which
  affects everyone using the GPU). Collect them only through the `scale:counters` skill, and only when the user or
  the project's instructions ask for them (a counter command in the instructions is asking; so is a request to
  optimise on a machine nobody else is using). Otherwise suggest `/scale:counters <kernel-regex> <program>` instead (in the
  final summary if nobody can answer).
- **Work autonomously.** Claude Code's permission prompts already cover individual commands, so don't add
  confirmation questions: act, then report what you did. Ask first only before destructive or outward-facing steps:
  deleting or overwriting the user's files, changing their git history or branches, `sudo` or system-wide installs,
  affecting other users of a shared GPU, sending anything off the machine, or changing the program's numerical
  results beyond its tolerance. Commits the project's instructions ask for are fine; if nobody can answer, take the
  safe default and list it in the summary.
- **Keep traces local**: no uploads, no share links.

## Reading timings correctly

- Kernel and copy times are measured on the GPU, API times on the host. Arrows in the trace (`flow` table) connect
  each API call to the work it enqueued, and work to what it waited for.
- `cudaLaunchKernel` normally takes a few µs. When the GPU falls behind, launches wait for queue space and take as
  long as the work ahead of them: long launches usually mean a busy GPU, not slow launches.
- Calls in the `sync` category blocked waiting for the GPU (`cudaStreamSynchronize`, `cudaMemcpy`, ...); their time
  is GPU work they waited for, not host overhead. `run`'s idle line counts a call as waiting only when it
  blocked, so one `cudaMemcpy` can be a wait and the next not. A `cudaMemcpyAsync` from pageable memory blocks too.
- The program's first API call includes initialization, and the first launch of each kernel is often much slower.
  Exclude both from steady-state numbers.
- Concurrent streams compete for the GPU, so a kernel can be slower in the program than alone.
- GPU clocks in the trace metadata are a snapshot from program start (often idle clocks), not the clocks during the
  run.

## Reporting

If `scale-locate` says the free-licence reminder applies, load the `scale:licensing` skill for the
one optional note at the end; otherwise don't mention licensing.

A quick question gets the numbers and the command that produced them. An investigation ends with:

1. **Verdict**: what limits performance, with the measurements that show it.
2. **Evidence**: key numbers (share of GPU time, idle %, bandwidth vs peak, occupancy and its limiter, ...), each
   with its source command/query.
3. **Recommendation**: the concrete change, ranked by expected gain, with estimates where the data allows.
4. **Caveats**: tool warnings, run-to-run spread, what wasn't measured, unconfirmed hypotheses.
5. **How to confirm**: the experiment to run next (usually: make the change, re-profile, `/scale:compare`).

If the cause looks like SCALE itself rather than the program (e.g. API calls or copies pathologically slow, a simple
kernel far below the hardware's capability while the program's code is reasonable), follow `scale:report-bug`.

To implement the recommendations, follow the `scale:optimize` skill (one
change at a time, correctness checked, measured); SCALE/AMD-specific options are in the `scale:scale-tuning` skill.

After a multi-step investigation, mention that `/scale:report` saves it as a re-runnable markdown report.
