# Bug report template

Make reporting effortless: give the user **one self-contained markdown block they can copy and paste** as-is into a
GitHub issue, Discord or an email, and also save it as `scale-bug-report-<topic>.md` next to the reproducer (one
block and one file per issue). Put the
reproducer source inside the block when it's short (under ~150 lines); otherwise say "attached" and keep the file
next to the report. Use four backticks for the outer fence so the code blocks inside survive copying:

````markdown
## <one-line summary> (<confirmed | suspected> SCALE <bug | performance issue | missing API>)

### What happens
<expected vs actual, error messages verbatim; for performance: time per operation with SCALE and with the reference
on the same GPU, and the GPU's relevant peak>

### Reproducer
```cuda
<minimal standalone source>
```

Build and run:
```sh
<exact commands>
```

Output with SCALE:
```
<verbatim>
```

Output with <reference toolchain and GPU>:
```
<verbatim, or "not available">
```

### Original project (only if public and open source)
<repository URL, commit, permalinks to the relevant lines, build and run commands; omit this section otherwise>

### What was ruled out
<undefined behaviour, warp-size assumptions, unequal comparison, measurement artefacts, ... and how>

<scale-bug-info output>

---
*This report was drafted with an AI assistant (Claude Code with the scaleprof plugin). The reproducer and outputs
above were run on the reporter's machine; the analysis may contain mistakes.*
````

- Keep the AI disclaimer at the end of the block; don't remove or reword it to sound human-written.
- For GPU crashes, add a note on the extra detail available with `REDSCALE_CRASH_REPORT_DETAILED=1` (trap handler
  details: registers and some symbol names) or `REDSCALE_CRASH_DUMP=<file>` (writes the crashing kernel's machine
  code, i.e. part of the user's compiled program). Explain what each shares; the user decides whether to include it.
- Only verbatim outputs that were actually produced go in the block. Nothing from the user's own code, paths or data
  unless the project passed the public open-source checks above (then links only, at the published commit) or the
  user agrees.

