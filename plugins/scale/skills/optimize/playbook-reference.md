# Optimisation playbook: reference

Read a section when `playbook.md` sends you here.

## A. Floors

- Streaming floor: `scaleprof bw` measures the GPU's streaming rate on a quiet GPU and keeps it, so
  `summary` can compare against it. Without it, time a trivial kernel over the same buffers (read what you read,
  write what you write).
- Issue-slot floor (compute-bound): count VALU instructions per element from the ISA, counting a transcendental (exp,
  rcp, rsq, sqrt) as more than one, and add the idle slots from divergence or lanes doing no work. This can be well
  above flops over peak.
- Static ISA counts match executed counts only for fully unrolled code; say which you're using.

## B. Reading resources

- `-fcuda-remarks` gives per-kernel VGPRs, AGPRs, spills, scratch, LDS and occupancy at compile time. Rebuild with the
  same flags plus the remark flag after each change.
- The register footprint is VGPRs plus AGPRs. On gfx90a and later CDNA they share one allocation and occupancy follows
  the total. How scaleprof reports the split, and what it says would give more occupancy: `scale:profile`
  (`scaleprof-output.md`); the remarks give the exact counts.
- Scratch above zero with zero spills: dynamically indexed private arrays or stack objects. Launch bounds do nothing
  for these. Make the sizes and indices compile-time, or move the state across lanes.
- VGPRs at the cap `scaleprof summary` reports, spilling, block smaller than 1024: a kernel with no declared block
  size is compiled for 1024-thread blocks, which caps its registers. Declare `__launch_bounds__(<actual block size>)`.
- `__launch_bounds__(n, minBlocks)` that forces occupancy usually spills and is slower. Check spills before timing.
- A launch bound smaller than the block you launch builds, then the launch fails or the tests fail.
- A branch-free rewrite of a fully unrolled kernel can make one huge basic block; the scheduler hoists loads and
  registers explode. Rolled versus unrolled loops is a register-pressure knob as well as a speed knob.

## C. ISA checklist

`scaleprof isa <binary or .so>` (no GPU) prints per kernel the registers, scratch, LDS and the static
instruction mix; `-d -k '<regex>'` lists the instructions, `-S` with them adds source lines (build with `-lineinfo`,
which doesn't change the code). `scaleprof isa --diff old new` gives what changed between two builds, class by class
and mnemonic by mnemonic. Without it: `nvcc --cuda-device-only -S`, and diff opcode histograms
(`grep -oE '^\s+[a-z_0-9]+' k.s | sort | uniq -c | sort -rn`).

- Wave-uniform data (the same for every lane): scalar loads (`s_load_*`) are right. `scaleprof isa` counts vector
  loads whose address has no per-lane term and says what to try (`scale:scale-tuning` has the compiler side); the count
  is static, so treat it as candidates.
- VALU against SALU; 64-bit address arithmetic per load (much of it means indexing is the cost); loads per element
  against what the algorithm needs.
- Spills: `scratch_*` instructions and a private segment. A private segment with no scratch instructions is local
  arrays, not spills. AGPR moves (`v_accvgpr_*`) in a kernel with no matrix instructions are likely spill storage.
  `v_readlane`/`v_writelane` counts can be SGPRs parked in VGPR lanes, which needs no scratch, or wave reductions;
  the assembly can't tell which, so a count alone isn't a spill verdict.
- `v_pk_*` with extra `v_mov` (packing that costs registers); `ds_bpermute` where you expected DPP; long `exec`-mask
  sequences around a math intrinsic (denormal handling without flush-to-zero); the number of `s_barrier`; `s_waitcnt`
  density around loads.

## D. Classify

| What you see | Reading | First move |
|---|---|---|
| GPU idle a fifth or more of the time, or kernels well under the elapsed time | host-bound | syncs, copies, host work between launches, before any kernel |
| Memory unit busy, DRAM traffic near the measured floor | DRAM bandwidth | move fewer bytes: reuse, layout, smaller types, fusion |
| Memory unit busy, DRAM traffic moderate, L2 hit rate high | too many memory instructions for data already on chip | section 5 of the playbook, in its order: repeats inside a thread, outputs per thread, scalar uniform loads, then LDS; coalescing won't help |
| Memory unit busy, DRAM moderate, L2 hit rate low | scattered or uncoalesced access | layout, access order, coalescing |
| VALU busy high, memory idle | compute or issue | fewer instructions, hoist invariant work; then the issue-slot floor (A) |
| Neither unit busy | latency from the structure: serial LDS round trips, barriers, one load in flight | change the work mapping; count shared reads per FMA |
| Both low, occupancy low (registers or LDS) | occupancy | fewer registers or less LDS, other block shape |
| Scratch above zero, zero spills | private arrays in memory | compile-time sizes, or state across lanes |

`scaleprof summary` prints a `Likely bound:` line per kernel when the run had the counters it reads, with a next step
(on the same line with `--brief`). "memory-instruction-bound" only says the memory pipeline was active; split it with the rows above (DRAM
traffic, and `L2CacheHit` in a second run). Treat the class as a pointer to the figures, not a verdict.

## E. Correctness under reordering

- Find out how the tolerance is defined. Relative per element and scaled by the sum of the terms' magnitudes behave
  very differently when sums are reassociated.
- Record the maximum error over the tolerance per variant; a rising trend warns before a failure.
- With fast-math or flush-to-zero on, re-check that ratio.
- State the assumption a shortcut relies on (a read skipped because it's valid only in one mode, a boundary value never
  stored), and test the case where it would break.
- Edge sizes: 1, the smallest size the code accepts, odd sizes, so every boundary path runs; check for reads past
  the end of each dimension.
