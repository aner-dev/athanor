---
name: gentle-shell-update-tracker
description: "Trigger: gentle-shell update, check gentle-shell releases, upgrade gentle-shell. Fetch latest gentle-shell release, diff against installed version, explain relevant changes for homelab workflow."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use this skill when the user asks to check, track, or apply gentle-shell updates. The skill fetches the latest release from the gentle-shell GitHub repository, compares it with the version installed in `$GENTLE_SHELL_PREFIX/versions/` (or `gentle-shell --version`), and produces a didactic diff explaining what changes affect the homelab workflow and what can be ignored.

Do not use for: other tool updates, generic release tracking, or one-off version checks.

## Hard Rules

- **Detect current version**: read from gentle-shell installation (`$GENTLE_SHELL_PREFIX/versions/` or `gentle-shell --version`), fallback to `mise.toml` if pinned there.
- Fetch releases from `https://github.com/gentle-shell/gentle-shell/releases` via `gh` CLI.
- Compare versions semantically; only proceed if remote > local.
- Filter changes through the **Relevance Criteria** (Decision Gates) — do not dump full changelog.
- Output must be actionable: "update gentle-shell to X.Y.Z because [reason]" or "skip — only noise changes".
- Never modify installation or `mise.toml` automatically; present the diff and let the user decide.
- Use `gh` CLI for GitHub API calls (authenticated via user's `gh` config).

## Decision Gates

| Change Type | Action |
|-------------|--------|
| ODD / orchestration logic changes (`orchestrator-*.md`, delegation triggers, task routing) | **Include** — changes how you work |
| Skill system / registry changes (`skill-registry`, `skill-creator`, triggers, frontmatter) | **Include** — you use project skills heavily |
| Subagent delegation changes (`orchestrator-delegation`, `subagent_*` tools, context passing) | **Include** — you rely on delegation |
| Memory / Engram changes (`orchestrator-memory`, `mem_*` tools) | **Flag** — if you use memory |
| RDD / review changes (`gentle_review`, `rdd-defect-workflow`, consent flows) | **Flag** — if RDD enabled |
| TUI / keybindings / prompt templates | **Flag** — only if you use TUI |
| SDK / extension API breaking changes | **Flag** — only if you write extensions |
| Dependency bumps, internal refactors, CI, docs, providers you don't use | **Exclude** — noise |

## Execution Steps

1. **Read local version**: 
   - Primary: `$GENTLE_SHELL_PREFIX/versions/` → latest directory name (e.g., `4.3.0-1.2.0`)
   - Fallback: `gentle-shell --version` or `mise.toml` if pinned
2. **Fetch latest release**: `mise run gh:agent -- release list -R gentle-shell/gentle-shell --limit 1 --json tagName,body,publishedAt` (never bare `gh`: the bare binary reads the OS keyring and costs one KeePassXC Allow per command; the harness materialises C1a from OpenBao with the 6h session child, zero pop-ups)
3. **Compare**: if `latest_tag <= local_version`, output "Already up to date" and stop.
4. **Fetch changelog/diff**: `mise run gh:agent -- api repos/gentle-shell/gentle-shell/compare/{local_version}...{latest_tag} --jq '.files[].filename'` + release body.
5. **Filter by relevance**: apply Decision Gates table to each changed file / changelog entry.
6. **Produce didactic summary**:
   - Version bump: `X.Y.Z → A.B.C`
   - Relevant changes (bulleted, with "why this matters to your workflow")
   - Noise skipped (one line summary)
   - Recommendation: "Update gentle-shell to A.B.C" or "Defer"
7. **Optional**: if user confirms, show the exact update command (e.g., `curl -fsSL https://get.gentle-shell.dev | bash` or your preferred method).

## Output Contract

Return a single markdown block with:

```markdown
## gentle-shell Update Check

**Current**: `vX.Y.Z` (from $GENTLE_SHELL_PREFIX/versions/)
**Latest**:  `vA.B.C` (released YYYY-MM-DD)

### Relevant Changes
- **file/area**: what changed → why it matters to your workflow
- ...

### Skipped (Noise)
- N dependency bumps, M internal refactors, K docs fixes

### Recommendation
Update gentle-shell to `vA.B.C` because [reason] / Defer — no workflow impact.
```

If up to date: just say "Already on latest (vX.Y.Z)".

## References

- `docs/conventions/tooling-mise.md` — your tooling conventions (read before filtering)
- `mise.toml` — source of truth for pinned tool versions (mise, node, pnpm, rust, go, etc.)
- `$GENTLE_SHELL_PREFIX/versions/` — source of truth for gentle-shell version
- `assets/current-version.txt` — optional cache to avoid re-fetching