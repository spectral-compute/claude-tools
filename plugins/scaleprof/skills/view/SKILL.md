---
name: view
description: Open a scaleprof trace in the Perfetto UI in the browser, including over SSH. Use only when the user explicitly asks to see a trace visually - e.g. "open the trace", "show me the timeline", "view it in Perfetto" - or runs /scaleprof:view; never on your own initiative - suggest it instead.
argument-hint: "<trace.json.gz | profile.scaleprof>..."
---

# Viewing traces in Perfetto

> **On request.** Run it when the user ran `/scaleprof:view`, asked for it, or started a
> `/scale:improve` (from the `scale` plugin, if installed) or `/scale:try-repo` run that includes it; don't start it on your own initiative
> (suggest it instead). Once requested, go ahead without asking for confirmation.

Arguments: `$ARGUMENTS`. If none, use the latest trace from this conversation.

**Needs a SCALE with `scaleprof`**: check with `scale-locate` (rules in `scale-core:environment`). Never
use the legacy `redscale_profiler` or `SCALE_PROFILE`, even if present; if no install has `scaleprof`, stop and tell
the user (update instructions in `scale-core:environment`).

`scaleprof` is in SCALE's `bin/` (default `/opt/scale/bin`); if it isn't on PATH, use the full path or prefix the
command with `source /opt/scale/bin/scaleenv <gfx-arch> && ` (each shell command starts with a fresh environment).

1. If given a `.scaleprof` profile, make a trace first: `scaleprof trace -o <profile>.json.gz <profile>`.
2. `scaleprof view <trace>...` serves the traces on `127.0.0.1:9001`, opens `ui.perfetto.dev` in a browser to load
   them from there, and keeps running until Ctrl-C. **Never run it in the foreground**:
   - Start it in the background, give the user the URLs it prints (and the command, if they'd rather run it
     themselves), and stop it when they're done.
3. Over SSH, the browser is on the user's machine: they must forward the port first,
   `ssh -L 9001:127.0.0.1:9001 <host>` (or `LocalForward 9001 127.0.0.1:9001` in `~/.ssh/config`), then open the
   printed URL locally.
4. Port 9001 is also `trace_processor server http`'s default; stop one before starting the other.

The Perfetto UI runs entirely in the browser and doesn't upload the trace. Don't use its "share" feature: that
uploads the trace to Google.

Tips to pass on:
- Host threads show API calls and NVTX ranges; each GPU is a process whose tracks are streams.
- Select a slice to see its arguments (launch configuration, occupancy, bytes, bandwidth, what a sync waited for)
  and the arrows to and from it.
- Select an area and open the "Flow Events" tab to show or hide each kind of arrow (API call, stream wait, implicit
  sync, synchronize, graph dependency).
- Counter tracks show memory in use, kernels running per GPU, and sampled hardware counters.
