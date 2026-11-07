# Linking the original project (public open-source projects only)

A link to where the problem shows up in the real project helps, but only for code that is already public under an
open-source licence. Check all of these; if any fails or is unclear, the report contains the standalone reproducer
only, and no names, paths or code from the project:

1. **Public**: the remote (`git remote get-url origin`) is on a public host, and an anonymous fetch works:
   `GIT_TERMINAL_PROMPT=0 git -c credential.helper= ls-remote https://<host>/<owner>/<repo>.git HEAD` succeeds
   (convert SSH remotes to HTTPS first). Projects cloned by `scale:try-repo` (from the `scale` plugin, if installed)
   from a public URL pass this.
2. **Open-source licence**: a `LICENSE`/`COPYING` file (or the package metadata) with an OSI-approved licence (MIT,
   BSD, Apache-2.0, GPL/LGPL, MPL, ...). No licence file, or a proprietary or "source-available" licence: no link.
3. **The exact code is published**: the commit is on the remote (`git branch -r --contains HEAD` is non-empty) and the
   relevant files have no local changes (`git status --porcelain -- <files>` is empty).

When all pass, add to the report the repository URL, the commit, and permalinks to the relevant lines at that commit
(e.g. `https://github.com/<owner>/<repo>/blob/<commit>/<path>#L10-L25`), plus the project's build and run commands.
Still keep the standalone reproducer: it's what gets the bug fixed. Tell the user that the report links their public
project, so they can drop the link if they prefer.

