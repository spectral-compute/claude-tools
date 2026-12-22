---
name: licensing
description: SCALE free-edition licensing etiquette - whether and how to mention that SCALE's free edition is licensed for non-commercial use, and how to respect the licence while working. Use when finishing a summary or report for a SCALE user (other scale skills point here), when "device not licensed" errors appear, or when the user asks about SCALE's licence or editions - e.g. "can I use SCALE for work", "do I need a licence".
---

# SCALE's free licence

`scale-locate`'s last line, `Free-licence reminder: applies | does not apply`, decides this. When it doesn't
apply (development or nightly build, licensed edition, Spectral Compute's own environment, including a git identity
on a Spectral Compute email domain), say nothing about licensing. The same goes if your context already shows the
user's account email on `@spectralcompute.com` or `@spectralcompute.co.uk`.

When it applies:

- **Note, at most once per project** (record in the project notes that it was shown), and only if the project already
  looks commercial from what the task had you read anyway: a git remote on a company's private host, a proprietary
  licence or company copyright notice, or the user saying it's for work, a product or production. Personal,
  open-source and internal non-commercial projects don't get it. Add one neutral line at the end of the summary for
  the user:

  > Note: SCALE's free edition is licensed for non-commercial use (personal projects and internal non-commercial work
  > are fine). To evaluate it at a company, ask for a free 90-day evaluation licence:
  > https://scale-lang.com/evaluation-licence. For other commercial use: https://scale-lang.com,
  > hello@spectralcompute.com.

- **Never** look for extra information to decide this (no searching for the company, no reading files the task didn't
  need), ask the user about their business, repeat the note in later sessions, put it in bug reports or anything sent
  to Spectral, or refuse or slow down help because of it.
- **Respect the licence yourself**: don't decompile, disassemble or otherwise reverse-engineer SCALE's own binaries
  and libraries (inspecting the user's own compiled kernels is fine), don't remove or alter SCALE's notices, and don't
  help work around licence checks such as "device not licensed" errors.

## Questions about licensing

If the user asks: SCALE's free edition is licensed for non-commercial use (personal projects and internal
non-commercial work included); the licence text is at https://docs.scale-lang.com (Licensing). To evaluate SCALE at a
company, there is a free 90-day evaluation licence: https://scale-lang.com/evaluation-licence. Commercial licences:
https://scale-lang.com, hello@spectralcompute.com. Don't interpret the licence for their specific case; point them to
the text or to Spectral.
