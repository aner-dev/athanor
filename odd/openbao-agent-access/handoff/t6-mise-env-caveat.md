# T6 handoff — mise-[env] boundary caveat (inline, 2026-11-12)

## El defecto (RED, ya observado al crear el PR)
`mise.toml [env]` (`BAO_ADDR = "http://127.0.0.1:8200"`, línea 93) pisa cualquier
`BAO_ADDR` exportado: probado por efecto (`export BAO_ADDR=https://probe.invalid`
+ `mise env` → sigue loopback). El `export` route-first de T3 solo le llega a
`bao` directo; `mise run gh:agent/gt:agent/bao:verify/podman-login` siempre
marcan loopback. El intento de `label list` vía `gt:agent` con la ruta exportada
murió en loopback — ese es el RED.

## Qué cambió (6 paths, headers + skills, sin defaults)
- `mise/tasks/system/gh-agent`, `gt-agent`, `cluster/podman-login-forgejo`,
  `cluster/bao-verify`: párrafo Boundary — `mise run` pinea loopback (verificado
  2026-11-12), direct `bao` sí honra el export; sin forward, bypass por script
  directo (ver vault-batch) hasta que el default cambie (necesita ADR).
- `.agents/skills/vault-batch/SKILL.md`: patrón corregido — el export solo cubre
  las líneas `bao` directas; la línea `mise run` queda marcada loopback-pinned
  con sus dos salidas (forward o script directo con el token ya leído).
- `.agents/skills/bao-operator/SKILL.md`: mismo boundary al cierre de la sección
  de conectividad. Los `die` de scripts no se tocaron (dicen "revisá BAO_ADDR",
  que sigue siendo la dirección diagnóstica correcta).

## E2E (un popup, cero forward, 8200 cerrado)
- A direct `bao read secret/data/host/agent/gh` vía ruta → keys OK (nombres).
- B `mise run gt:agent -- label list` → FAIL en loopback (boundary confirmado).
- C bypass (token vía `bao` directo + `scripts/gt-forgejo.sh` con `GITEA_TOKEN` +
  `GITEA_CLI_HOST`) → labels OK, incluyendo `type:bug` (id 2, o sea el
  "LABEL-GAP" del PR era síntoma del mismo defecto: el primer `label list`
  había muerto en loopback).

## Abierto (no scope de T6)
Cambiar el default `[env]` a la ruta necesita ADR (S8) — queda propuesto al
humano, no decidido. Si se acepta, los headers T6 se simplifican de nuevo.
