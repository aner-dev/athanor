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
- L3 (2026-11-29, ack): human ordered creation (L1); `host-mint request` nonce `951ad622e8f6` for renovate-bot scopes [read:repository write:repository read:issue write:issue read:organization], purpose as S2; ceiling source = widened manifest in this branch (merged #1109). Ack recorded — minting now. Known delta vs UI path: admin API carries no `repositories` restriction (UI-only), so the new token is repo-unrestricted until reviewed; old token stays live during verify, revoke after green run (T4).
- L4 (evidence, 2026-11-29): 12:23 run (renovate-29932763) failed INSTANT auth with v7 token. Root cause: trailing-newline bug — `mint > file` captured mint's `\n` (file 41B) and `token=-` piped it verbatim; proved by shape only (`endswith("\n")=true`, length 41). Fix: revoked id 62 (unused), re-minted id 63 through `tr -d '\n'` (file 40B), put → v8, `endswith=false`, shred verified, ESO force-sync Ready 15:30:31Z. Lesson: host-mint stdout ends with newline — strip before any stdin-put; verify by length+endswith, never by value.
- L5 (evidence, 2026-11-29): 13:23 run (renovate-29932823) instant auth-fail with clean v8 token (40B, no newline) → throwaway debug job (+LOG_LEVEL=debug, CNP label kept, deleted after) proved `GET /api/v1/user` → 403 `required scope(s): [read:user]`. Widen #2 (+read:user) ordered in this Log per ADR-111 D3; same mint→strip→put→shred→sync ceremony to follow post-merge, then revoke 63 + original v6, manifest row + lifecycle (T4).
- L6 (2026-11-29, ack): second mint for +read:user; `host-mint request` nonce `c42917d680fe` (6 scopes, purpose = debug-job 403 on /user); ceiling source = merged #1113 (verified in-branch after rebase). Ack recorded — minting now.
- L7 (evidence, 2026-11-29): minted id 64 (6 scopes, stripped 40B) with session child (no root needed for mint); root only for the put → record v9, len=40 nl=false, shred verified, ESO force-sync Ready 17:08:01Z. Awaiting 14:23 hourly run.
- L8 (evidence, 2026-11-29): renovate.json fix — `docker`→`helm-values` (enabledManagers + oci rule matchManagers; `docker` was never a valid manager, only a group) + dropped forbidden `separateMultipleMajor` from matchUpdateTypes-major rule (majors-alone preserved via rules 2/3). Validated with authoritative `renovate-config-validator` (npx renovate): "Config validated successfully". OCI fileMatch tuning deferred: measure next scan's extraction report first.
