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

# Merge notes

- Squash message follows Conventional Commits; branch slug SHOULD match scope; no `Co-Authored-By`.
- In CLI, fill this full template and pass via `tea pr create --description-file <file>` (short `-d` loses the template; the web UI autocompletes it only from `main`).
