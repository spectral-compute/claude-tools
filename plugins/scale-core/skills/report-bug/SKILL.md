---
name: report-bug
description: Confirm that a problem is caused by SCALE (not the user's code, their setup, or unrelated tools), build a minimal standalone reproducer, and get it reported to Spectral Compute. Use whenever a CUDA program built with SCALE hits a compiler crash or rejection of valid code, a missing CUDA API or library function, wrong results, a GPU crash or hang, or a severe performance gap against NVIDIA CUDA or HIP, or the user asks - e.g. "is this a SCALE bug", "report this to Spectral", "make a reproducer".
argument-hint: "[symptom]"
---

# Reporting SCALE bugs

Problem: `$ARGUMENTS` (or the one found in this conversation).

SCALE aims to run CUDA programs exactly as NVIDIA's CUDA does, so a program that works with NVIDIA CUDA and fails with
SCALE is usually a SCALE bug, and SCALE is fixed on the strength of user reports. **When a problem is confirmed to be
SCALE's, insist on reporting it**: tell the user plainly that it should be reported, prepare the report, and remind
them once at the end of the task, unless they've sent it or declined. A workaround in the user's code is fine to get
them unblocked, but it doesn't replace the report, and the workaround should be marked in the code as one.

But first make sure it really is SCALE: every report is reviewed by a person, so a report that isn't about SCALE
wastes their time, and undefined behaviour in the program that NVIDIA's toolchain happens to tolerate is the user's
bug.

Check `scale-project-notes show` for SCALE bugs already reported or drafted for this project, and add new ones
there (see `scale-core:project-notes`).

If the cause isn't known yet (a crash, hang or wrong result in a larger program), debug it first with `scale:debug`
(from the `scale` plugin, if installed) and come back once it's narrowed down.

## 0. Is SCALE involved at all?

**Report** (after the checks in step 1):

- CUDA code, the user's or third-party (libraries, open-source projects), that builds and works with NVIDIA's CUDA
  but fails to compile, is rejected, crashes, gives wrong results or is severely slower with SCALE.
- Crashes or internal errors of SCALE's own tools: its `nvcc`/compiler, runtime and libraries, `scaleenv`,
  `scaleinfo`, `scaleprof`.
- Missing CUDA APIs or library functions ("No such function: ..."): gaps Spectral wants to hear about.
- SCALE's documented setup steps failing on a supported system that meets the documented requirements.

**Don't report to Spectral, and don't suggest it**:

- Bugs in tools unrelated to SCALE: CMake, make/ninja, the host compiler (gcc, system clang), Python and its packages,
  Perfetto/`trace_processor`, ROCm/HIP tools (`hipcc`, `hipify`, `rocprofv3`), NVIDIA's tools and drivers, editors,
  container runtimes, the helper scripts of the scale plugins. If anything, those go to their own maintainers, and
  only if the user wants.
- Setup and environment problems: `scaleenv` not activated (or sourced from an unsupported shell), wrong or
  unsupported GPU target, amdgpu driver not loaded, no access to `/dev/kfd`, libraries not found at run time because
  of the build's rpath/`LD_LIBRARY_PATH`, missing system packages, out of disk or memory. Fix them with the user,
  using SCALE's troubleshooting docs (https://docs.scale-lang.com) and the `scaleprof:setup` (from the `scaleprof`
  plugin, if installed) and `scale:porting` (from the `scale` plugin, if installed) skills.
- The program's own bugs and undefined behaviour (step 1), including code that only worked by luck with NVIDIA.
- "Device not licensed" errors (`cudaErrorDeviceNotLicensed`): the installed SCALE edition doesn't cover that GPU;
  a licensing matter for Spectral's sales contact (hello@spectralcompute.co.uk), not a bug report.
- Documented differences from NVIDIA CUDA (SCALE's "Differences from NVIDIA CUDA" page), and hardware limits (a GPU
  that is simply slower or has less memory).
- Problems already fixed in a newer SCALE release, once confirmed by trying it.

When unsure whether SCALE is involved, find out (e.g. reproduce without the third-party tool, or with NVIDIA's
toolchain) before mentioning a report. Never suggest reporting "just in case".

## 1. Confirm SCALE is the cause

Establish, with evidence:

1. **It reproduces** reliably with SCALE (same input, several runs), with the current SCALE version. If the user is on
   an old version, try the latest first if they can. If several SCALE versions or builds are installed
   (`scale-locate` lists them), check which are affected: the newest one that still works narrows the cause down
   a lot, so put it in the report.
2. **A reference toolchain behaves correctly**: the same code and input built with NVIDIA's `nvcc` on an NVIDIA GPU,
   or the same algorithm with HIP on the same AMD GPU. With SCALE on NVIDIA (`scaleenv sm_XX`) also failing, the
   compiler is implicated, since SCALE on NVIDIA uses NVIDIA's own runtime; with only AMD failing, SCALE's runtime or
   AMD-specific code generation is.
3. **The program isn't relying on undefined or unspecified behaviour.** Check, and say what you checked:
   - Out-of-bounds or uninitialized accesses and races: `compute-sanitizer --tool memcheck`/`racecheck`/`initcheck`
     on NVIDIA if available; otherwise review the indexing and synchronization of the failing kernel.
   - Warp-size assumptions: literal `32`, 32-bit warp masks, implicit warp-synchronous code without `__syncwarp()`.
     These fail only on 64-wide-warp GPUs and are the user's bug (fixable portably; see `scale:scale-tuning`).
   - Compute-capability-dependent code paths that pick NVIDIA-specific code.
   - Type punning through pointers with `-fstrict-aliasing`, or numerical differences from fast-math or reduction
     order (differences within tolerance aren't bugs).
   - Ignored CUDA API errors: rerun with `SCALE_EXCEPTIONS=1`.
   - Reliance on timing, scheduling order of blocks, or other behaviour CUDA doesn't guarantee.
4. **SCALE's own messages**: compiler crash output, "No such function", runtime exceptions. These are SCALE's by
   definition (a missing API is a gap to report even though it isn't a defect).

If the problem is clearly in SCALE's territory (step 0) but the evidence is incomplete (e.g. no NVIDIA GPU to
compare with), say so, list what was ruled out, and recommend reporting it as a *suspected* bug with that caveat. If
it isn't clear that SCALE is involved at all, don't recommend a report.

### Performance bugs

Severe slowness is a SCALE bug too. The criteria and what to rule out first are in
`${CLAUDE_SKILL_DIR}/performance.md`; read it whenever the problem is speed rather than a wrong result or crash.

## 2. Build a minimal reproducer

The compile-run-shrink loop is noisy: delegate it to the `scale-repro` agent (give it the symptom, the pattern in
words, the SCALE install and target), and review what it returns. If the user doesn't want subagents (or they aren't
available), do the same work inline and keep the conversation lean: read only the tail of logs, and summarize long
outputs.

Write a **new, standalone** `.cu` file that reproduces the problem, rather than sending the user's code:

- Recreate the failing pattern from scratch (same API calls, launch configuration, data types, the language
  construct the compiler mishandles), with synthetic data. Don't copy proprietary code, names or data into it.
- Minimal: one file, `main()` that prints expected vs actual and exits non-zero on failure; no dependencies beyond
  CUDA and the C++ standard library unless the bug is in a library (then call just that library function).
- Build and run it in a new directory outside the project (default `~/scale-repro-<short-name>/`; tell the user the
  path) with SCALE and confirm it fails **the same way**. If a reference toolchain
  is available, confirm it passes there. A reproducer that doesn't reproduce is worse than none.
- Shrink it while it still fails: remove code, reduce sizes, simplify types.
- Crashes and hangs: get a backtrace of the reproducer. Crash: `gdb -batch -ex run -ex bt --args ./repro`
  (the crashing thread); hang: `gdb -p <pid> -batch -ex 'thread apply all bt 20' | head -200`, then keep the threads
  that are waiting inside SCALE or the program. If the SCALE install has debug symbols
  (`scale-locate` says so for development builds), SCALE's own frames show function names and source lines:
  include them. Trim frames from the user's own code if they're confidential.
- For compiler crashes, the compiler prints paths to a preprocessed source and run script (usually in `/tmp`). They
  contain the user's code: tell the user that attaching them helps most if they may share them; otherwise reduce
  them (by hand, or with `cvise` if installed) or report only the compiler output.
- If no standalone reproducer can be made, describe the failing program's pattern in words and say so.

### Linking the original project

Only for projects that are public under an open-source licence; the checks and what to link are in
`${CLAUDE_SKILL_DIR}/public-projects.md`. Otherwise the report contains the standalone reproducer only.

## 3. Write the report

Include `scale-locate`'s line for the install used (version, nightly or development build, debug symbols), and collect
the environment with `scale-bug-info` (on PATH with this plugin), run in the same environment as the failing build,
e.g. `bash -c 'source /opt/scale/bin/scaleenv gfx1100 && scale-bug-info'`. It prints a markdown section with the SCALE
package version, compiler, OS, kernel, driver, GPUs and relevant environment variables, without hostname or user name.
If it says the SCALE version is unknown, leave a placeholder for the user to fill in. SCALE installs also include
`scale_bugreport`, a much more detailed system dump (it includes the hostname via `uname -a` and the kernel
configuration); mention that the user can attach its output if they're comfortable sharing it.

Make reporting effortless: one self-contained markdown block the user can paste as-is into a GitHub issue, Discord or
an email, saved as `scale-bug-report-<topic>.md` too. Follow the template and rules in
`${CLAUDE_SKILL_DIR}/template.md` exactly, including the AI disclaimer at the end.

After the block, tell the user where to send it (from SCALE's "Report a bug" page): GitHub issues at
https://github.com/spectral-compute/scale-validation/issues (paste the block as the issue body), Discord
https://discord.gg/KNpgGbTc38, or hello@spectralcompute.co.uk.

Bug reports never mention the user's licence, edition or what their project is for.

**Never submit anything yourself**: no issue creation, no uploads, no emails. Show the user the report and the
reproducer, check with them that nothing confidential is in it, and let them send it.
