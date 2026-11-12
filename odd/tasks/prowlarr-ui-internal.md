# ODD: feat/prowlarr-ui-internal — T7 exposición UI solo-interna

Status: Active. Date: 2026-11-12.
Branch `feat/prowlarr-ui-internal` (base `forgejo/main`).
Lane: app manifests only (HTTPRoute + ReferenceGrant + CNP ingress). No cluster
pre-merge access from this worktree; live proof post-merge per T7 checks.
TDD: disabled (manifests; verify by effect). Delivery: single PR.
Worktree: `~/workspaces/homelab.feat-prowlarr-ui-internal`. Read this file until
`## Log` before any work.

Parent spec: `odd/tasks/prowlarr.md` S9 + T7 (criterios). This lane implements
them; tracker ticks (T10/S8) and sync criteria (T11/S13) stay out.

## Specs

- **S1** (S9 verbatim, `odd/tasks/prowlarr.md`): "Exposición UI solo-interna:
  HTTPRoute al gateway interno + ReferenceGrant (molde linkding) + CNP ingress
  solo desde ns gateway + auth Forms + URL base/bind + DNS interno. Explícito:
  NINGUNA ruta externa."
- **S2** (T7 checks verbatim): "Checks: 200 con auth, 401/302 sin ella;
  `beware: external gateway` n/a."

## Decisions recorded before writing

- Hostname `prowlarr.athanor.local` (patrón `linkding.athanor.local`, zona
  interna `.athanor.local`; sin ruta externa en ningún manifest).
- Sin subpath ⇒ `UrlBase` en blanco, bind `*` (defaults): ningún cambio en
  `helm-release.yaml`. Auth Forms ya completado en UI por el operador (T5).
- CNP: regla gateway (`cilium-envoy` + `kube-system` ⇒ `9696/TCP`, molde
  linkding) JUNTO a la regla family-internal existente (no la reemplaza).
- ReferenceGrant vive en `media` (target namespace), molde linkding verbatim.

## Tasks

- T1 [x] S1 — HTTPRoute interno + ReferenceGrant + wiring kustomization.
- T2 [x] S1 — CNP ingress gateway (molde linkding) en `prowlarr-cnp`.
- T3 [ ] S2 — Verify por efecto post-merge (200 con auth, 401/302 sin ella).
  Se ejecuta post-merge desde UI/Tailnet, no en esta sesión.

## Log

- L1 — User T-UI verbatim (2026-11-11, en `odd/tasks/prowlarr.md` L12):
  "Exposición UI solo-interna: HTTPRoute al gateway interno + ReferenceGrant
  (molde linkding) + CNP ingress solo desde ns gateway + auth Forms + URL
  base/bind + DNS interno. Explícito: NINGUNA ruta externa." Checks: 200 con
  auth, 401/302 sin ella. Route: inline doc-only en el slice original; este
  lane lo implementa.
