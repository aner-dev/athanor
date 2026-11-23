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

- T1 [ ] S1,S3,S4 — Write the RED contract assertion for the Miniflux v3 pin, observe it fail, then patch the HelmRelease and stale docs. Route: inline.
- T2 [ ] S4,S5 — Run offline gates and record exact outputs. Route: inline.
- T3 [ ] S5 — Independent verification with `Risk: item 5`; no rollout authorization. Route: delegated verifier.
- T4 [ ] S5 — Disposable `instant` k3d runtime proof of the single listener and CONNECT forwarding with the pinned image. Route: `k3d-local-dev`.
- T5 [ ] S2,S6 — Commit reviewable work units, run base integrity, push and open the PR. Route: inline. Live rollout and merge remain human-token gated.

## Log

- L1 (user, verbatim, 2026-11-23): `"no entiendo, porque usar ginuerzh si es el que no esta mantenido y es viejo? no deberiamos si o si swtichear a gogost/gost?"`
- L2 (user, verbatim, 2026-11-23): `"te autorizo, abri esa lane nueva y crea el ODD y ejecutalo, migremos"`
- L3 (evidence, 2026-11-23): `forgejo/main` at `b57715163` has two gost deployments: `media/gost` on `gogost/gost:3.3.3@sha256:f266f957…` with HTTP `:8888` + SOCKS5 `:1080`, and `miniflux/miniflux-gost` on `ginuerzh/gost:2.12.0@sha256:d4506de…` with HTTP `:8888` only. Live pods were 1/1 Running. Miniflux env has `HTTP_PROXY`/`HTTPS_PROXY=http://miniflux-gost:8888` and `NO_PROXY=auth.athanor.local,10.43.250.10,localhost,127.0.0.1`.
- L4 (decision, 2026-11-23): v2 remains only because the earlier v3 migration slice was scoped to the shared media proxy. The interface here is a subset of the already-proven media listeners, so migration is an image-pin change with rollback to the v2 digest. The risk is supply-chain/pinned dependency, not a contract rewrite.
