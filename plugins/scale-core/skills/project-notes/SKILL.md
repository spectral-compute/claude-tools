---
name: project-notes
description: Per-project notes for SCALE work, so facts gathered once (SCALE installs and target, GPU, edition, build/test/benchmark commands, baselines, bugs already reported) are reused in later sessions while they still apply. Use at the start of any SCALE profiling, porting, optimization or bug-report work in a project, after gathering such facts, and when the user asks what's known about the project or to forget it.
---

# Project notes (reuse across sessions)

Facts that take effort to gather are kept in per-project notes, managed with `scale-project-notes` (a markdown file in
`~/.local/state/scale-claude/`, outside the project; local only, never shared):

- **First**, `scale-project-notes show`. Reuse what still applies instead of re-detecting it. If it says the
  environment changed, re-check the environment facts (installs, `scaleprof`, GPU, edition) and update them. Project
  facts (build, run and benchmark commands, tolerances) still apply unless they fail or the project has changed a lot
  since the noted commit.
- **After gathering something**, update the file (`scale-project-notes path` gives it) with short bullets, then run
  `scale-project-notes stamp`.
- **Worth keeping**: the SCALE install and target used, usable `scaleprof`, edition and whether the free-licence note
  was already shown (show it once per project, not per session), shared-machine verdict, GPU product and its peak
  memory bandwidth, PCIe link limits, Nix verdict, build/test/benchmark commands that worked, correctness check and
  tolerance, baseline numbers with their commit, SCALE bugs already reported or drafted (don't redo them), `.clangd`
  status.
- Facts only: no secrets, source code or data. If the user asks to forget, delete the file.
