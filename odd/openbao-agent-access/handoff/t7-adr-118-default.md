# T7 handoff — ADR-118 + default route + E2E (inline, 2026-11-12)

## Qué cambió
- `mise.toml [env]`: `BAO_ADDR` loopback → `https://bao.athanor.local`.
  `VAULT_ADDR` (fallback/compat), `TF_VAR_openbao_addr` (tofu provider),
  `TF_VAR_transit_openbao_addr` (`:8201` sin ruta): intactos, a propósito.
- Nuevo `docs/adr/118-mise-env-bao-addr-route-default.md` (Accepted,
  operator-authorized) + fila en `docs/adr/INDEX.md` (dominio Security).
- Nuevo `docs/til/2026-11-12-mise-env-overrides-exported-bao-addr.md` + índice.
- Guía actualizada al default (4 headers, vault-batch, bao-operator).

## La corrección que el propio E2E exigió (documentada, no escondida)
El E2E mostró que `bao status` directo SIN export falla en loopback: `[env]`
solo existe dentro de lo mediado por mise; `bao` pelado keeps su default
compilado. ADR, TIL, vault-batch y bao-operator dicen esa verdad exacta:
export sigue obligatorio para `bao` directo, innecesario para `mise run`.

## E2E (un popup, 8200 cerrado al inicio y al final)
- `mise env` → `BAO_ADDR=https://bao.athanor.local`. A `mise run gt:agent --
  label list` SIN export → labels OK (el default trabaja).
- B `bao status` sin export → refused loopback (RED del matiz, esperado).
- C break-glass: forward temporal + `BAO_ADDR=loopback scripts/gt-forgejo.sh
  label list` con token env → labels OK; forward matado, 8200 cerrado.
- Direct `bao` con export vía ruta → Sealed false (re-probado en T2/T5, vigente).

## Checks
`bash -n` en tasks editados, `git diff --check` limpio,
`check-odd-plan.sh` scoped PASS, `check-adr.sh --base forgejo/main` PASS,
`check-base-integrity --all` PASS.
