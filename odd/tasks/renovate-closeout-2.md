# renovate-closeout-2 — restriction aceptada + nota de latencia del scheduler

Objetivo: cerrar los dos cabos de docs que quedaron del día: (1) registrar que la restricción `repositories` es UI-only y queda aceptada su ausencia (compensada), (2) nota operativa de que `--auto` en PRs ya verdes puede tardar ~20 min en disparar.
Branch `docs/renovate-closeout-2` desde `forgejo/main`. Docs-only, sin cambio de comportamiento.

## Specs

- **S1** Pedido usuario verbatim: "hace todo vos lo que queda en mi cancha, ahora"
- **S2** Evidencia: token id 64 (admin API) sin restricción posible (API no la expone; `repositories: null` medido); UI la acepta solo con 4 scopes viejos, incompatibles con el auth que el bot necesita (faltaban read:organization + read:user). Compensaciones vigentes: allowlist `repositories` en renovate.json, CNP egress-only, ESO Owner/Delete, rotación 90d, token mínimo viable (write:* cubre read:*).
- **S3** Evidencia: `merge --auto` sobre #1139 ya verde tardó ~20 min en mergear; re-correr `--auto` dice "already scheduled" (idempotente, exit 0). No re-armar ni mergear manual en pánico.
- **S4** Restricciones: docs-only; Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity; merge solo con token explícito. #1138 sigue esperando stability-days por diseño (no tocar).

## Tasks

- T1 (S2) Lifecycle: restricción UI-only + aceptada con compensaciones. Route: inline. Commit: único con T2.
- T2 (S3) Operator guide: nota latencia scheduler --auto. Route: inline. Commit: único con T1.
- T3 (S4) PR + CI verde + merge con token. Route: inline. Commit: n/a.

## Log

- L1 (2026-11-29, usuario verbatim): "hace todo vos lo que queda en mi cancha, ahora"
