---
name: compare
description: Compare two scaleprof profiles or traces of a CUDA program on SCALE/AMD (before and after a change, two inputs, two SCALE versions, two AMD GPUs) and say whether performance really changed and where. Use when the user asks if a change helped or made things slower, or how two runs differ - e.g. "did that help", "is it faster now", "compare these two runs". To compare NVIDIA CUDA, SCALE and HIP builds, suggest /scale:cross-compare instead.
argument-hint: "<before> <after>"
---

# Comparing two runs

Arguments: `$ARGUMENTS` (before, then after). If missing, use the latest runs from this conversation; ask only if
there are none.

**Needs a SCALE with `scaleprof`**: check with `scale-locate` (rules in `scale:environment`). Never
use the legacy `redscale_profiler` or `SCALE_PROFILE`, even if present; if no install has `scaleprof`, stop and tell
the user (update instructions in `scale:environment`).

`scaleprof` is in SCALE's `bin/` (default `/opt/scale/bin`); if it isn't on PATH, use the full path or prefix the
command with `source /opt/scale/bin/scaleenv <gfx-arch> && ` (each shell command starts with a fresh environment).

## Make sure the comparison is fair

Before comparing numbers, check and state:

- **Same workload**: same program arguments and input. Compare `command_line` with
  `scaleprof-query <trace> metadata`.
- **Same GPU and environment**: same architecture and GPU (`metadata`), same SCALE version, nothing else heavy on the
  GPU (`amd-smi` / `rocm-smi`). Comparing two SCALE versions or builds (e.g. after an upgrade, or to check a build for
  a regression) is fine when that is the only difference: same program binary rebuilt the same way, same input, same
  GPU. Builds with assertions or debug checks enabled can be much slower than release builds; say which kind each
  run used (`scale_version` in `metadata`).
- **Same recording options**: neither run used `--counters`/`--sample-counters` (a `--counters` run has rows
  in `scaleprof-query <trace> counters`; counter runs' `metadata` shows `power_level` `profile_standard` instead of
  `auto`), and both used the same `--nvtx-range`/`--from-api`/`--delay`/`--duration` (not stored in the trace: check the
  commands that recorded them).
- **Both runs succeeded**, with no new warnings or `errors` in either.

If any differ, say so first; the comparison may still be useful, but not as a measure of the change.

## Compare

With newer scaleprof (where `scaleprof help diff` works), start with the profiles themselves:

```sh
scaleprof diff before.scaleprof after.scaleprof
```

It prints a total row, then each kernel's launches, total and mean GPU time (ns), change and ratio, arch VGPRs, local
memory and occupancy on both sides, most changed first. Kernels are matched by name. For copies, idle time and the
host side, use the traces:

```sh
scaleprof trace -o before.scaleprof.json.gz before.scaleprof   # only for profiles recorded without --trace
scaleprof trace -o after.scaleprof.json.gz after.scaleprof
scaleprof-compare before.scaleprof.json.gz after.scaleprof.json.gz
```

`scaleprof-compare` (on PATH with this plugin) prints overall numbers (GPU span and idle time, kernel and copy time,
host span and time blocked on the GPU, launch count) and the kernels and copies whose total GPU time changed most.
For more detail, run the same `scaleprof-query` sections on both traces (e.g. `nvtx-breakdown`, `gpu-idle`, `api`) and
compare them; `scaleprof summary` on both profiles also works.

## Judge the difference

- **Noise first.** If there are several runs of each side, use them: report the spread, and treat a change smaller
  than it as no change. When repeating runs, follow the measuring rule in `scale:optimize` (alternate the sides, note
  what else was on the GPU; a gain must beat twice the spread). With one run per side, say the result is preliminary
  and offer to repeat both at least 3 times.
- Look at the metric the user cares about (usually wall time or a region's time from `nvtx`), not just the kernel
  that was changed: a faster kernel can expose a sync or copy that now dominates.
- Explain changes with their cause where the data shows it (e.g. "slowKernel -65%, and the GPU idle time between
  iterations is unchanged, so the loop is now copy-bound").
- Kernels that appear or disappear (`new` / `gone`) usually mean renamed, fused or split kernels; match them up.

To find which commit or SCALE version made it slower, use `scale:regression`.

Report: verdict (faster / slower / no measurable change, by how much), the evidence table, caveats about fairness and
noise, and what to look at next.
