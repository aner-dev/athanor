# SSO pilot: edge ExternalAuth on read-only UIs

Status: Active. Base: `forgejo/main` (e0d78dd9). Branch: `feat/sso-pilot-filters`.
Parent track: T9d re-proof GREEN post-#423 (engine live, portal 200, OIDC off).

## Specs

- S1 (ideal, sso-authelia.md): un solo step de verificación abre todas las UIs.
- S2 (fallback): per-app creds intactas; break-glass = revert route-scoped GitOps, nunca gateway-scoped.
- S3 (model): forward-auth at the edge para apps sin OIDC; una policy uniforme.
- S4 (mechanism): filtro `ExternalAuth` por ruta+regla → Authelia `/api/authz/ext-authz` (`implementation: ExtAuthz`, headers Remote-User/Groups/Name/Email). Sin objeto gateway-level en Cilium 1.20.
- S5 (failure): fail-closed aceptado; mitigación out-of-band route-scoped.
- Alcance del piloto: `hubble` → `flux-operator` → `vmui`, en ese orden. Sin OIDC (apagado por decisión), sin tocar gateway/CNPs/contrato. Sin cambio en `access_control`: el catch-all `*.athanor.local → one_factor` ya responde una vez que el filtro existe.
- `vmui` lleva carve-out por regla: `/api/v1/query` SIN filtro (machine clients sin cookie: `scripts/check-ci-job-cost.sh`, skill query-professor), `/` CON filtro. Precedencia Gateway API = prefijo más largo, determinístico.
- Grant `allow-externalauth-routes`: `to.name` va a `authelia-authelia` (tercer bare-name del slice 1) + `from` suma `kube-system` y `flux-system` (`victoriametrics` ya está). `allow-internal-gateway` NO se toca: el portal funciona hoy con ese grant tal cual está.
- Template `apps/authelia/README.md` (mold de T4): `backendRef.name` → `authelia-authelia`, si no el próximo piloto repite el BackendNotFound.

## Tasks

- [x] T1 — hubble (`hubble.athanor.local`): filtro + grant (kube-system, flux-system; to.name authelia-authelia). Sin cambio access_control (responde el catch-all).
- [x] T2 — flux-operator (`flux.athanor.local`): filtro (grant ya cubierto).
- [x] T3 — vmui (`vmui.athanor.local`): filtro solo en `/`, carve-out `/api/v1/query` para machine clients (ns victoriametrics ya cubierto).
- [ ] T4 — Validar L2/L3 + base-integrity; commits por UI; push; PR. Merge humano.
- [ ] T5 — Post-merge en sesión fresca con humano: matriz 302→login por UI, login real (humano), drill break-glass con timings.

## Log

- L1 (2026-11-12, autorización verbatim): "acepto todas, ejecutalas en el orden que quieras, pero testea todo lo posible de punta a punta en el lane!" — sobre proponer hubble → flux → vmui y "Decime una (o aceptá hubble)". Sin RED/GREEN formal: es cableado YAML sin runner determinístico; los checks son render L2 + schema L3 + matriz viva post-merge (T5).
