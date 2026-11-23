# miniflux-gost-v3 — migrate the Miniflux feed proxy to the active gost v3 engine

Objective: replace the unmaintained `ginuerzh/gost:2.12.0` sidecar release in `apps/miniflux/` with the already-vetted v3 image pin, preserving the HTTP CONNECT interface, CNP perimeter and OIDC proxy bypass. No cluster-wide change, no Tor, no consumer edit.

Status: Active. Date: 2026-11-23 (created).
Branch `chore/miniflux-gost-v3` from `forgejo/main` (`b57715163`). Delivery: image pin bump, durable contract assertion, doc corrections, offline gates, independent verification and disposable runtime proof. Test runner: `tests/gost-v3-contract.sh`, kustomize/kubeconform, scoped doc-links, `check-odd-plan`.
Lane: instant (app-manifest pin change only; no CNP, Flux structure or network policy change).

## Problem

`miniflux-gost` is the only remaining `ginuerzh/gost:2.12.0` workload after the media proxy moved to v3. The v2 project is maintenance-mode; v3 is the active successor and keeps the `-L` CLI used here. The remaining v2 pin is dependency debt, not a design choice, but it is a live pinned dependency on a feed path with an OIDC bypass contract, so the bump needs its own gate.

## Specs

- **S1** User question, verbatim: `"no entiendo, porque usar ginuerzh si es el que no esta mantenido y es viejo? no deberiamos si o si swtichear a gogost/gost?"` The answer recorded in this tracker is that v3 is the correct destination; keeping v2 was lane scope, not architecture.
- **S2** User authorization, verbatim: `"te autorizo, abri esa lane nueva y crea el ODD y ejecutalo, migremos"`. Authorized scope is this lane through a review-ready PR; live rollout happens only after merge by Flux reconciliation and the operator's merge token.
- **S3** Change only the image repository, tag and digest in `apps/miniflux/base/helm-release-gost.yaml` to `docker.io/gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`. Preserve byte-for-byte: `-L http://:8888`, Service `8888/TCP`, TCP probes, Nano resources, uid/gid 568, read-only rootfs, labels `app.kubernetes.io/name=miniflux-gost`, CNP rules and Miniflux's `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` values.
- **S4** Add one durable offline assertion for the Miniflux pin without deleting or weakening the existing 45 media-proxy assertions. No git-history reads, no cluster reads and no secret access in the contract.
- **S5** Run offline gates (kustomize, kubeconform, doc-links, ODD plan, contract), an independent verifier under `Risk: item 5 (pinned dependency)`, and a disposable runtime proof that v3 accepts the single HTTP listener and forwards CONNECT. No live cluster mutation before merge.
- **S6** Correct stale operator-facing statements that call `miniflux-gost` v2 in the human guide and app README. Keep historical research/TIL text marked as historical where it describes the old pin. No cluster-wide selector, Tor chain or anonymity claim.

## Tasks

- T1 [x] S1,S3,S4 — Write the RED contract assertion for the Miniflux v3 pin, observe it fail, then patch the HelmRelease and stale docs. Route: inline. Evidence: L5, handoff.
- T2 [x] S4,S5 — Run offline gates and record exact outputs. Route: inline. Evidence: L6, handoff.
- T3 [x] S5 — Independent verification with `Risk: item 5`; NO-GO blockers fixed inline and recheck GO. Route: delegated verifier. Evidence: L7, handoff.
- T4 [x] S5 — Runtime proof of the single listener and CONNECT forwarding with the pinned image. k3d instant was unavailable on this host (no delegated cgroup controllers); disposable rootless podman container substituted and removed after evidence. Route: disposable container, recorded limitation. Evidence: L8, handoff.
- T5 [ ] S2,S6 — Commit reviewable work units, run base integrity, push and open the PR. Route: inline. Live rollout and merge remain human-token gated.

## Log

- L1 (user, verbatim, 2026-11-23): `"no entiendo, porque usar ginuerzh si es el que no esta mantenido y es viejo? no deberiamos si o si swtichear a gogost/gost?"`
- L2 (user, verbatim, 2026-11-23): `"te autorizo, abri esa lane nueva y crea el ODD y ejecutalo, migremos"`
- L3 (evidence, 2026-11-23): `forgejo/main` at `b57715163` has two gost deployments: `media/gost` on `gogost/gost:3.3.3@sha256:f266f957…` with HTTP `:8888` + SOCKS5 `:1080`, and `miniflux/miniflux-gost` on `ginuerzh/gost:2.12.0@sha256:d4506de…` with HTTP `:8888` only. Live pods were 1/1 Running. Miniflux env has `HTTP_PROXY`/`HTTPS_PROXY=http://miniflux-gost:8888` and `NO_PROXY=auth.athanor.local,10.43.250.10,localhost,127.0.0.1`.
- L4 (decision, 2026-11-23): v2 remains only because the earlier v3 migration slice was scoped to the shared media proxy. The interface here is a subset of the already-proven media listeners, so migration is an image-pin change with rollback to the v2 digest. The risk is supply-chain/pinned dependency, not a contract rewrite.
- L5 (RED → GREEN, 2026-11-23): after adding eight sidecar assertions and before the manifest edit, `bash tests/gost-v3-contract.sh` → `53 assertions, 3 FAIL` (`miniflux-gost v3 repository/tag/digest`). `apps/miniflux/base/helm-release-gost.yaml:34-36` now has the exact v3 pin; all other lines are byte-identical to base `b57715163`. After hardening four env checks and two v2-absence checks, the contract is `57 assertions, 0 FAIL`. Stale v2 wording in `docs/guides/gost-egress-proxy-human-guide.md` and `apps/miniflux/base/README.md` was corrected. Handoff: `odd/miniflux-gost-v3/handoff/plan.md` (T1).
- L6 (offline evidence, 2026-11-23): all exit 0 — `kubectl kustomize apps/miniflux/base`; `scripts/validate-kustomize.sh apps/miniflux/base` (`PASS 1 | FAIL 0 | SKIP 0`); `scripts/validate-kubeconform.sh apps/miniflux/base` (`10 resources ... Valid: 10, Invalid: 0, Errors: 0, Skipped: 0`, `PASS 1 overlays`); `scripts/check-doc-links.sh` on guide/README/tracker (`3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`); `scripts/check-odd-plan.sh` (`PASS 1 | FAIL 0`); `shellcheck tests/gost-v3-contract.sh`; `git diff --check`. Handoff: `odd/miniflux-gost-v3/handoff/plan.md` (T2).
- L7 (independent verification, 2026-11-23): `gentle-ai-verify` with `Risk: item 5 (pinned dependency)` first returned NO-GO for a false-green OIDC bypass assertion and one comment drift. Both were fixed: four separate `assert_env_value` checks plus v2-absence assertions in `tests/gost-v3-contract.sh`, and the HelmRelease comment restored byte-identical to base. Recheck verdict **GO**: real worktree `57 assertions, 0 FAIL`, mutation of uppercase `NO_PROXY` alone → `57 assertions, 1 FAIL`, kustomize 10 objects with both env bypass values unchanged, doc-links 0 findings, diff-check clean. Handoff: `odd/miniflux-gost-v3/handoff/plan.md` (T3).
- L8 (runtime evidence + lane limitation, 2026-11-23): `mise run k3d:instant up` created the network/nodes but the server exited before readiness and k3d rolled back cleanly; `user.slice/user-1000.slice/user@1000.service/cgroup.controllers` is absent, so bare-k3s cannot start in this host lane. Equivalent disposable proof used `podman run --rm --network=host docker.io/gogost/gost@sha256:f266f957… -L http://:18888`: log `listening on [::]:18888/tcp`, CONNECTs to `api.lidarr.audio:443` and `api2.chaptarr.com:443`, both HTTP 200, with matching `<->` log lines. The container was removed; no live cluster, CNP or secret was touched. Handoff: `odd/miniflux-gost-v3/handoff/plan.md` (T4).
- L9 (commit evidence, 2026-11-23): tracker opened in `067bd74b`; work unit landed in `e97f2ea5`. `forgejo/main` advanced to `1ee8f8f2b` during the lane; because the branch was still private (no upstream), a signed merge commit `2a705677` refreshed the base without rewriting. Post-merge scoped rechecks remain green: contract 57/0, doc-links 0 findings, check-odd-plan PASS. T5 (push/PR) is the remaining step; live rollout stays human-token gated.
