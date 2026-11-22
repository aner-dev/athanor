# gost-egress-proxy — media-only HTTP forward proxy, plan and scope decision

Objective: keep gost as the arr family's HTTP CONNECT/SOCKS5 egress engine, formalize its stable interface, and decide explicitly whether cluster-wide exposure is ever warranted. No live mutation, no manifests and no host/VPS work in this slice.

Status: Active. Date: 2026-11-22 (created).

Branch `docs/gost-egress-plan` from `pilot/chaptarr-evidence` (`--base=@`, stacked on the SSOT slice). Delivery: docs-only plan + decision report; implementation slices are backlog until authorized. Test runner: none for prose — `scripts/check-odd-plan.sh` and scoped `scripts/check-doc-links.sh`.
Lane: L2-L3 local

## Problem

The repo already runs `ginuerzh/gost:2.12.0` in `media` with two listeners and a family-scoped CNP, but the terminology and the perimeter were never written down as a decision. The user asked whether the proxy should become "the HTTP proxy of the cluster"; the correct answer is that the original intent was arr/media-only, and cluster-wide is a security decision with a real trigger, not an aesthetic upgrade.

## Specs

- **S1** User question: `"cual era el intent original de la session y woirkflow? media only? y porque deberiamos pensar en cluster-wide? me hiciste pensar.."`. The report must answer from repo evidence: original scope, why cluster-wide is thinkable, and why it is not a default.
- **S2** User decision: `"creo que clusterwide es muy broad y requiere myucho mas workload, hagamos el media-only, PERO, necesito un .md informe sobre PORQUÉ siquiera debería pensar en un cluster-wide o NO, quizas ni siquiera hay que desplegarlo, o si."`. A dedicated `.md` report is mandatory; the plan itself is media-only.
- **S3** User scope check: `"ya tenés toda la data para analizar y crear el ODD plan para el app template de Ghost y el setup de Ghost como el HTTP proxy del cluster?"`. The plan must use the existing app-template envelope and the stable `gost.media.svc.cluster.local:8888` / `app.kubernetes.io/name=gost` interface; it must not redesign the workload from scratch.
- **S4** Version succession is corrected: v2 (`ginuerzh/gost`) is maintenance-mode, v3 (`go-gost/gost`) is the active successor and is **not** deprecated. Current pin stays v2; v3 migration is a separate slice. Any future expansion requires a real consumer outside `media` and an ADR/security review.
- **S5** Derived media-only contract: `HTTP_PROXY=http://gost.media.svc.cluster.local:8888`; CNP selector `namespace: media` + `app.kubernetes.io/name=gost` on ports `8888`/`1080`; image `ginuerzh/gost:2.12.0@sha256:d4506de12cdd4c5977ee77ddcd4b9a50af32588da3c64f3207c047523a07fcc4`; Nano class, no cache/queue, no resident index. Observability gap remains explicit: no metrics/alerting proof was produced in this slice.

## Tasks

- T1 [x] S1,S2 — Author `docs/research/gost-egress-scope-decision.md`: original intent (arr-forward-proxy S1/S2, media-only), why ADR-122 makes proxy-first generic, three scope options, explicit verdict, triggers, risk and rollback. Route: inline. Evidence: report written with verbatim operator questions and a media-only verdict.
- T2 [x] S3 — Encode the media-only implementation contract in this feature doc: stable Service/DNS name, CNP selector and ports, v2 pin with digest, Nano class, no cache/queue, observability gap. Route: inline. Evidence: S5.
- T3 [x] S3,S4 — Derive the implementation slices (manifest diff, validation, doc updates) without executing them; cluster-wide remains gated by a real out-of-media consumer. Route: backlog, no live work. Evidence: L7.
- T4 [x] S4 — Record the v3 migration gate: trigger, config-format break (`-L/-F` → YAML/service), and the fact that rejecting v3 as "deprecated" is false. Route: inline in the report; no migration in this slice. Evidence: report §8.

## Log

- L1 (user, verbatim, 2026-11-22): `"ya tenés toda la data para analizar y crear el ODD plan para el app template de Ghost y el setup de Ghost como el HTTP proxy del cluster?"`
- L2 (user, verbatim, 2026-11-22): `"cual era el intent original de la session y woirkflow? media only? y porque deberiamos pensar en cluster-wide? me hiciste pensar.."`
- L3 (user, verbatim + decision, 2026-11-22): `"creo que clusterwide es muy broad y requiere myucho mas workload, hagamos el media-only, PERO, necesito un .md informe sobre PORQUÉ siquiera debería pensar en un cluster-wide o NO, quizas ni siquiera hay que desplegarlo, o si."` Selected scope: media-only with an explicit decision report; no cluster-wide deployment.
- L4 (evidence, 2026-11-22): original scope is recorded in `apps/media/gost/base/networking/cnp.yaml:7` — "ingress on :8888 (HTTP) + :1080 (SOCKS5) from the media family only" — and the client side in `apps/media/chaptarr/base/networking/cnp.yaml:91-101` pins `media/gost:8888`. The workload runs `ginuerzh/gost:2.12.0` with `-L http://:8888 -L socks5://:1080` and Nano-class limits (`apps/media/gost/base/helm-release.yaml:39-58`). ADR-122 decision 2 makes the in-cluster forward proxy the default egress form, but the implementation was scoped to arr metadata; no namespace outside `media` consumes it.
- L5 (decision, 2026-11-22): cluster-wide is **not** authorized. It would widen the ingress selector from `media` to many namespaces and turn one proxy into a shared blast radius; it needs a real second consumer and a security ADR. The report must also answer the stronger question "should it be deployed at all?" — for media-only, the deployment already exists; for cluster-wide, the answer is no today.
- L6 (handoff, 2026-11-22): `odd/gost-egress-proxy/handoff/plan` — T1, T2, T3, T4. Docs-only slice; no manifests, live cluster or host/VPS state touched.
- L7 (derived backlog, 2026-11-22): implementation slices deliberately NOT executed — (1) manifest diff against `apps/media/gost/base` to prove the S5 contract, (2) scoped validation of CNP + HelmRelease after any future edit, (3) update `docs/research/proxy-engine-map.md` if terminology drifts, (4) Tor/SOCKS5 sidecar design with leak/fail-closed gates, (5) v3 migration slice with YAML config rewrite, (6) ADR + real consumer before any cluster-wide selector change. Cluster-wide has no trigger today.
