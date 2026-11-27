# scaleprof isa and scaleprof bw

`scaleprof help isa` and `scaleprof help bw` list your install's options (the plugin can lag the install). They say
what the code is and how fast the card streams.

## scaleprof isa

```sh
scaleprof isa app.so                         # a table per kernel (default)
scaleprof isa -d -k 'force_r2<5, 8, 4, 1>' app.so   # instructions of kernels whose demangled name matches
scaleprof isa -l app.so                      # list the kernels
scaleprof isa -p base.scaleprof app          # the profile's kernels first, longest GPU time first, with the time
scaleprof isa --diff before.so after.so      # two builds, per kernel
```

- **Static, and no GPU.** It reads the AMDGPU code objects in a program, library or object (or a
  `nvcc --cuda-device-only -c` output). It never
  launches GPU work and needs no profile. Counts are instructions in the code, not executed ones: a loop body counts
  once.
- Kernels are named demangled (`-k` matches those); `--mangled` shows mangled names. Kernels in several translation
  units (`static` ones) appear once per unit ("TU n"). With `-p`, kernels the profile lacks go last, "not in
  profile"; same-named kernels from several units share one profile time.
- Device code that is bundled or compressed (a `hipcc` host binary) isn't found: build the device object alone.
- **Registers line**: the kernel descriptor's VGPRs (split at the AGPR offset when there is one), SGPRs, scratch per
  thread and LDS per block. These are the compiler's allocation, which can differ from a launch's.
- **Source lines**: `-d -S` shows the source line for each instruction, but only if the code has line tables. Build
  with `-lineinfo` (nvcc's spelling; the generated code and register counts don't change). Without them `isa` says
  there are none.

### Instruction mix

```
    Instructions (static): 1096
        VALU 587 (MFMA 0), SALU 58, branches 10, waitcnt 92, barriers 0, control 4
        Vector memory: loads 192 (global 192, buffer 0, flat 0, scratch 0), stores 3, atomics 0
        Scalar memory: loads 16
        LDS: reads 20, writes 14
        Lane moves: readlane 0, writelane 0, readfirstlane 0; AGPR moves 100
        Spills: scratch loads 0, stores 0, private segment 0 B per thread
            AGPR moves in a kernel with no MFMA: likely spill storage, used when the arch VGPRs run out
```

The categories don't overlap and add up to the total (with "unclassified", which names the first mnemonic it didn't
know). VALU includes MFMA but not `v_readlane`, `v_writelane`, `v_readfirstlane` or `v_accvgpr_*`, which are lane and
AGPR moves. Control is `s_endpgm`, `s_nop`, `s_sleep`, `s_setprio`, `s_sendmsg`, `s_trap`, `s_delay_alu`, `s_clause`
and cache control. A `Packed arithmetic:` line appears when at least a tenth of the VALU instructions (and at least
20) are packed (`v_pk_*`) in a kernel using 96 registers or more: the packing may be costing occupancy, and
`-Xcompiler -fno-slp-vectorize` is the build to compare.

The spill line is a heuristic, checked on gfx9 only: the AGPR-move note can have other causes. Readlane and writelane
are only counted (SGPR spills to lanes and wave reductions use them, with no private segment). A private segment with
no scratch instructions is local arrays or stack objects, not spills.

### Uniform-address loads

A kernel with vector loads (`global_load_*`, `buffer_load_*`, at least a dword) whose address is built only from
SGPRs, constants and VGPRs holding one value per wave gets a line like `Uniform-address vector loads: N of M (address
has no per-thread term, so every lane loads the same data; static, divergent exec not checked; first at +0x..)`, and
`-d` notes each one. After all kernels, when any has such loads, the table prints once a note that they may be
candidates for scalar loads: the compiler keeps a vector load when it can't prove nothing writes the data first, often
because a `__syncthreads()` comes before the load; `-fcuda-remarks` names what blocks each one, and loading before
the barrier, or passing data no thread writes during the kernel as a `const T* __restrict__` kernel parameter, can let
it use a scalar load (`scale:scale-tuning`). The flag ignores control flow (a value written under a divergent `exec`
can be flagged wrongly: treat the count as candidates), misses values that are uniform only through the launch's thread
mapping or that go through an AGPR, and doesn't flag loads with `glc`/`slc`/`nt`/`sc0`/`sc1` or an address loaded
from memory.

### Loops

Under the instruction mix, `Loops (static, up to 3, innermost first; an outer loop's counts include the loops inside
it):` lists each loop's address range, instruction count and how many are VALU (with MFMA), SALU, vector loads,
stores, scalar loads and LDS, then the source lines when there are line tables. It is the view for a compute-bound
kernel's hot loop: what the loop body does per iteration, not how often it runs.

### --diff

Per kernel: registers, scratch, LDS, static instruction count, then every class and every mnemonic whose count
changed, old -> new, largest first. Kernels pair by mangled then demangled name; ones in one build only are listed.
Differently named kernels (a renamed or reworked kernel) are compared only when `-k` leaves one in each build.
Different architectures are refused. Identical counts print `Result: identical`. Only counts are compared: the same
mnemonics in another order or with other operands read as identical.

## scaleprof bw

```sh
scaleprof bw --show                 # what is cached for GPU 0, and whether summary would use it; no GPU use
scaleprof bw [--gpu <n>] [--wait <s>]   # measure and keep the result
```

- Measures how fast the GPU streams memory (a read and a device-to-device copy): about a second and 2 GiB of GPU
  memory. `summary`'s `Likely bound:` line then compares kernels with this card's rate rather than the spec sheet.
  Run it only when the user asks for it: it needs the GPU to itself. It is a ceiling for plain streaming kernels, not
  a spec; a tuned kernel may beat it. gfx90a and gfx940-942 only.
- **It needs an idle card.** It measures only when `gpu_busy_percent` is 0 for three samples and no other process has
  queues on the GPU, waits up to `--wait` seconds (30 by default), then refuses. `--allow-busy` measures anyway but
  `summary` never uses a result taken that way.
- **Cache**: `$SCALEPROF_BW_CACHE`, else `$XDG_CACHE_HOME/scaleprof/bandwidth.txt`, else
  `~/.cache/scaleprof/bandwidth.txt`, one section per card and host. A result is reused only for the same host, PCI
  address, clocks, driver and ROCm version, if taken on a quiet card and at most 30 days ago.
  `bw --show` says why a result isn't usable (missing, changed, not quiet, stale).
- If `SCALEPROF_BW_CACHE` is set by the environment (for example, a cache mounted read-only), `--show` reads it;
  don't expect `bw` to be able to rewrite it.
- Without a usable result `summary` is unchanged (the published-peak wording). With one, a memory-bound kernel line
  reads `DRAM x% of the measured ... streaming rate`.
