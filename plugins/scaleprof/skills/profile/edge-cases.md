# Profiling edge cases

- **"no profile was written: no process used SCALE"**: the program didn't run on SCALE (wrong binary, another CUDA
  runtime on its library path, or it never used the GPU). Building it with SCALE is covered by `scale:porting` (from
  the `scale` plugin, if installed).
- **Crashed or killed program**: the profile keeps what was recorded except roughly the last few milliseconds, and
  scaleprof warns that a process exited before finishing its profile. If the crash came right after the GPU work,
  there may be no kernels at all: say data is missing, not that nothing ran.
- **`scaleprof` itself killed**: per-process parts are left as `<name>.<pid>.scaleprof`; combine them with
  `scaleprof join -o <name>.scaleprof <parts>...`.
- **Profile already exists**: `run` refuses without `-f`; choose a new name.
- **MPI / several processes**: one profile per rank, then combine:
  `mpirun -n 4 sh -c 'scaleprof run -o out/rank$OMPI_COMM_WORLD_RANK.scaleprof ./app'`, then
  `scaleprof trace -o all.json.gz out/rank*.scaleprof` (or `scaleprof join`). `summary` reads one profile at a time.
- **Program hangs under the profiler**: stop it, tell the user, and retry without counter options; if it still hangs,
  try a shorter `--duration`. If it runs fine without `scaleprof`, it's a profiler problem: `scale-core:report-bug`.
- **Profiler bugs**: `scaleprof` crashing, or a trace that contradicts itself (work overlapping on one stream lane,
  arrows pointing backwards in time, totals that disagree with `scaleprof summary`) is a SCALE bug too:
  `scale-core:report-bug`.
- **Huge output**: never `cat` or `Read` a trace into context; query it (the `scaleprof:query` skill). `scaleprof dump`
  prints every record; use it only with `grep`/`head`.
