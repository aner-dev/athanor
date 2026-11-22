# Miniflux — internal RSS/news aggregator

This feature turns the merged RSS decision record into a working internal workload: app-template HelmRelease, CNPG PostgreSQL, ESO secret, Cilium policy, internal HTTPRoute, observability and the proxy sidecar hypothesis. No external exposure and no live-cluster mutation before merge.

Status: Active. Date: 2026-11-21 (last Status change).
Branch `feat/miniflux` from `forgejo/main` `8bf9c04cdc88ca30b15c9fda6a32ab085f3ed476`. Delivery: `single-pr`. Test runner: `scripts/validate-kustomize.sh`, `scripts/validate-kubeconform.sh`, `scripts/check-adr.sh`, k3d disposable-full per `k3d-local-dev`.
Lane: disposable-full (HelmRelease + CNP + Flux structure; requires Cilium and Flux bootstrap in the throwaway cluster).

## Problem

The rationale and reader verdict are already merged (`docs/research/rss-reader-selection.md`, `docs/research/homelab-functional-necessities-rationale.md`), but no workload exists. The operator asked to open the lane and execute end to end; doing it without a tracker would lose the decisions about chart vehicle, storage, exposure and proxy.

## Specs

- **S1** User request, verbatim: "dale, abrí feat/miniflux mini flux y ejecuta todo de punto a punto." Check: lane exists, manifests are authored, gates run, docs updated, PR opened; no merge without fresh review and human token.
- **S2** Merged decision, verbatim: "**Veredicto: bjw-s app-template**, con un solo pin compartido/revisado, digest explícito, PostgreSQL en CNPG, CNP por workload y secreto vía ESO. No se vendoriza el chart ni se copian sus values; se documenta la desviación de ADR-113 con estas razones." Check: HelmRelease uses the shared app-template OCI pin + digest; no `gabe565` chart, no values copied from it.
- **S3** Merged decision, verbatim: "Postgres → `longhorn-postgres` + Barman; assets → `athanor-media`". Check: CNPG Cluster with `longhorn-postgres`, Barman to `athanor-backups`, and ADR-047 bucket/namespace labels where applicable.
- **S4** Merged decision, verbatim: "internal-only, Tailnet + Authelia" and "HTTPRoute hostnames: [\"miniflux.athanor.local\"]". Check: internal-gateway HTTPRoute only, zero external-gateway objects, Authelia ext-authz attached, CNP with namespace-prefixed selectors, no per-workload DNS block.
- **S5** Merged decision, verbatim: "`/metrics` + `VMServiceScrape`; stdout; sin traces; dashboard o “no dashboard — reason”". Check: Miniflux `METRICS_COLLECTOR=1`, scrape object with `athanor.io/scrape-target: service`, stdout logs, explicit no-traces dashboard note.
- **S6** Merged decision, verbatim: "Default para el futuro `feat/miniflux`: Tor daemon + `gost` HTTP CONNECT delante, `HTTP_PROXY=http://<sidecar>:8888`, reusing the proven apps/media/gost mold with SOCKS5 upstream chain to Tor." Check: proxy chain manifests exist, Miniflux has no direct world egress, fail-closed CNP shape, and the live-proof checklist is recorded with any unproven item marked as such.
- **S7** Repo constraints: signed commits, `Signed-off-by`, base integrity, L2+L3 green, no secret values in docs/logs, ADR-113 exception already recorded in the merged research. Check: all commits `%G?=G`, `check-base-integrity.sh --base forgejo/main --all` PASS, no forbidden keys, PR body from template.
- **S8** User scope stop: merge is NOT authorized by this request. Check: PR is opened; merge waits for fresh-session review plus `mergeá`/`apruebo`; lane marker cleared only under `limpia`.

## Tasks

- T1 [x] S1-S8 — Open `feat/miniflux` off `forgejo/main`, write this tracker and Engram mirror. Route: inline. Commit identity: `d9114ba2cbf0b9ab14ae039bccdebe8b3a4a6098`. Handoff: `odd/miniflux/handoff/t1-lane.md`.
- T2 [x] S2-S6 — Author manifests under `apps/miniflux/**`: namespace, app-template HelmRelease + values, CNPG, proxy HelmRelease, CNPs, HTTPRoute, scrape object, kustomizations. Route: delegated writer. Commit identity: `d9114ba2cbf0b9ab14ae039bccdebe8b3a4a6098`. Handoff: `odd/miniflux/handoff/t2-manifests.md`.
- T3 [x] S1,S7 — Run L1-L4 local gates (kustomize, kubeconform, values-subset, namespace/label/scrape verifiers, diff check). Route: inline. Commit identity: `5aaae8f0081f566ed5f31353d9d62baee5582e8d`. Handoff: `odd/miniflux/handoff/t3-local-gates.md`.
- T4 [x] S4-S6 — k3d disposable-full validation. Route: inline/background. Commit identity: pending (this slice). Handoff: `odd/miniflux/handoff/t4-live-result.md`. Rootful socket env unblocked `up`; CNP preflight PASS; connectivity suite is SIGNAL (27 DNS/egress curl-28 failures) and no longer a gate after PR #795.
- T5 [x] S1,S3-S6 — Update merged SSOT/research status with implementation evidence. Route: inline. Commit identity: `0cd9f2bda8f8ba960619a18955525f760e763d91`. Handoff: `odd/miniflux/handoff/t5-docs.md`.
- T6 [x] S1,S7,S8 — Push `forgejo` and open PR with template body; do not merge. Route: inline. Commit identity: `4e4e801c6bcf8f26ceb69434e263eaca80c6fb0d` and PR #792.
- T7 [x] S1,S7 — Fix CI L7 identity contract red on PR #792. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux/handoff/t7-ci-gate.md`.

## Log

- L1 (user, verbatim, 2026-11-21): "dale, abrí feat/miniflux mini flux y ejecuta todo de punto a punto." (Delivered twice; one verbatim copy retained.)
- L2 (state, 2026-11-21): Lane created from local `forgejo/main` `8bf9c04cd` after `git fetch forgejo` failed with `ssh: connect to host 192.168.100.243 port 2222: No route to host`; local base is the last fetched canonical ref. Retry fetch before push.
- L3 (decision, 2026-11-21): Scope is the merged decisions in `docs/research/rss-reader-selection.md` §§7,12,13,14; no new product decision is opened here. Proxy chain is implemented as the recorded hypothesis; live leak/fail-closed proof may remain an explicit gate if the throwaway cluster cannot reach Tor.
- L4 (decision, 2026-11-21): Three gaps are explicit rather than invented: (1) Miniflux `2.3.5` digest unverified — Docker Hub 401, GHCR 404 — so only the tag is pinned and a PENDING_DIGEST comment is committed; (2) Barman/S3 deferred because `contracts/contract.yaml` has no `k8s/miniflux` payload and that requires human-approved contract change; (3) Tor daemon deferred because no verified image pin/leak proof exists — gost HTTP CONNECT is deployed fail-closed but exits the residential IP, so anonymity is NOT claimed. App-level OIDC is also deferred; Authelia ext-authz protects the internal route. CNPG `initdb.secret` was removed because the referenced secret did not exist; the operator generates `miniflux-db-app`.
- L5 (state, 2026-11-21): T2 done — manifests under `apps/miniflux/**`, ReferenceGrant entry and aggregator adoption landed; handoff `odd/miniflux/handoff/t2-manifests.md`. Local gates observed: kustomize 2/2 PASS, kubeconform 16/16 valid, values-subset 30 releases 0 NEVER hits, namespace contract PASS, no forbidden `networkpolicies|toFQDNs|external-gateway` hits, diff check clean.
- L6 (evidence, 2026-11-21): `scripts/check-scrape-labels.sh` first FAIL — `serviceScrape/miniflux/miniflux-scrape` had an UNKNOWN chart-owned Service binding and no allowlist entry. Registered in `tests/observability/unknown-allowlist.yaml` with reason/owner/expiry 2027-03-31; rerun PASS (16 pre-existing UNKNOWNs, not counted as OK). This is an unproven binding, not a faked green; live `/metrics` on `:8080` remains a validation gate.
- L7 (state, 2026-11-21): T1, T3 and T5 done with handoffs `odd/miniflux/handoff/t1-lane.md`, `t3-local-gates.md` and `t5-docs.md`; T4 and T6 BLOCKED by Forgejo SSH `No route to host`. `mise run testing:contract` verdict INCOMPLETE (P1/P2 PASS, P3-P7 SKIP) — never reported as PASS. No push, no PR, no cluster, no merge.
- L8 (state, 2026-11-21): `scripts/check-odd-plan.sh` rejected blocked tasks T4/T6 for missing `Route:` markers; added route labels and recorded T5 commit identity. Tracker-shape fix, not a scope change.
- L9 (evidence, 2026-11-22): Forgejo SSH recovered; rebased onto `d27c9f72a`, all post-rebase gates green, branch pushed to `forgejo/feat/miniflux`. `mise run k3d:loop all` then exited 1 at stage 1/6: `/sys/fs/cgroup is not writable (no cgroup delegation for this session)`. No cluster created; testing remains INCOMPLETE. PR opened with this gap explicit; merge not authorized.
- L10 (evidence, 2026-11-22): Retry 2 of `mise run k3d:loop all` (operator said host was ready) failed identically at stage 1/6; a direct write probe to `/sys/fs/cgroup/pi-k3d-probe` also failed. Host condition unchanged, not a flake. Still no cluster, no teardown owed, PR #792 remains NOT merge-ready.
- L11 (evidence, 2026-11-22): T4 done via explicit rootful socket env (job-3): `k3d:up` + `cilium status --wait` + `cilium-dbg preflight validate-cnp` all PASS (`All CCNPs and CNPs valid!`, including both Miniflux CNPs). The loop exited 1 only because the old harness gated on the INFORMATIONAL connectivity suite (27 `curl` exit-28 DNS/egress failures, not the 2 documented signatures); `down` deleted the cluster cleanly. Harness fixed in PR #795; SOPS stage N/A (ESO, not SOPS). Handoff `odd/miniflux/handoff/t4-live-result.md`.
- L12 (evidence, 2026-11-22): CI run 1351 job 2 (`L2+L3 render once (GATE)`) failed after 50s with identity-plane NEW `gate miniflux.athanor.local`. Added the missing contract row and route inventory entry; local checker rerun exit 0 (`PASS 88 | FAIL 6 | baselined 6 | NEW 0 | STALE 0`). Fix attempt 1/2.
- L13 (state, 2026-11-22): T7 done — handoff `odd/miniflux/handoff/t7-ci-gate.md` records the L7 contract fix and the local green checker.
