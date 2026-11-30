# Interview preparation stack

Curated, English-language explanation notes for DevOps/SRE/Platform interviews.
Each file is one topic, written to be **spoken**, not read: short, concrete,
evidence-backed. The goal is progressive rationale — revisit and sharpen after
each real conversation (log the date and what landed).

## Discipline

1. **Property first, tool second.** Say what the system guarantees, then which
   tool enforces it. "Schema conformance before merge" before "kubeconform".
2. **One sentence per layer.** If a layer needs three sentences, it is two layers.
3. **Name the tradeoff.** Seniors state what they accepted, not just what they built.
4. **Never claim what the repo does not do.** Say "in CI" vs "post-merge" explicitly.
5. **Ratchet > absolute green.** On a repo with debt, gates mean zero NEW failures
   against a recorded baseline — say that; it is a maturity signal.

## Index

| File | Topic | Status |
| ---- | ----- | ------ |
| [ci-interview-explanation.md](ci-interview-explanation.md) | Homelab CI pipeline: layers, authority vs signal, provider-agnostic design | v1 2026-11-30 |
| _(more `interview-*.md` land here as topics are prepared)_ | GitOps, Cilium zero-trust, observability, secrets, incident response | pending |

## Revision log

| Date | File | What landed |
| ---- | ---- | ----------- |
| 2026-11-30 | ci-interview-explanation.md | First version from PR-gate analysis (19 jobs, 4 layers + L0.5 contract) |
