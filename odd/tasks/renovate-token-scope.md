# renovate-token-scope — read:organization para renovate-bot vía host-mint

Objetivo: darle a `renovate-bot` el scope `read:organization` que el run 11:23 probó faltante (403 en `/api/v1/orgs/forgejo_admin`), por el camino sancionado: widen del ceiling con orden humana en Log + `host-mint` con ack + audit, put sin que el valor toque transcript, verify por efecto, revoke del viejo.
Parent track: odd/tasks/renovate-repair.md (Status: open). Branch `fix/renovate-token-scope` desde `forgejo/main`.

## Specs

- **S1** Pedido usuario verbatim: "crea el PAT con gt-agents que tiene permissions:all"
- **S2** Evidencia medida verbatim (run renovate-29932703, 11:23): `GET http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/api/v1/orgs/forgejo_admin` → `403` + `"token does not have at least one of required scope(s): [read:organization]"` → `Repository has unknown error`.
- **S3** Orden usuario verbatim previa (contexto): "te autrorizo y ordeno a ese siguiente slice, ejecuta de punta a punta" (vale para este slice hijo del mismo objetivo renovate; el merge sigue pidiendo token explícito por AGENTS.md).
- **S4** Reglas aplicables: `scripts/host-mint.manifest` (deny-by-default; `all`/admin se rechazan estructuralmente; widen = orden humana en Log PRIMERO + edit después, ADR-111 D3); `scripts/host-mint.sh` (Forgejo 17 `POST /api/v1/admin/users/{username}/tokens`, sin password; mint imprime VALUE una vez a stdout + audit a stderr); skill `renovate` (never-mint directo; paths con acto humano); `bao-operator` (patch vía stdin + shred, verify-before-shred, digest-compare).
- **S5** Decisión de diseño: NO se usa ningún PAT permissions:all a mano ni se toca su valor; la derivación sale del wrapper con el admin PAT que el harness ya gasta vía OpenBao, bajo ceiling+ack+audit. Scopes del nuevo token: ceiling actual + `read:organization` únicamente (mínimo medido; `read:user` no se suma sin evidencia).
- **S6** Restricciones: el valor del token nunca transita transcript/stdout visible (mint a archivo 0600 → `bao kv patch ... <prop>=- < file` → shred post-verify); Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity; merge solo con token explícito.

## Tasks

- T1 (S4) Widen `scripts/host-mint.manifest` línea renovate-bot (+read:organization con motivo medido) + nota. Route: inline. Commit: work-unit 1.
- T2 (S3,S6) PR + CI verde + merge con token explícito. Route: inline. Commit: n/a.
- T3 (S2,S4,S5) Ceremonia post-merge: `host-mint request` (nonce) → `mint --ack` a archivo 0600 → `bao kv patch` desde archivo → `bao:converge` → force-sync ESO → run horario verde (lista repo, cero 403). Route: inline (humano solo si el wrapper pide root pop-up). Commit: n/a (live).
- T4 (S2) Cierre: revocar token viejo por id (listar ids, nunca valores) + fila en `gt-check-scopes.manifest` + lifecycle verified-by-effect. Route: inline. Commit: work-unit 2 (segundo PR).
- T5 (S6) Verificación final: `bao:audit --live` verde + dashboard/scan con dependencias reales. Route: inline. Commit: n/a.

## Log

- L1 (2026-11-29, usuario verbatim): "crea el PAT con gt-agents que tiene permissions:all"
- L2 (decisión, corrección a L1): no se wielddea permissions:all; camino = wrapper sancionado bajo ceiling+ack+audit. La orden humana de L1 queda registrada aquí como el acto que ADR-111 D3 exige ANTES del widen (no como autorización para saltearlo).
