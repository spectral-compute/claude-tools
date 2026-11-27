# Optimisation playbook

Read this once before your first edit. Each step says what to look at and what that should make you do next: if
you see X, do Y before Z. The details and checklists are in `playbook-reference.md` next to this file; each step
names its section. How to time a change and when to stop: the `scale:optimize` skill.

## 1. What is measured

- What does the timer that counts cover: one kernel, a loop, the whole program with start-up and teardown? Which
  input sizes or shapes count, and which of them does the benchmark you run actually time?
- Time every size class that counts, plus one small and one odd size, per kernel. The slowest
  kernel often differs by size.
- How is correctness checked: relative per element, or scaled by the sum of the terms' magnitudes? It decides
  whether reordering a sum is safe (section 9).

## 2. Where the time goes

1. **Whole program first.** Compare the kernels' total GPU time with the program's own elapsed time, and look at GPU
   busy % and the API calls the host spends its time in (`scaleprof run` prints all of these in its first
   output; `scaleprof summary -a` for the API calls). If the kernels are well under the elapsed time, or the GPU idles
   for a fifth or more of it, fix the host side (syncs, copies, host work between launches) before any kernel.
2. **Then per kernel, per size.** Rank by time share.
3. **Check each change moved the metric by about its share.** A change that moved its kernel but not the metric
   means the time is somewhere else: go back to item 1.
4. **After every big win, re-profile the whole program and re-rank.** Retry ideas that came out near zero before
   the win.

## 3. How far from the floor

- Memory: the measured streaming rate of this GPU, not the spec-sheet figure. `scaleprof bw` measures it; otherwise
  time a trivial kernel that reads and writes the same buffers.
- Compute: count issue slots from the ISA, not flops over peak; transcendentals and idle lanes make the real floor
  higher (reference A).
- Judge each kernel by the fraction of its floor it reaches, not by speed-up over the baseline. The one furthest from
  its floor, weighted by time share, is the next to work on.

## 4. Resources

Rebuild with `-fcuda-remarks` after each change (no GPU needed). Read reference B when:
- registers are high: the footprint is VGPRs plus AGPRs, not VGPRs alone;
- scratch is above zero with zero spills: dynamically indexed private arrays, which launch bounds don't fix;
- VGPRs sit at the cap `scaleprof summary` reports, with spills, and the block is smaller than 1024: declare the real
  block size in `__launch_bounds__`;
- you're about to force occupancy with `__launch_bounds__(n, minBlocks)`: check spills before timing.

## 5. Work audit (before any knob)

Read the hottest kernel's innermost loops in full first: the profile can't show repeated work. Write each output as a
sum of terms. For each sub-expression, list the indices it depends on, and compute it once in the loop or thread that
owns exactly those indices. Then count, per output, how many times each global value is loaded and each intermediate
is computed. The target is one.

Fix, in this order:
1. work repeated inside one thread: products and loads that don't depend on the loop around them;
2. work repeated across outputs that one thread could own together (several outputs per thread along the index the
   term doesn't depend on);
3. values the same for the whole wave (table entry, coefficient, loop bound) loaded with vector loads: make them
   scalar (`scale:scale-tuning` says how; section 8);
4. data neighbouring threads load and none shares: an LDS or register tile.

Restructure before tuning when:
- anything is loaded or computed more than once per output;
- neighbouring threads load overlapping data and share none of it.

Rules for a restructure:
- finish it before judging it: moving only part of the redundant work can be slower than the original;
- don't judge its first build: check registers and the ISA (section 8), since a structural change often loses to a
  fixable code-generation artefact at first;
- re-sweep the knobs afterwards (block shape, items per block, unroll): the optimum moves.

## 6. Classify, with counters that discriminate

Counters when the user or the project's instructions have asked for them (`scale:counters`; a counter command in the
instructions is asking, so use it here rather than guessing the class); otherwise use the
table in reference D with what the profile and the ISA show, and say the result is unconfirmed. Choose counters that
would separate two explanations (memory traffic, memory instructions, compute, latency or synchronisation), on every
kernel above about 15% of the time, not only the first. After each counter run, write down the conclusion and the next
experiment it implies. Memory unit busy with moderate DRAM traffic and a high `L2CacheHit` means too many loads of data
already on chip: work through section 5's order (repeats inside a thread first, LDS last); a block-shape change won't
fix it.

## 7. Change

- Order: work decomposition and data reuse (section 5), loop structure (hoist invariant work, fuse or split), then
  knobs.
- Put a parameter sweep in one command, not one value per command.
- When a rewrite that should give the same results fails the check: keep the last passing version as the fallback,
  compare against reference values from identical inputs, bisect the rewrite, and give it a fixed number of attempts
  (a handful) before reverting and moving on.

## 8. Look below the source

Read the ISA (`scaleprof isa`, or `nvcc --cuda-device-only -S`) when:
- registers or occupancy don't match what the source suggests;
- a structural change lost unexpectedly;
- a value that is the same for the whole wave (table entry, coefficient, loop bound) is loaded in a hot loop.

Diff the instruction counts of two of your own builds (`scaleprof isa --diff old new`). Checklist in reference C.

## 9. Correctness

- Track the maximum error over the tolerance per variant, not only pass or fail; a rising trend warns early.
- Compare outputs with the baseline on the benchmark sizes too, not only the test sizes.
- Test edge sizes: dimension 1, the smallest size the code accepts, odd sizes, so every boundary path runs.
- Reference E before reordering sums, enabling fast-math or skipping work on an assumption.
