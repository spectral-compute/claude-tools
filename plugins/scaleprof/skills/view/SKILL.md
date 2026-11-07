---
name: view
description: Open a scaleprof trace in the Perfetto UI in the browser, including over SSH.
argument-hint: "<trace.json.gz | profile.scaleprof>..."
disable-model-invocation: true
---

# Viewing traces in Perfetto

Arguments: `$ARGUMENTS`. If none, use the latest trace from this conversation or ask.

1. If given a `.scaleprof` profile, make a trace first: `scaleprof trace -o <profile>.json.gz <profile>`.
2. `scaleprof view <trace>...` serves the traces on `127.0.0.1:9001`, opens `ui.perfetto.dev` in a browser to load
   them from there, and keeps running until Ctrl-C. **Never run it in the foreground**:
   - Preferably give the user the command to run in their own terminal.
   - Or, if they ask you to, start it in the background, report the URLs it prints, and stop it when they are done.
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
