# Authelia route backendRef fix

Status: Active. Base: `forgejo/main` (dc034c70). Branch: `fix/authelia-route-backend`.
Parent track: post-merge proof of PR #421 (engine boots, portal envoy 500).

## Specs

- S1: `https://auth.athanor.local/` debe servir el login de Authelia (200 o redirect a login, nunca 5xx). Sin activar OIDC, sin filtros ExternalAuth, sin tocar gateway/CNPs/contrato.

## Tasks

- [ ] T1 — `backendRefs[0].name`: `authelia` → `authelia-authelia` en `apps/authelia/base/networking/route-http.yaml` (el chart publica el Service como `<release>-<chart>`). Comentar la regla fullname para que T4 no la repita.
- [ ] T2 — Validar: kustomize build del overlay (route renderizada con backend correcto), kubeconform, `check-base-integrity.sh --base forgejo/main --all`.
- [ ] T3 — Commit firmado (`-S -s`), push a `forgejo`, PR con template. Merge humano. Post-merge en sesión fresca: re-proof T9d (portal 200/redirect) + paso del operador `flux reconcile hr authelia -n authelia` si el Stalled de #421 persiste (bookkeeping del upgrade raceado, fuera de este lane).

## Log

- L1 (2026-11-12, autorización verbatim): "dale, autorizo" — sobre "Abrir lane `fix/authelia-route-backend` con el rename de una línea + re-proof T9d. ¿Lo autorizás?". Alcance: solo el backendRef; prohibido OIDC, filtros, gateway/CNPs, contrato.
- L2 (2026-11-12, evidencia que motiva el fix): post-merge #421 — pod 1/1 Running 0 restarts, `Startup complete` en :9091; portal HTTP 500 de envoy ×3; HTTPRoute `ResolvedRefs=False BackendNotFound: Service "authelia" not found`; `kubectl get svc -n authelia` = solo `authelia-authelia`; HR Stalled/UpgradeFailed por race contra el Deployment CrashLoop anterior (bookkeeping, el rollout nuevo sí corre).
