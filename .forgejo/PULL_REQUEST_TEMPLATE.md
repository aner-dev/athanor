# What

- Change:
- Scope:

| File | Change |
| ---- | ------ |
|      |        |

# Why

- Reason:
- Linked task: `odd/tasks/<name>.md` or `n/a` (optional — no `Closes #N` gate)

# L1-L4 evidence

Paste results (scoped-gate doctrine — zero NEW failures vs baseline required; the
baseline is green since the known-red closure, so a changed scope must be absolutely
green):

- `scripts/validate-kustomize.sh`:
- `scripts/validate-kubeconform.sh`:
- `scripts/check-adr.sh` (only when `docs/adr/**` changed, otherwise `n/a`):

# Flux impact

- What reconciles on merge:
- No L6 in CI (no `flux diff`, no kubeconfig, no cluster access in checks).

# Fresh-review checklist

- [ ] Diff read in a fresh session (not the implementation session).
- [ ] Scope matches the linked task (no unrelated changes).
- [ ] No secret values printed (names only).
- [ ] Every commit GPG-signed with `Signed-off-by` (`git log --show-signature <base>...HEAD` all `G`).

# Merge notes

- **Auto-merge is armed per PR by the operator**: once armed, this PR merges itself when the checks go green and the branch is deleted. Scope, tracker state and evidence must be final in the commits you push — a later push recreates the branch and moves this PR's `head.sha`. A green PR that was never armed stays open, so check the PR state rather than inferring the merge.
- PR title is the merge subject → Conventional Commits (with `--no-ff` the PR title becomes the merge subject, so the enforceable rule is on the title).
- Landing style is a merge commit `--no-ff` per `docs/conventions/update-strategy.md` rule 4; squash only for trivial single-commit PRs, never the default and never assumed.
- Branch slug matches scope; no `Co-Authored-By`; every commit `Signed-off-by` + GPG-signed.
- In CLI, fill this full template and pass via `gt pr create --body-file <file>` (short `-b` loses the template; the web UI autocompletes it only from `main`).
