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
figures behind it, and a line under it with the DRAM rate. Collect `FETCH_SIZE`, `WRITE_SIZE`, `MemUnitBusy`,
`VALUBusy`, `MeanOccupancyPerCU` and `LDSBankConflict`; `L2CacheHit` and `LDSBankConflict` show when read. Kernels
without them get no line; if none in the profile has them, one `Likely bound: unknown` line follows the kernel list.
The classes, tried in this order, all on the counted launches' totals:

- `too short to classify (...)`: the mean launch is under 10 us, which the counters can't measure well.
- `memory (DRAM bandwidth, ...)`: FETCH_SIZE + WRITE_SIZE over the kernel's time is at least 60% of the measured
  streaming rate (`scaleprof bw`, `isa-bw.md`), or 50% of the published peak when there is no usable measurement
  (published for HBM on gfx90a and gfx94x only; elsewhere the line shows the achieved rate and "peak unknown").
  FETCH_SIZE and WRITE_SIZE are DRAM-side: cache hits don't count. With only one of them read, the line says "at
  least" and names the one not read, and the classes below are tried as usual.
- `vector ALU and memory pipeline both busy`: VALUBusy at least 50% and MemUnitBusy at least 40%. The counters don't
  say which one limits.
- `compute or issue (...)`: VALUBusy at least 50%, with MemUnitBusy under 40% or not read.
- `memory-instruction-bound (...)`: MemUnitBusy at least 40% with VALUBusy under 50%. It includes stalls, so it
  doesn't say the bandwidth or the access pattern is the problem: read `L2CacheHit` and DRAM traffic to split it
  (`scale:analyze`, `method.md`, memory traffic).
- `latency or synchronisation`: none of the above, with every counter that could have ruled a class in read; counters
  can't see barriers.
- `unclassified (not read: ...)`: a counter the classes needed wasn't read; the line names it, or says "peak DRAM
  bandwidth unknown" when there is nothing to compare the traffic to.

Low occupancy (theoretical at most 25% of the maximum waves, or achieved under half of theoretical) and high LDS bank
conflicts (at least 25%) are added to whichever class applies. If `SQ_WAVES` shows other work on the GPU, the line says
so. The class is a heuristic and a pointer to the figures, not a verdict.

The DRAM rate is against the measured streaming rate if there is a usable measurement, else the published peak. When
some of a kernel's launches weren't counted (`--launch-skip`, `--launch-count`), the rate is a counted launch's bytes
over the mean time of the uncounted ones and the second line says "without counters"; otherwise it's over the counted
launches' time, "with counters", which serialising makes slower. "DRAM floor" is the time one launch's bytes would need
at the reference rate, to compare with the kernel's time without counters; it can't be reached, and is shown from 5% of
the reference.

Every kernel with a class that has advice gets a `Next step to try:` line, one hedged suggestion for the class (cut
bytes moved, cut instructions, cut memory operations and instructions together, cut loads, or look at barriers and
occupancy). A suggestion is printed in full the first time a summary gives it; a later kernel with the same one gets
`the same as for <kernel>` (`the same as above` for another shape of the same kernel). Three measured causes get their
own suggestion, first, and replace the general latency one: occupancy limited by shared memory, occupancy limited by
the block size, and high LDS bank conflicts. There is none for unclassified, too short or unknown results, nor for
occupancy limited by registers, which the kernel's own section covers. The two occupancy suggestions need no counters:
a profile without them gets `Likely bound: not measured (no bound counters), occupancy-limited (...)` and the
suggestion.

`scaleprof run` without counters ends with these suggestions for the kernels that took a tenth of the GPU time or more
(`Next step to try for <kernel>:`), then a line saying the bound wasn't measured and how to measure it. With
`--kernel-name`, it says when the kernels left out include one with a fifth of the GPU time or more.

`summary --brief` cuts each kernel to its name and template arguments and up to four lines: share of kernel time,
launches, mean time, block size and theoretical occupancy with its limit; registers and memory; the counters, with
byte counters also per launch; and `Likely bound:` with `Next step to try:` on the same line, so a filter that keeps
one keeps the other. When a kernel's launches differ in block size, shared memory per block or occupancy, the counters
and the bound come per shape, each under a `Shape <<<grid, block, bytes>>>:` line (`N grids` when the grid differs)
with its launches, mean time and occupancy: the three shapes with the most time, then how many more there are.
`--top <n>` keeps the `<n>` kernels of each device that took the most time. `scaleprof run`'s table of top kernels
labels kernels the same way.

The thresholds come from gfx90a. On any other architecture the first kernel's block says so, once per summary, and
older profiles (without the memory bus width) show "peak unknown".

On GFX9, `VFetchInsts` and `VWriteInsts` leave out FLAT instructions, which is what global and scratch loads and
stores are, so they read about 0 for most kernels: use `FlatVMemInsts` (`memory` set, `scale:counters`).
