# T6 handoff — independent verifier and validation scope

## Independent verifier

Re-verification after `c15fc16f` returned **PASS** for risk items 1 and 3:
- B1 resolved: hardlink-only audio-byte writer with fail-closed collision/count/byte checks, rollback of only this run's links, no source deletion; source SHA unchanged after success and every rejection.
- B2 resolved: importer is sole writer of audio bytes; ABS keeps its pre-existing sidecar/progress/cover-cache RW, matching `apps/media/audiobookshelf/base/helm-release.yaml`. The importer sidecar is `.free-audiobook-import.json`, not ABS's `metadata.json`. No new PVC/namespace or manifest in this slice.
- Provenance resolved and hardened: `source_sha256` and `captured_at` are required and validated in both CLIs before any destination is created; Oxford-comma and initialed narrators parse correctly.
- Tests: independent probes P1–P5 PASS; the AST-based no-socket probe is now a durable test in `tests/scripts/test-free-audiobook-provenance-flow.py`.

## Durable regression

Added `tests/scripts/test-free-audiobook-provenance-flow.py` from the verifier's probe. Parent run: 10 + 12 + 1 tests GREEN at T6; after the fix round the suites are 12 + 16 + 2 tests GREEN, all rc 0.

## k3d scope

**Not run — no applicable objects.** This slice adds docs, two stdlib CLIs, two mise wrappers and tests; it adds no Kubernetes manifest, CNP, Flux structure or SOPS material. Per the k3d-local-dev decision gate the lane is **L2-L3 local**, not disposable-full. The gost/`toEndpoints` egress proof for the single Internet Archive FQDN remains a deploy-lane item, not a blocker for this code slice. The feature-doc T6 checkbox is scoped to the independent verifier only.

## Human gate

G4 row remains **not ticked**. The operator must accept the named artefact and the Ginzberg substitute for the S5 Scholem target before any CNP, `toFQDNs` rule or workload change is derived.
