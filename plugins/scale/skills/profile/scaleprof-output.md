# Reading scaleprof's summary output

What the lines `scaleprof run` and `scaleprof summary` print mean. `scaleprof help <command>` lists your install's
options and the plugin can lag it; quote the tool's own wording to the user.

## The heading and the idle line

`scaleprof run` prints a heading like
`Top kernels by GPU time (396.668 ms in 1500 launches; recorded 1.119 s, GPU 0000:43:00.0 busy 41.3% of 1.096 s)`.
Busy is the share of the GPU's first-to-last-work span (the last figure) with a kernel or copy running (several GPUs:
the busiest, marked `(N GPUs)`). When the GPU sat idle for a good part of the run, a line follows, e.g. `GPU idle
58.7%; most host time in cudaMemcpy: 376.9 ms (33.7%); waiting on the GPU: 97.4 ms (8.7%), mostly in cudaMemcpy. Host
times are summed over threads, percentages are of the recorded time. See summary -a.`: the first figure is real API
time, the second is calls that blocked on unfinished GPU work (not host overhead; `scale:analyze` explains). When every
call was a wait it reads `API time was all waiting on the GPU`. The line is left out with `--counters`, which
serialises the counted kernels. A note appears when kernels overlapped noticeably.

## Registers and the cap

`VGPRs` is the register allocation, which the compiler pads up to the occupancy another limit (often shared memory)
allows. On gfx90a and later CDNA it's split into the arch VGPRs the code uses and the rest: AGPRs (matrix-core
accumulators, or values moved out of VGPRs) or that padding. `nvcc -fcuda-remarks` prints what the code uses. In
`scaleprof query`'s tables, `arch_vgprs` is what the code uses and `vgprs_allocated` the padded allocation; the
`agpr_range` column between them is `vgprs_allocated - arch_vgprs`, so it includes padding and is an upper bound on the
AGPRs, not a count. When VGPRs limit occupancy, `occupancy_limited_by` spells the sum out, and the kernel block says how
many VGPRs to get under for more occupancy. The exact figures are `-fcuda-remarks`'s; `scaleprof isa` shows the
descriptor's (`isa-bw.md`).

A kernel with no declared block size gets the compiler's register cap for 1024-thread blocks. When one sits at that cap
and is launched with smaller blocks, `summary` says so, adds the local memory per thread when there is some (spills or
private arrays) and what declaring the block size would allow. It does this for wave64 CDNA only; elsewhere, check
`-fcuda-remarks`.

## Likely bound

With hardware counters (`scale:counters`), each kernel's summary gets a `Likely bound: <class> (...)` line with the
figures behind it, and the first time a class appears, a `Next step to try:` line from scaleprof. `summary --brief`
prints a few lines per kernel instead of every statistic, with the next step on the `Likely bound:` line itself; `--top
<n>` keeps the `<n>` kernels that took the most time. Without counters one line saying no bound counters were collected
follows the kernel list. The classes:

- `memory (DRAM bandwidth, ...)`: DRAM traffic over the kernel's time is a large share of the GPU's bandwidth (the
  published peak, or the measured streaming rate when `scaleprof bw` has a usable result, `isa-bw.md`). FETCH_SIZE and
  WRITE_SIZE are DRAM-side: cache hits don't count.
- `compute or issue (...)`: the vector ALU is busy.
- `memory-instruction-bound (...)`: the memory pipeline is busy while the ALU is not. It includes stalls, so it doesn't
  say the bandwidth or the access pattern is the problem: read `L2CacheHit` and DRAM traffic to split it
  (`scale:analyze`, `method.md`, memory traffic).
- `latency or synchronisation`: none of the above; counters can't see barriers.
- `unclassified (not read: ...)`: the counters it needs weren't all collected; the line names the missing ones.
- `too short to classify (...)`: the launches were too short for the counters to mean much.

Low occupancy and LDS bank conflicts are added as extra notes. When occupancy is limited by shared memory, or bank
conflicts are high, the `Next step to try:` line is about those first: they are measured, the class's general advice is
not. The class is a pointer to the figures, not a verdict, and counters that include other work on the GPU are flagged.

On GFX9, `VFetchInsts` and `VWriteInsts` leave out FLAT instructions, which is what global loads and stores are, so they
read about 0 for most kernels: use `FlatVMemInsts` (`memory` set, `scale:counters`).
