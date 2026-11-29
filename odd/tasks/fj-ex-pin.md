# fj-ex-pin — revert del bump roto cargo:forgejo-cli-ex 0.1.14 + supresión

Objetivo: revertir #1139 (el pin 0.1.14 no compila en el host: openssl-sys 0.9.111 rechaza el OpenSSL del workstation) y suprimir su re-propuesta hasta que el toolchain lo soporte.
Branch `revert/fj-ex-pin` desde `forgejo/main`. Revert estándar: revert primero, diagnosticar en main, re-land como PR nuevo.

## Specs

- **S1** Pedido usuario verbatim: "hace todo vos lo que queda en mi cancha, ahora" (cubre este revert: la triage que armó #1139 fue mía).
- **S2** Evidencia: `mise install cargo:forgejo-cli-ex@0.1.14` → exit 101, `openssl-sys-0.9.111/build/main.rs:472` panics "only compatible with OpenSSL 1.0.2-1.1.1, or 3 / LibreSSL 3.5-4.2.x, but a different version found". 0.1.12 compila (estaba en uso). Rompe `mise run` repo-wide donde falta el binario.
- **S3** Supresión con motivo (no silencio): packageRule mise + matchPackageNames cargo:forgejo-cli-ex, enabled:false. Re-land cuando openssl-sys/host alineen (host lane, no este).
- **S4** Restricciones: revert del merge commit d8323e3ef (-m 1) + regla en el mismo PR (cohesivo: revierte y evita re-propuesta); Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity; merge con token explícito; validación con `renovate-config-validator` (npx, sin mise).

## Tasks

- T1 Revert + regla + validate. Route: inline. Commit: único.
- T2 PR + CI verde + merge con token. Route: inline. Commit: n/a.
- T3 Re-abrir los docs PRs bloqueados por mise roto (closeout-2 sigue pendiente de creación). Route: inline. Commit: n/a.

## Log

- L1 (2026-11-29): triage mía armó un pin que no compila acá — lo revierto yo, con supresión motivada para que el bot no lo re-proponga mañana.
