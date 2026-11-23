# gost-proxy-human-guide — operator guide for the media forward proxy and its integrations

Objective: close the missing operator-facing guide for the GOST proxy work, after proving what actually landed in `forgejo/main` and what remains open. No manifests, no cluster mutation, no new proxy deployment.

Status: Active. Date: 2026-11-23 (created).
Branch `docs/gost-proxy-human-guide` from `forgejo/main` (`0891f0a2a`). Delivery: one human guide under `docs/guides/` plus its index entry. Test runner: `scripts/check-doc-links.sh`, `scripts/check-odd-plan.sh`.
Lane: L2-L3 local

## Problem

The proxy work spans several lanes (arr forward proxy, gost v3 migration, Miniflux sidecar, Tor design) and several sessions that the operator lost. Code and Engram show the core landed, but there is no single human guide explaining the running setup, the stable interface, the remaining gates, or why cluster-wide/Tor are not part of it. This slice writes that guide from committed evidence and answers whether to continue.

## Specs

- **S1** User report, verbatim: `"Tenía una implementación de proxies, Gost específicamente, siendo implementada en el Home Lab. Y MiniFlux Session me estaba hablando sobre eso, pero no sé si esa fue terminada e integrada óptimamente o si todavía queda ejecuciones, ya que perdí las Gentle Shell Session que las estaban haciendo."`
- **S2** User request, verbatim: `"Puedes verificar eso viendo la documentación y engram y el código. Y decime si debemos continuar con ese setup y por qué."` The answer must state a clear continue/stop verdict with reasons and name the remaining executions.
- **S3** User decision, verbatim: `"Incluso ya debería haber una human guide de todo el proxy setup y esa integración. Si no existe esa documentación es claramente una deuda que tenés que ejecutar en esta sesión."` No guide exists in `docs/guides/`, so authoring it is mandatory in this session.
- **S4** The guide must be operator-facing and must distinguish: (a) `apps/media/gost`, media-only, now pinned to `gogost/gost:3.3.3@sha256:f266f957…` on `forgejo/main` after PR #822; (b) the separate `miniflux-gost` v2 sidecar in `apps/miniflux/`; (c) cluster-wide proxy and Tor chaining, which are designs/gates, not deployed facts. It must include the stable consumer interface, the CNP perimeter, the verification recipe, rollback, and the honest residual gates.
- **S5** No runtime claim without evidence: v3 forwarding was proven in disposable k3d, not in production; world egress, Tor, leak-proof and live rollout remain unproven. No `kubectl` mutation, k3d cluster, host/VPS change, consumer edit or secret access in this slice.
- **S6** Scope is documentation only: `docs/guides/gost-egress-proxy-human-guide.md` and its `docs/guides/README.md` rows, plus this tracker. Existing research/TIL files stay as-is; no manifest, ADR or API change.

## Tasks

- T1 [x] S1,S2 — Audit documentation, Engram and code; produce the verdict and the list of remaining executions. Route: inline. Commit `5da3d784`; evidence L2-L4, handoff.
- T2 [x] S3,S4,S5 — Author `docs/guides/gost-egress-proxy-human-guide.md` with quick path, architecture table, consumers, verification, rollback, gates, and index the guide in `docs/guides/README.md`. Route: inline. Commit `5da3d784`; evidence L5, handoff.
- T3 [x] S5,S6 — Run scoped checks (`check-doc-links`, `check-odd-plan`, structural assertions), record handoff, and commit the documentation work unit. Route: inline. Commit `5da3d784`; evidence L6, handoff.

## Log

- L1 (user, verbatim, 2026-11-23): `"Tenía una implementación de proxies, Gost específicamente, siendo implementada en el Home Lab. Y MiniFlux Session me estaba hablando sobre eso, pero no sé si esa fue terminada e integrada óptimamente o si todavía queda ejecuciones, ya que perdí las Gentle Shell Session que las estaban haciendo. Puedes verificar eso viendo la documentación y engram y el código. Y decime si debemos continuar con ese setup y por qué. Incluso ya debería haber una human guide de todo el proxy setup y esa integración. Si no existe esa documentación es claramente una deuda que tenés que ejecutar en esta sesión."`
- L2 (evidence, 2026-11-23): Engram records the arr-forward-proxy plane merged into `forgejo/main` (#541, #546, #556, #558, #562), the media-only scope decision (`odd/tasks/gost-egress-proxy.md`, PR #821), the v3 image/digest slice (#822, `21332f764`), disposable k3d proof (uid 568, ROFS, direct/CONNECT/SOCKS5 200) and the honest post-merge gap: live rollout and the five consumers not yet observed after merge. Miniflux has a separate `miniflux-gost` v2 sidecar; its SSO proxy-bypass fix branch was not merged at base `0891f0a2a`.
- L3 (evidence, 2026-11-23): `forgejo/main:apps/media/gost/base/helm-release.yaml:39-50` pins `docker.io/gogost/gost:3.3.3@sha256:f266f957…` with `-L http://:8888` and `-L socks5://:1080`; `forgejo/main:apps/media/gost/base/networking/cnp.yaml:7,22-40` keeps media-only ingress and egress `world:80/443`. Both `feat/gost-v3` (`03b84a047`) and `docs/gost-egress-plan` (`718e10793`) are ancestors of `forgejo/main`; their worktrees are stale containers, not unmerged code. No human guide exists: `docs/guides/README.md` has no gost/proxy entry and `rg -i 'gost|http connect|forward proxy' docs/guides` only hits `professional-fiscal-ar.md`.
- L4 (decision, 2026-11-23): Continue only the bounded closeout — post-merge live observation of the v3 rollout and five consumers, stale-doc fixes, and this guide. Do not extend the CNP cluster-wide, do not claim anonymity, and do not deploy a Tor chain: each needs a real consumer and a security/leak-proof gate that do not exist today.
- L5 (handoff, 2026-11-23): `odd/gost-proxy-human-guide/handoff/plan` — T1, T2. Guide written at `docs/guides/gost-egress-proxy-human-guide.md` and indexed in `docs/guides/README.md` (Door 2 and Full index). It separates the media gost v3 workload from the Miniflux v2 sidecar, documents the stable interface and five consumers, and states the continue-only-for-closeout verdict with residual gates.
- L6 (handoff, 2026-11-23): `odd/gost-proxy-human-guide/handoff/plan` — T3. Scoped checks all exit 0: `scripts/check-doc-links.sh docs/guides/gost-egress-proxy-human-guide.md docs/guides/README.md odd/tasks/gost-proxy-human-guide.md` → `3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`; `scripts/check-odd-plan.sh odd/tasks/gost-proxy-human-guide.md` → `PASS 1 | FAIL 0`; `bash tests/gost-v3-contract.sh` → `45 assertions, 0 FAIL`. No cluster, host/VPS, manifest, ADR, consumer edit or secret was touched.
- L7 (commit evidence, 2026-11-23): tracker opened in `8eb09700`; guide, index row, handoff and task closure landed in work unit `5da3d784`. This evidence line is recorded in a follow-up docs-only commit; no source behavior changed.
