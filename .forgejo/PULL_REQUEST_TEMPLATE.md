# What

- Change:
- Scope:

# Why

- Reason:

# L1-L4 evidence

Paste results (scoped-gate doctrine — absolute green not required on known-red base, zero NEW failures vs baseline required):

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
