# Authelia empty-OIDC boot fix

Status: Active. Base: `forgejo/main` (45be1800). Branch: `fix/authelia-empty-oidc`.
Parent track: PR #393 post-merge T9d proof (engine merged, pod never Ready).

## Specs

- S1: el engine de Authelia debe bootear y servir login en `auth.athanor.local` SIN activar OIDC. OIDC sigue apagado por decisión (ADR-119 §8 paso 1: engine sin protected route); T4 lo prende con el primer cliente.

## Tasks

- [ ] T1 — Quitar la stanza `identity_providers.oidc` vacía de `apps/authelia/base/helm-release.yaml` (Authelia 4.39.x hace fatal con `clients: []`). Dejar comentario que T4 la restaura con el primer cliente. Ajustar la línea stale del README que documenta `clients` vacío.
- [ ] T2 — Validar: kustomize build del overlay, schemas (L1→L3 según guía), `check-base-integrity.sh --base forgejo/main --all`.
- [ ] T3 — Commit firmado (`-S -s`), push a `forgejo`, PR con template. Merge queda humano.

## Log

- L1 (2026-11-12, autorización verbatim): "dale, B. Y si, autorizo el lain, ejecuta de punta a punta" — sobre la pregunta "¿autorizás abrir el lane de fix con la opción B (quitar la stanza `oidc` vacía, sin activar OIDC), base `forgejo/main`?". Alcance: solo fix de booteo; prohibido activar OIDC, attachar filtros ExternalAuth, editar rutas/gateway/CNPs, tocar `secrets/contract.yaml`.
- L2 (2026-11-12, T9d evidencia que motiva el fix): pod `authelia-authelia` 0/1 CrashLoopBackOff, fatal `identity_providers: oidc: option 'clients' must have one or more clients configured`; portal `https://auth.athanor.local/` HTTP 500 ×2; HR Stalled/InstallFailed. Sanos: runAsUser=1000/fsGroup=1000, PVC Bound RWO, 2 ES SecretSynced True, 2 RecurringJobs, HTTPRoute+CNP+2 RG.
