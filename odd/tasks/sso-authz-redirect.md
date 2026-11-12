# SSO authz redirect fix (407 → 302)

Status: Active. Base: `forgejo/main` (d3b84f9b). Branch: `fix/sso-authz-redirect`.
Parent track: post-merge proof of PR #425 (filters programmed, anonymous → 407 Basic instead of 302 login).

## Specs

- S1: anónimo en browser → 302 a `https://auth.athanor.local/?rd=<url>`; logueado → 200.
- S2: machine path `/api/v1/query` sigue abierto; break-glass = revert del filtro.
- Alcance: `authn_strategies` → solo `CookieSession` + `accept` en los 3 `allowedHeaders`. Sin OIDC, sin gateway/CNPs/contrato.

## Tasks

- [ ] T1 — helm-release: dropear `HeaderProxyAuthorization` (decidía el 407). Efecto colateral bueno: nueva revisión del HR limpia el Stalled de #421.
- [ ] T2 — `accept` en `allowedHeaders` de hubble, flux-operator, vmui (sin `Accept: text/html` visible Authelia responde 401, nunca 302).
- [ ] T3 — Validar L2/L3 + base-integrity; commits; push; PR. Merge humano.
- [ ] T4 — Post-merge en sesión fresca: `curl -H "Accept: text/html"` anónimo → 302 + Location; login real (humano, T5).

## Log

- L1 (2026-11-12, autorización verbatim): "si, autorizo, ejecuta de punta a putna" — sobre "¿Autorizás el lane `fix/sso-authz-redirect` con esos dos cambios?" (dropear HeaderProxyAuthorization + accept en filtros; prueba: curl con Accept → 302 + Location).
- L2 (2026-11-12, evidencia que motiva el fix): post-#425 — 3 rutas Accepted/ResolvedRefs True; anónimo → 407 + `proxy-authenticate: Basic` ×3; `/api/v1/query` → 200. Causas: `authn_strategies` con HeaderProxyAuthorization último (decide el failure action) + `accept` ausente en allowlist (Authelia exige Accept: text/html para el 302). Fuentes: Authelia proxy-authorization docs, handler_authz_authn.go / handler_authz_util.go @v4.39.24, sample oficial Envoy, precedente Cilium 1.20 + Authelia 302.
