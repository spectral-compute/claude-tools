# CUDA optimisation techniques by bottleneck

Pick from the section matching the *measured* bottleneck. Priorities follow NVIDIA's CUDA C++ Best Practices Guide
(high-priority items first). Notes marked **AMD** apply to SCALE on AMD GPUs.

## Host-bound: the GPU is idle

| Technique | When | Notes |
|---|---|---|
| Minimize host-device transfers (high) | Copies dominate, or data goes back and forth each iteration | Keep data on the GPU between kernels; run small serial steps on the GPU even if they're not faster there than on the CPU, if that avoids a copy |
| Pinned host memory | Copies from `malloc`/`new`/`std::vector` memory | `cudaMallocHost` or `cudaHostRegister`; enables truly async copies and higher bandwidth. Don't pin huge amounts: it reduces memory for the OS |
| Batch small copies | Many copies of a few KB | One large copy, or pack into a struct/buffer |
| Overlap copies and compute | Copies and kernels alternate with idle gaps | Split work into chunks on several streams (copy chunk i+1 while computing chunk i), with pinned memory |
| Remove unnecessary syncs | `cudaDeviceSynchronize`/`cudaStreamSynchronize` in loops | Sync only where the host needs results; use events (`cudaEventRecord` + `cudaStreamWaitEvent`) for GPU-GPU ordering |
| Non-blocking streams | Streams serialised by the legacy default stream | `cudaStreamCreateWithFlags(..., cudaStreamNonBlocking)`, or compile with `--default-stream per-thread` |
| Reduce launch overhead | Many kernels of a few µs | Fuse kernels; more work per thread/block; CUDA graphs (capture once, launch many times) for repeated sequences |
| Avoid allocation in loops | `cudaMalloc`/`cudaFree` per iteration | Allocate once and reuse; `cudaMallocAsync` with memory pools |
| Overlap host work | Host computes between launches | Enqueue GPU work first, then do host work, then sync |

## Memory-bound kernels

| Technique | When | Notes |
|---|---|---|
| Coalesced global access (high) | Strided or scattered accesses | Consecutive threads access consecutive addresses; structure-of-arrays instead of array-of-structures; transpose through shared memory |
| Reuse data from shared memory (medium/high) | Same global data read by many threads or many times | Tiling (e.g. matrix multiply); load a tile once per block, `__syncthreads()`, compute from shared memory |
| Fewer bytes | Bandwidth near peak | Smaller types (`half`, `int16`) where precision allows; compress indices; avoid redundant writes; fuse kernels that re-read intermediates |
| Vectorized loads/stores | Many narrow accesses | `float4`/`int4` loads on aligned data reduce instruction count |
| Avoid shared memory bank conflicts | Bank-conflict counter high, or strided shared accesses | Pad arrays (`[N][N+1]`), change access order |
| Cache-friendly order | Low L2 hit rate | Improve locality: block-wise traversal, reorder work so neighbouring blocks touch neighbouring data |
| Avoid register spills | "local memory per thread" > 0 | Reduce live variables, smaller per-thread arrays, `__launch_bounds__` to tune; `-fcuda-remarks` shows spills at compile time (`scale:scale-tuning`) |

**AMD**: shared memory ("LDS") size per block and per multiprocessor differs from NVIDIA (the `scaleprof summary`
device information shows it); tile sizes tuned for an NVIDIA GPU may not fit or may limit occupancy differently.

## Compute-bound kernels

| Technique | When | Notes |
|---|---|---|
| Faster math (medium) | Transcendentals or division dominate | Intrinsics (`__expf`, `__fdividef`, `rsqrtf`) or fast-math flags, only if results stay within the project's tolerance |
| Avoid double precision where unneeded | `double` math, or float literals without `f` | `1.0f` not `1.0`; consumer GPUs have low FP64 throughput, MI-series don't (see AMD CDNA2/CDNA3 below) |
| Strength reduction (low) | Integer division/modulo by constants or powers of two | Shifts and masks; precompute reciprocals |
| Less redundant work | Same values recomputed per thread | Hoist out of loops, precompute tables, use shared memory |
| Use specialized hardware | Dense matrix math | Libraries (cuBLAS etc.) or matrix-multiply instructions; check support and speed on the target first |

## Latency-bound kernels (neither memory nor compute saturated)

| Technique | When | Notes |
|---|---|---|
| Enough parallelism | Grid smaller than the GPU (few blocks) | More blocks: smaller blocks, more work items, process several problems per launch, or run independent kernels concurrently |
| Occupancy (medium) | Achieved occupancy low and memory latency not hidden | Fewer registers (`__launch_bounds__(threads, minBlocks)`), less shared memory per block, different block size |
| Instruction-level parallelism | Long dependency chains | Several independent accumulators per thread; unroll loops (`#pragma unroll`) |
| Avoid divergence (high) | Threads of a warp take different branches | Reorganize data so warps take the same path; replace branches with arithmetic/select |
| Cheaper synchronisation | Many `__syncthreads()` or atomics on few addresses | Warp-level primitives (`__shfl_*_sync`, cooperative groups) for reductions; hierarchical reductions (warp → block → global atomic) |
| Block size multiple of the warp size (medium) | Odd block sizes | Multiple of 32 on NVIDIA; **AMD**: multiple of 64 on wave64 GPUs (GFX9/CDNA), 32 on RDNA |

## Algorithmic

Often the biggest win and the most invasive: a different algorithm, data structure or precision, removing work
altogether (e.g. a closed form for a recurrence, early exit, sparsity). Propose these to the user with the expected
gain and the risks (numerical differences, code size) before doing them; if nobody can answer, record them as
proposals unless the task allows such changes.

## AMD CDNA2/CDNA3 (MI200/MI300)

- Wavefronts are 64 wide; a CU has 4 SIMDs. Occupancy is limited by VGPRs per wave (up to 8 waves per SIMD at low
  VGPR use) and by LDS; the profile's occupancy limiters and the `MeanOccupancyPerCU` counter show it.
- LDS is 64 KiB per CU, in 32 banks of 4 bytes.
- FP64 throughput is high, the same order as FP32, unlike consumer GPUs; `float` still halves the bytes moved and CDNA2+
  has packed FP32, so measure before switching either way.
- Matrix cores (MFMA) cover dense matrix math, including FP64 on CDNA2 and later; reach them through libraries
  (rocBLAS behind SCALE's cuBLAS) or CUDA `mma`/`wmma` code, which SCALE translates to them.
- Warp size, shuffles, flags and other SCALE specifics: `scale:scale-tuning`.
