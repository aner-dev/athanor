# gost-v3-migration — shared egress proxy image migration, branch-only

Objective: design and author the v2 → v3 manifest delta for the shared arr egress proxy while preserving the S5 contract byte-for-byte at the interface level. No live application, no cluster mutation, no consumer changes.

Status: Active. Date: 2026-11-22 (created).

Branch `feat/gost-v3` from `docs/gost-egress-plan` (`--base=@`). Delivery: design doc + manifest diff + static validation; runtime rollout stays a separate human-gated slice. Test runner: kustomize/kubeconform offline, scoped doc-links, `check-odd-plan`.
Lane: L2-L3 local

## Problem

`apps/media/gost` currently pins `ginuerzh/gost:2.12.0`, whose upstream is in maintenance mode. `go-gost/gost` v3 is the active successor. Earlier docs claimed a config-format break (`-L/-F` → YAML); upstream v3 docs confirm the same `-L http://:8888 -L socks5://:1080` CLI, so the migration is narrower than recorded: image repository, tag and digest change; listeners, ports, Service, probes, resources, securityContext, labels, CNP and consumer URLs stay identical.

## Specs

- **S1** User decision: `"¿Qué hacemos con la migración a gost v3?"` → `"Diseño + manifiestos"`. Author both in the branch; do not apply.
- **S2** Preserve the S5 contract from `odd/tasks/gost-egress-proxy.md`: `HTTP_PROXY=http://gost.media.svc.cluster.local:8888`; CNP selector `namespace: media` + `app.kubernetes.io/name=gost` on 8888/1080; Nano resources; uid 568; no cache/queue; egress `world:80/443` only on the proxy.
- **S3** Correct the stale claim that v3 requires YAML config: v3 documents the same `-L` pair; YAML/ConfigMap is optional and not needed here.
- **S4** Risk: this replaces a shared dependency consumed by Chaptarr, Radarr, Lidarr, Beets and Transcribe (`apps/media/*/helm-release.yaml` and cronjobs). Any listener, port, label or DNS drift breaks all clients simultaneously. Independent verification is required before any rollout.
- **S5** No live rollout: no `kubectl apply`, k3d, production change or consumer edit in this slice.

## Tasks

- T1 [ ] S1,S3 — Author `docs/research/gost-v3-migration.md`: corrected CLI compatibility, image/digest choice, rollout and rollback gates, what stays identical, and the unverified runtime items. Route: inline.
- T2 [ ] S2,S4 — Patch `apps/media/gost/base/helm-release.yaml` image repository/tag/digest only; keep args, Service, probes, resources, securityContext, name overrides and CNP unchanged. Route: inline; branch-only.
- T3 [ ] S3 — Correct the stale v3 config-break claim in `docs/research/proxy-engine-map.md` and `odd/tasks/gost-egress-proxy.md` within this branch. Route: inline.
- T4 [ ] S2,S5 — Run offline validation: `kubectl kustomize apps/media/gost/base`, scoped kubeconform, `scripts/check-doc-links.sh`, `scripts/check-odd-plan.sh`. Route: inline.
- T5 [ ] S4 — Independent verification with `gentle-ai-verify` using `Risk: item 3` and this Spec; no rollout authorization. Route: delegated verifier.

## Log

- L1 (user, verbatim, 2026-11-22): `"Diseño + manifiestos"` in answer to `\"¿Qué hacemos con la migración a gost v3?\"`. Scope: design and manifests in branch only.
- L2 (evidence, 2026-11-22): upstream v3 README and v3 docs confirm image `gogost/gost`, stable tag `3.3.3`, OCI index digest `sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`, and the same `-L http://:8080 -L socks5://:1080` CLI form; YAML service config is optional. v2 local pin: `ginuerzh/gost:2.12.0@sha256:d4506de12cdd4c5977ee77ddcd4b9a50af32588da3c64f3207c047523a07fcc4`.
- L3 (decision, 2026-11-22): no ConfigMap is introduced. Metrics/API listeners stay off: they would need CNP changes and auth review. Existing TCP probes remain until a v3 health endpoint is measured.
