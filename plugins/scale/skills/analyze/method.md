# From profile to cause

Work from the whole program down to single kernels: most time is usually lost in a few places, and the first
question decides where to look. At each step, write down the measurement before interpreting it.

Run queries with `scaleprof-query <trace> <section>...` (no arguments lists the sections). For many queries, load
the trace into a session once (see the `scale:query` skill).

## Step 0: Is this run worth analysing?

- Did the program succeed? Check `scaleprof run`'s exit status and warnings, and the `errors` query. Repeated failing
  API calls can mean the program takes a slow fallback path.
- Does the recording cover what the user cares about? Check the recording options used, and that the expected kernels
  and NVTX ranges are present (`kernels`, `nvtx`).
- Is it steady state? If the run is short, initialization (first API call, first launch of each kernel, allocations)
  can dominate. Either profile a longer run, record only the steady part (`--nvtx-range`, `--from-api`, `--delay`),
  or exclude warm-up explicitly in your numbers.
- Was anything else using the GPU? Timings and counters include the effects of other processes.
- Was it a counter run? Timings from runs with `--counters` or `--sample-counters` aren't representative: their
  `metadata` shows `power_level` `profile_standard` instead of `auto`, and `--counters` traces have rows in the
  `counters` query.
- If the program's source is available, read the parts that launch the hot work. Mapping trace events back to code
  (which buffer a copy moves, why a sync is there, what a kernel computes) is often what turns a measurement into a
  fix. Analysis only reads it; changes belong to `scale:optimize`.

## Step 1: Is the GPU the bottleneck?

```sh
scaleprof-query base.scaleprof.json.gz spans gpu-idle streams nvtx-breakdown
```

`gpu-idle` gives, per GPU, the span from first to last GPU work and how much of it had nothing running. "Busy"
includes copies and memsets, not just kernels. `streams` splits busy time by stream; `nvtx-breakdown` shows what one
instance of each NVTX range (e.g. one iteration) is made of, which is often the clearest single view.

- **Idle under ~10%:** the GPU is busy. Look at what it is busy *with*: if copies (`memory`) are a large share, go to
  step 5 first; otherwise step 3 (which kernels, and why are they slow).
- **Busy, but everything runs one after another:** if each stream's work depends on the previous step's (copy in →
  kernel → kernel → copy out, repeated), the GPU is "busy" without doing much in parallel. Check whether the data
  has to make that trip at all (e.g. results copied back to the host and straight back to the GPU next iteration),
  and whether independent pieces could run concurrently on other streams.
- **Idle well above that:** the GPU is waiting for the host. Go to step 2. Speeding up kernels will barely help until
  the gaps are gone; say so.
- Also compare the GPU span with the program's wall time (`spans` gives the host's first to last API call; the user's
  own timing is better if they have one). If the GPU span is a small part of the wall time, most of the time is host
  code before, after or between GPU phases; scaleprof shows when that happens but not which host code it is. Suggest
  NVTX ranges, or a CPU profiler such as `perf`, for that part.
- Measure the floor: a program that only calls `cudaFree(0)`, built and run the same way, shows how much of the wall
  time is runtime start-up and shutdown. Possible gains are bounded by wall time minus that floor. Likewise, kernels
  shorter than a few tens of µs are mostly launch cost: time an empty kernel launched the same way before attributing
  time to the kernel body.

## Step 2: Why is the GPU idle?

```sh
scaleprof-query base.scaleprof.json.gz gpu-gaps gap-host blocking api launch-latency
```

- `gpu-gaps`: the longest gaps, the work that ended each one, and the API call that enqueued it.
- `gap-host`: which API calls and NVTX ranges were running on the host during the 10 longest gaps. If the API calls
  cover only a small part of `gaps_total_us`, the host was busy in its own code.
- `blocking`: calls that waited for the GPU, and for which stream or event.

Common causes, and what shows them:

| Pattern | Evidence | Usual fix |
|---|---|---|
| Synchronizing every iteration | `sync` calls (`cudaStreamSynchronize`, `cudaDeviceSynchronize`, `cudaMemcpy`) once per iteration, each followed by a gap | Sync less often; keep queuing work; use events for dependencies |
| Blocking copies | `cudaMemcpy`, or `cudaMemcpyAsync` in the `sync` category (that happens with pageable host memory); host-device bandwidth well below the link (step 5) | Pinned host memory (`cudaMallocHost`, `cudaHostRegister`) and `cudaMemcpyAsync` |
| Launch-bound | many kernels of a few µs to ~20 µs; gaps between them similar to their length; `cudaLaunchKernel` time per call close to the kernel times | Fuse kernels, do more work per launch, or use CUDA graphs |
| Allocation churn | `cudaMalloc`/`cudaFree` (or `cudaHostAlloc`) high in `api` and in `gap-host` | Allocate once and reuse, or use `cudaMallocAsync` pools |
| Host compute between launches | gaps not covered by API calls in `gap-host` | Overlap host work with GPU work (queue the next work first), move it to the GPU, or profile the host code |
| Serialized streams | `Implicit sync` flows (the legacy default stream waiting for, or blocking, other streams); streams that could overlap don't | Create streams with `cudaStreamNonBlocking`, or compile with `--default-stream per-thread` |
| Copy/compute not overlapped | copies and kernels on the same stream, or alternating with gaps | Separate streams with events between them, pinned memory, double buffering |

Reading `blocking` and `launch-latency` correctly: a blocking copy "waits for" its own stream, which includes its
own transfer and everything queued before it on that stream. Likewise a synchronous call's call-to-start time
includes waiting for earlier work. Look at what ran on that stream just before, rather than blaming the call.

Check the dependency chain before blaming one call: in the trace, arrows (`flow` table, categories `API call`,
`Stream wait`, `Implicit sync`, `Synchronize`, `Graph dependency`) show what each piece of work waited for.

## Step 3: Which kernels matter?

```sh
scaleprof summary --brief --top 10 base.scaleprof   # most time first; without --brief, every statistic per kernel
scaleprof-query base.scaleprof.json.gz kernels longest-launches
```

- Rank by total GPU time. Work on the kernels that make up most of it; a 2x speedup of a kernel at 5% saves 2.5%.
- Many launches of a short kernel can matter more than one long one; that's also a launch-overhead signal (step 2).
- Large min/max spread for one kernel: check `longest-launches` and `summary -l -I '<kernel>'`. Usual reasons are
  the first launch (warm-up), different launch configurations or inputs (`summary -p`), or other streams running at
  the same time.

## Step 4: Why is a kernel slow?

Start with what doesn't need counters (from `summary -I '<kernel>'` or `longest-launches`):

- **Too little parallelism:** "Multiprocessors the grid fills" below the GPU's multiprocessor count, or occupancy
  limited by "grid size". Part of the GPU is idle during the kernel. More blocks per launch (smaller blocks, more work
  items, batching) or running independent kernels concurrently on several streams helps.
- **Occupancy limiters:** "Occupancy limiting factors" (VGPRs, SGPRs, shared memory, block size, grid size). The
  occupancy percentage is *theoretical* and per multiprocessor: a one-block grid can show 100% with "limited by grid
  size" while using a tiny part of the GPU. "Maximum resident threads" shows how much of the whole device the launch
  can use. Low occupancy only hurts a kernel that is latency-bound (below), so don't call it the
  cause by itself. "Limit from VGPR usage" shows how many more registers the kernel could use before VGPRs limit it.
  When VGPRs alone limit it, scaleprof's summary says how far under the allocation to get for the next step (and
  what padding it leaves out): `scale:profile`, `scaleprof-output.md`.
- **Local memory per thread > 0** means register spills or stack arrays in slow memory.

If the launch configuration already explains the time (e.g. a grid far too small for the GPU), say so and skip
counters. Likewise skip them if nobody asked for them or they can't be collected (list them in the final summary):
classify from the launch configuration and timings, and label the result unconfirmed. If the user or the project's
instructions ask for counters, collect them for that kernel with `scaleprof run -o ctr.scaleprof --trace --counters basic
--kernel-name '<regex>' --launch-skip 1 --launch-count 5 <program>` (options and cautions, including shared machines:
the `scale:counters` skill). Never take timings from counter runs. Then:

1. **Memory traffic.** Achieved bandwidth = (`FETCH_SIZE` + `WRITE_SIZE`) / kernel time, using the duration of the
   *same counted launches* (`summary -I` in the counter profile, or `longest-launches` on its trace). Compare with the
   GPU's peak memory bandwidth. The trace only gives the architecture (e.g. `gfx1100`) and the memory size; get the
   product name from `amd-smi static` or `rocm-smi --showproductname` (or say it's unknown), then look up its
   bandwidth and say that you did.
   - Above ~60-70% of peak: **memory-bound**. Speedups come from moving fewer bytes: coalesced accesses, reuse through
     shared memory or cache, smaller data types, fusing kernels that re-read the same data.
   - High `MemUnitBusy` with low achieved bandwidth: the memory pipeline is busy but not moving much data. Read
     `L2CacheHit` (`memory` set) to tell two causes apart:
     - low hit rate: uncoalesced or scattered accesses, or poor reuse in cache; fix the access pattern or layout.
     - high hit rate with moderate DRAM traffic: **memory-instruction-bound**. The accesses are fine, but the kernel
       issues too many vector loads for data already on chip (each thread reloading what neighbours or earlier
       iterations loaded). Count loads per thread against what the algorithm needs (instruction counts, or the ISA),
       then share the data through registers or shared memory, or hoist it out of loops. Coalescing, block shape and
       occupancy changes won't fix it.
2. **Compute.** Instruction counts (`VALUInsts`, `SALUInsts`, per thread as labelled) and, where the GPU has them,
   busy percentages (`VALUBusy`, `SALUBusy`, `ValuPipeIssueUtil` in the `compute` set). High VALU utilization:
   **compute-bound**. Reduce instructions (algebra, faster math flags if acceptable, less redundant work, fewer
   divergent paths).
3. **Neither saturated: latency-bound.** Low achieved occupancy (`MeanOccupancyPerCU`, in waves; compare with
   the maximum waves per multiprocessor from `summary`'s device information), long dependency chains, frequent
   barriers, atomics on few addresses, or divergence. Raising occupancy (fewer registers/shared memory per thread,
   different block size) or increasing independent work per thread helps.
4. **`LDSBankConflict`** well above 0%: shared memory bank conflicts; pad or reorder shared arrays.

Use the units printed next to each counter; check `scaleprof counters -d` for definitions rather than assuming the
NVIDIA meaning of a similarly named metric. Counter names differ between GPU generations, and some sets lack members
on some GPUs (`scaleprof counters` lists what's missing).

### AMD specifics worth knowing

- A CUDA warp is an AMD wavefront: 64 lanes on GFX9/CDNA (e.g. MI-series), 32 on RDNA (GFX10-12). scaleprof's
  "multiprocessor" is the unit a block runs on (summary's device information lists its compute units and SIMDs).
- Warp-size emulation, managed memory/XNACK and compute-capability code paths all affect kernel speed on AMD: see the
  `scale:scale-tuning` skill.
- Counter runs (including sampling) fix the clocks, so kernels can take much longer in them than in normal runs.

## Step 5: Copies

```sh
scaleprof summary -m base.scaleprof
scaleprof-query base.scaleprof.json.gz memory
```

- Compare host-device bandwidth with the link: roughly 25 GB/s for PCIe 4.0 x16 and 50 GB/s for PCIe 5.0 x16 in each
  direction, half that at x8. This prints the speed and width of the GPU's link *and every upstream port* (the GPU's
  PCI address is in the trace's GPU names and in `scaleinfo`); the slowest one is the real limit:

  ```sh
  p=$(readlink -f /sys/bus/pci/devices/<bdf>)
  while [ -e "$p/current_link_width" ]; do
      echo "$p: $(cat $p/current_link_speed) x$(cat $p/current_link_width)"; p=$(dirname "$p")
  done
  ```

  Much lower than the slowest link usually means pageable host memory, small transfers, or contention. The trace
  doesn't label host memory as pinned or pageable; `implementation` says how the copy was done and `staged in pinned
  memory` whether it went through a pinned buffer. Check the program's allocation (`cudaMallocHost`/`cudaHostRegister`
  vs `malloc`/`new`/`std::vector`).
- Copies that move data the program doesn't need on the other side (copied out and straight back in) are the
  cheapest copies to remove.
- Many small copies: batch them into fewer large ones.
- Device-to-device copies should approach device memory bandwidth.

## Reasoning guardrails

- **Cite, don't assume.** Each finding needs a number from this run. "Probably memory-bound" without a bandwidth
  figure is a hypothesis; label it as one and say what would confirm it.
- **Sanity-check numbers.** Busy time can't exceed span, shares should add up, units must match (µs vs ms, bytes vs
  MiB). Recompute anything surprising with a second method (e.g. `summary` vs a query).
- **Don't mix runs.** Timings from counter runs, from other inputs, or other GPUs aren't comparable with the
  baseline.
- **One launch is an anecdote.** Use totals and averages over many launches, and repeat runs before claiming an
  improvement. State the spread.
- **Theoretical is not achieved.** Theoretical occupancy and launch configuration say what is possible, counters say
  what happened.
- **A fix is confirmed by re-measuring.** Prefer proposing the experiment (change, re-profile, compare) over
  declaring the cause from one profile; run it yourself when the user wants the problem fixed.
- **Know what's not covered.** scaleprof sees CUDA API calls, GPU work, NVTX and counters. It doesn't see host code
  outside the API, I/O, or other processes' work (except through GPU-wide counters). Say when an answer lies there.
