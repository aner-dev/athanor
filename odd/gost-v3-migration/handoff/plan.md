# Handoff envelope — feat/gost-v3 (2026-11-22)

This envelope records T1-T4, T5, T6 and T7 of the v2 → v3 gost migration: design doc, branch-only image pin, stale-claim corrections, offline validation, a durable offline regression contract and runtime evidence in L9/L10. No live cluster, host/VPS change, consumer edit or secret value was touched. The disposable k3d cluster was created and deleted by this work; live rollout remains human-gated.

| Task | Specs | Result | Evidence |
|---|---|---|---|
| T1 | S1, S3 | done | `docs/research/gost-v3-migration.md` leads with the branch-only verdict, corrects the CLI claim (`-L` kept, YAML optional), records both exact pins and issue #919, enumerates the byte-for-byte S5 interface, rollout/rollback gates, unverified runtime items and item 3/5 risk notes |
| T2 | S2, S4 | done | `apps/media/gost/base/helm-release.yaml:39-41` now pins `docker.io/gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`; args, Service, probes, resources, securityContext, labels/name overrides and CNP untouched |
| T3 | S3 | done | Stale "`-L/-F` → YAML/service" claim corrected in `docs/research/proxy-engine-map.md` (engine row, version-succession section, backlog) and `odd/tasks/gost-egress-proxy.md` (S4, T4, L7); v2 maintenance-mode / v3 active preserved |
| T4 | S2, S5 | done | Five offline checks exited 0; exact commands and observed output are in L5 of `odd/tasks/gost-v3-migration.md`. No apply, no consumer edit, no live claim |
| T6 | S2, S3, S4 | done | `tests/fixtures/gost-v3/helm-release.expected.yaml` is an exact copy of the post-migration HelmRelease; `tests/gost-v3-contract.sh` diffs it against the live manifest and asserts the CNP selectors/ports/world egress, all five `http://gost.media.svc.cluster.local:8888` consumers and the absence of narrow stale YAML-for-`-L` claims in the corrected docs. No git history read; 37/37 assertions pass. Exact commands and exit codes in L6 |
| T7 | S6 | done | Disposable lane `feat-gost-v3`: v3 image by digest, uid 568, read-only rootfs, direct/HTTP-CONNECT/SOCKS5 all 200 against in-cluster echo, CNP preflight green after restore; DNS/CNP caveats in L9; cluster torn down in L10 |
| T5 | S4 | done | Closed by user decision "Cerrar con L9": static verifier review found no regression; helper ran 0 probes (linked-worktree limitation); parent runtime evidence accepted; rollout still human-gated; L11 |

## Validation observed

- `kubectl kustomize apps/media/gost/base` → exit 0; rendered exactly a CiliumNetworkPolicy and a HelmRelease, with the v3 repository/tag/digest and the unchanged listener, port, probe, Nano, uid-568 and CNP shape.
- `scripts/validate-kustomize.sh apps/media/gost/base` → exit 0; `PASS: 2 | FAIL: 0 | SKIP (empty): 0`.
- `scripts/validate-kubeconform.sh apps/media/gost/base` → exit 0; `Valid: 3, Invalid: 0, Errors: 0, Skipped: 0` and `PASS: 2 overlays | SKIP (build): 0 | SKIP (empty): 0`.
- `scripts/check-doc-links.sh docs/research/gost-v3-migration.md docs/research/proxy-engine-map.md odd/tasks/gost-egress-proxy.md odd/tasks/gost-v3-migration.md odd/gost-v3-migration/handoff/plan.md` → exit 0; 5 files scanned, 0 findings, 0 NEW, 0 stale. An earlier run before this envelope existed reported its own missing path; the rerun with the envelope present is the observed result.
- `scripts/check-odd-plan.sh odd/tasks/gost-v3-migration.md` → exit 0; `PASS odd/tasks/gost-v3-migration.md`, `PASS 1 | FAIL 0`.
- T6 (post-edit rerun, exact commands and exit codes in L6): `bash tests/gost-v3-contract.sh` → exit 0, `gost-v3 contract: 37 assertions, 0 FAIL`; `shellcheck tests/gost-v3-contract.sh` → exit 0, no findings; `scripts/check-odd-plan.sh odd/tasks/gost-v3-migration.md` → exit 0; the scoped `scripts/check-doc-links.sh ...` rerun over the same five docs → exit 0, 0 findings, 0 NEW, 0 stale. T6 pins static shape only; it is not runtime evidence.

## What this envelope does not prove

- Runtime behavior was measured on the disposable lane (L9/L10): uid 568, read-only rootfs, HTTP CONNECT 200 and SOCKS5 200 against an in-cluster echo, CNP preflight green after restore. World egress, Tor chaining and live rollout remain unproven.
- The issue #919 bad-CA-bundle failure mode is mitigated by the exact digest choice, not by an image inspection in this slice.
- T5 is closed with the recorded fallback: the independent helper could not run probes in a linked worktree, so parent runtime evidence and the static verifier review were accepted by the operator. T6 remains a static, offline regression contract over checked-in files; neither authorizes live apply or reconcile.

## Continuation

T5 is closed; a separate human-authorized rollout slice may reconcile the branch and observe the five consumers; rollback is the three-field revert to the v2 pin recorded in the research doc.
