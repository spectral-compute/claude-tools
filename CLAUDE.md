# SCALE Claude Plugins

(`AGENTS.md` and `GEMINI.md` are symlinks to this file; edit `CLAUDE.md`.)

A Claude Code plugin marketplace (`.claude-plugin/marketplace.json`, name `scale`) with five plugins in `plugins/`:

| Plugin | Contents | Depends on |
|---|---|---|
| `scale-core` | skills environment, report-bug, licensing, project-notes; agent scale-repro; `bin/scale-{locate,project-notes,nix-detect,bug-info}` | – |
| `scaleprof` | skills profile, analyze, compare, query, regression, counters, setup, view, report; agent scaleprof-analyst; `bin/scaleprof-{query,compare}` | scale-core |
| `scale-lsp` | skill configure; `.lsp.json` + `bin/scale-clangd`; SessionStart hook warning about a duplicate scale-lsp | scale-core |
| `scale` | skills porting, debug, cmake, optimize, scale-tuning, cross-compare, improve, try-repo | scale-core, scaleprof, scale-lsp |
| `scale-all` | nothing of its own | all of the above |

## Installing for a user

From a checkout (or the repo URL):

```sh
claude plugin marketplace add <path-or-url-of-this-repo>
claude plugin install scale-all@scale          # or one plugin, e.g. scaleprof@scale
```

Then the user restarts Claude Code. In other harnesses (see the README), the agent puts each plugin's `bin/`
directory on `PATH` in its own shell commands (or its harness's environment setting).

After pulling or editing a checkout used as the marketplace:
`claude plugin marketplace update scale && claude plugin update scale-all@scale`, then restart. To try changes
without touching the user's config, use a throwaway config dir: `CLAUDE_CONFIG_DIR=$(mktemp -d) claude plugin ...`.

## Working on the plugins

- Run `scripts/check` before committing; it must print `ok`. It validates every plugin and checks cross-plugin
  references, dependencies, versions and the shell helpers.
- All plugins share one version: bump every `plugin.json` together for any change users should receive.
- Refer to skills as `plugin:skill` (e.g. `scale-core:report-bug`). A skill may freely use skills, agents and `bin/`
  helpers from its own plugin and its dependencies; anything from another plugin must say once per file "(from the
  `<plugin>` plugin, if installed)".
- `${CLAUDE_SKILL_DIR}` is only substituted in `SKILL.md`; reference files (`method.md`, `template.md`, ...) must name
  skills instead of using it.
- Keep `SKILL.md` files to the workflow; move long reference material into files next to them that the skill reads
  when needed.
- Descriptions decide when Claude uses a skill from plain language: keep them specific, with example phrasings.
  Skills that build, run, download, change GPU state or write files say "Use only when the user explicitly asks
  ... never on your own initiative" and run without further confirmation once asked.
- Skills act autonomously and only ask before destructive or outward-facing steps; they keep command output small.
- Content is for public SCALE users: only what's in SCALE's public docs or observable from a public release. No
  internal implementation details, unreleased or WIP features, or known-bug lists.
- Other harnesses: `.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` are the source of truth.
  `scripts/sync-manifests` generates each plugin's portable `plugin.json` (Agent Plugins format, read by Codex), its
  `gemini-extension.json`, and `.agents/plugins/marketplace.json` (Codex); `scripts/check` regenerates them and fails
  if they were stale. Don't edit the generated files by hand. Skills stay Claude Code-first; other harnesses may not
  substitute `${CLAUDE_SKILL_DIR}`/`$ARGUMENTS`, put plugin `bin/` on PATH, or support plugin dependencies.
- `scale-lsp` is an adapted copy of the plugin in spectral-compute/claude-tools; keep its `.lsp.json` command pointing
  at `bin/scale-clangd`.
- The README stays short and modest: experimental, written by Claude, not human-reviewed.
- Commits: short subject, `Co-Authored-By: Claude` trailer.
