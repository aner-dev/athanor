# Update Strategy (Flux-Managed Workloads)

Every version bump in this repo moves a **tested pair**, never a lone component. Git is the rollback mechanism; no manual `kubectl set image`, no click-ops, no floating tags.

## The rule

1. **Pin everything, bump as pairs.** Workload version (e.g. Headscale `spec.version`) and its controller chart (e.g. operator `0.5.1` via OCIRepository tag) move together — upstream ships and tests them as a pair, and splitting the pair splits the test coverage. Same for tooling: exact pins in `mise.toml` + enforced `mise.lock` (see `tooling-mise.md`).
2. **Read the upstream release notes first.** Config-key renames and breaking defaults fail at boot, not at build (schemaless passthrough). The notes are part of the change, not optional reading.
3. **One concern per commit, conventional message, no push-by-hand.** Delivery follows the PR flow; `main` only via PR.
4. **Rebase private, merge shared.** Unpushed branch, small stack, pre-review → rebase onto `main` freely so the branch arrives rebased and linear; PRs land with a merge commit (`--no-ff`). Squash only for trivial single-commit PRs (one real commit + fixups), never the default for curated multi-commit branches. Long-lived branch (>~5 commits or >~2 days of life while `main` moves) → merge `main` in (additive, conflicts resolved once), do NOT rebase. Pre-rewrite check (mandatory): `git rev-parse @{u}` must FAIL (no upstream = private) and force-push needs explicit per-case user authorization. Never rebase `main`; never force-push `main`. Post-rewrite check: `git diff <pre-rewrite-tree-SHA> HEAD --stat` must be empty (or only the intentional change) — rewriting changes narrative, never content. Dirty tree: commit or stash before either operation. The PR gate enforces the ancestry half of this rule (`base-integrity` job, ADR-087) and `scripts/check-base-integrity.sh --base forgejo/main --stale` prints the same staleness and file-overlap numbers locally before you choose rebase or merge.
5. **Rollback = previous commit + Flux reconcile.** No separate rollback procedure exists because git history plus declarative reconcile already is one. PVCs use `Retain` so data survives workload deletion during rollback windows.
6. **Never bump alone.** Operator without workload, workload without operator, chart without CRDs (`CreateReplace` policy keeps them in lockstep) — each of these is a known-bad state. If a bump cannot move its pair (e.g. upstream hasn't released the match), the bump waits.

### Agent-side reality: the force-push half of rule 4 is not executable

The runtime safety guard blocks `git push --force*` even when the human explicitly
authorized the rewrite in the session, so a feature branch that must be rewritten
cannot be — and the sanctioned answer is not another spelling or another tool, which is
forbidden. The path that works: push the same history to a **new** branch name and open
the PR from it; the superseded ref stays behind and deleting it stays human (deleting
refs is human-owned). Precedent: `odd/tasks/ccnp-dns-clusterip-lane.md` L16 — a
`--force-with-lease` rewrite was authorized, the guard blocked it, the same history went
to a new branch, and the old ref was left for the human.

## What this does NOT cover

- Local tool versions (`mise.toml`) follow `tooling-mise.md` (exact pin default, `latest`/partial only with justification).
- Vendored upstream values are retired per ADR-065 — reference upstream links in comments, never snapshots.
- Backup/restore drills are per-workload decisions (see workload ADRs), not part of version bumps.

## References

- ADR-009 (prefer OCI registries), ADR-015 (explicit pinning), ADR-065 (retire vendored values)
- Skill `helmrelease-baseline` (envelope: repo-pinned sources, explicit CRD policy)
- `docs/conventions/tooling-mise.md` (lockfile discipline)
