# Doc Steel — por qué el pop-up de KeePassXC en `gh` sobrevivió a cuatro fixes

Status: causa raíz cerrada; queda la prueba en vivo de conteo de diálogos (T7). Date: 2026-11-22.
ODD: `odd/tasks/gh-cli-zero-popups-2.md`. Engram: `gh-popup/root-cause`, `odd/gh-cli-zero-popups-2/tasks`.
Predecesor: [postmortem 2026-11-18](postmortem-2026-11-18-gh-cli-popups.md) — explicó el bypass, no su recurrencia.

**Respuesta primero.** El harness `gh` nunca estuvo roto. Lo que sobrevivió a cuatro sesiones y cuatro worktrees fue la **superficie que los agentes leen**: un `AGENTS.md` sin el bloque S12 en el checkout principal y en 96 de 161 worktrees, cinco skills globales instalados que seguían enseñando `gh` bare, y ninguna barrera que convirtiera el bypass en un error. PR #655 mergeó la doctrina al repo, pero el escritorio del operador quedó 970 commits detrás y los skills globales viven fuera del repo. “Mergeado” no es “aplicado a la superficie”.

## Quick path

1. Para un agente, **nunca** `gh` bare: `mise run gh:agent -- <args>` (OpenBao → `GH_TOKEN`, perfil agente forzado).
2. El único pop-up permitido es `openbao root token`, una vez por ventana de 6 h; el hijo se cachea con `mise run cluster:bao-session`.
3. Verificar con `mise run gh:whoami`, `mise run creds:doctor` y `mise run agent-guard:check` — nunca con `gh auth status` ni `gh auth token`.

## Timeline de los cuatro intentos

| Intento | Qué cambió | Por qué el síntoma siguió |
| --- | --- | --- |
| PR #424 `fix/openbao-agent-access` | Acceso de agente a OpenBao, cache de sesión | El agente aún leía ejemplos con `secret-tool` inline y `gh` bare |
| PR #433/#434 `fix/agent-credential-popups` | Hijo 6 h, `bao-auth` fail-closed, batching | El harness adoptaba el hijo, pero nada impedía invocar el binario directo |
| PR #655 `fix/gh-cli` (2026-11-18) | S12 en AGENTS.md, ejemplos corregidos en repo, proof live | Solo tocó el repo; los skills globales y los worktrees stale quedaron afuera. El checkout principal nunca se alineó |
| Este lane `fix/gh-cli-zero-popups-2` | Suite de superficie + guard con exit 97 + doctor de worktrees + skills globales + este documento | Cierre pendiente: medir el pop-up en vivo y pasar review |

## Mecánica: un Allow por conexión, no por sesión

KeePassXC 2.7 autoriza el Secret Service **por conexión D-Bus** (`keepassxreboot/keepassxc#7464`). Cada proceso `gh` es un cliente nuevo:

- `gh api …` sin prefijo resuelve el token desde el keyring → un Allow.
- `gh auth status` resuelve **todas** las cuentas para informar validez → un Allow por cuenta, aunque `GH_TOKEN` ya cubra el host.
- `BAO_TOKEN="$(secret-tool lookup …)"` inline abre otra conexión → un Allow por comando.
- `gh auth token` además imprime el valor: está prohibido por el estándar y fue ejecutado en una sesión real (2026-11-19).

En cambio `mise run gh:agent` lee `secret/data/host/agent/gh` desde OpenBao y entrega `GH_TOKEN` al hijo con `GH_CONFIG_DIR` forzado; el harness adopta el hijo 6 h cacheado (`scripts/gh-harness.sh:119-134`, `scripts/bao-session.sh:51`). Cero conexiones al keyring.

## Evidencia (nombres y rutas, sin valores)

| Hallazgo | Prueba |
| --- | --- |
| Fix mergeado | `aafbc0816` (merge PR #655, commit `b29015c51`) está en `forgejo/main 8bf9c04`; `scripts/gh-harness.sh` idéntico en checkout y remoto |
| Superficie stale | checkout principal `38146a2f`, sin `## Gh CLI access`; `mise run creds:doctor` → `mode=all checked=161 clean=1 findings=290`, de los cuales 96 son `STALE … missing S12` |
| Skills instalados con bypass | `~/.config/opencode/skills/issue-creation/SKILL.md:72,135,210-222`, `branch-pr/SKILL.md:198-201`, `chained-pr/references/chaining-details.md:89-91`, `cognitive-doc-design/SKILL.md:80`, `comment-writer/SKILL.md:73` |
| Ejecución real del bypass | sesión `2026-11-19T13:30` (cwd checkout principal): `gh auth status`, `gh api`, `gh repo create` y `gh auth token` dentro de un `curl`; sesión `2026-11-21T14:09`: `gh auth status` + `gh api` |
| Estándar contradictorio | `docs/conventions/host-credential-standard.md:129` recomendaba `gh auth status` como diagnóstico mientras S12 en main lo prohíbe |
| Sin fallo cerrado | `~/sysadmin/scripts/agent-bash-guard.sh` bloqueaba `kubectl`/`docker`/`ssh`, pero no `gh` ni `secret-tool`; `command -v bash` en agente resuelve al shim |

## Por qué no convergieron cuatro sesiones

1. **Criterio de éxito equivocado.** Se verificó que el harness funciona (origen del token, latencia, perfil) en vez de verificar que *ninguna superficie enseñe el bypass*. Un harness sano convive con cien invocaciones que lo esquivan.
2. **El fix se midió en el repo, no en el lector.** Un agente no lee `forgejo/main`: lee el `AGENTS.md` del worktree donde arranca. Cuatro lanes re-descubrieron el mismo mecanismo D-Bus y ninguna corrigió el checkout principal.
3. **Los ejemplos son instrucciones ejecutables.** Un bloque `gh issue create …` copiado por un agente cuesta un Allow; cambiar la prosa del estándar no alcanza si el ejemplo queda.
4. **Registro de skills fragmentado.** El repo tiene `.agents/skills`, la instalación tiene `~/.config/opencode/skills` y el harness trae `gentle-pi/skills`. Arreglar uno de tres no cambia lo que se inyecta en el prompt.
5. **Sin consecuencia mecánica.** Mientras el comando inválido todavía corriera, la doctrina dependía de que el agente leyera y recordara la regla correcta en el turno exacto.

## Qué cambió ahora

- `tests/scripts/test-agent-credential-surface.sh`: escanea `AGENTS.md`, skills y guías del repo **y** los skills instalados; fixtures falsables prueban que el scanner detecta un `gh` bare y un `secret-tool` inline.
- `scripts/check-agent-credential-surface.sh` + `mise run creds:doctor`: nombra lanes con S12 faltante o ejemplos de bypass, sin imprimir valores.
- Cinco skills globales reescritos al prefijo del harness; repo y estándares alineados (S12, `gh:whoami` como health check).
- `agent-bash-guard.sh`: `gh` bare y `secret-tool` inline → exit 97; `mise run gh:agent`, `scripts/gh-harness.sh` y `mise run bao:auth` quedan permitidos. `check_allowed` compara el veredicto del guard, no el exit del hijo.
- Postmortem anterior + TIL + esta doctrina: el por qué queda escrito donde la próxima sesión lo va a leer.

## Steel rules (chequeable, no negociable)

- [ ] Un fix de credenciales no cierra hasta que **toda superficie inyectada** (repo, skills instalados, AGENTS de worktrees activos) pase el scanner.
- [ ] El criterio de cierre es **cero Allow de GitHub por comando**, no “el harness funciona”.
- [ ] Una regla de agente que puede romperse sin consecuencia mecánica es una preferencia, no un estándar.
- [ ] Un “mergeado” sin evidencia de que el lector cambió es un dato de git, no un resultado.
- [ ] Si un incidente se repite cuatro veces, el quinto fix incluye una prueba que falla en el estado anterior.
- [x] Incidente de lane propio registrado: el commit del guard cayó en una rama ajena y se corrigió sin pérdida (L9 del ODD).

## Verificación y riesgo residual

El conteo de diálogos en vivo (un pop-up de root por ventana, cero para N comandos `gh:agent`, y rechazo exit 97 del `gh` bare) se ejecuta en T7. No hay log D-Bus en las sesiones pasadas: las invocaciones medidas demuestran el camino del keyring, no el dibujo del diálogo en pantalla. El operador debe confirmar el conteo observado. El guard cubre comandos que pasan por `bash -c`; un proceso que invoca el binario por ruta absoluta queda fuera del guard y solo lo cubre la doctrina.

## Next step

`odd/tasks/gh-cli-zero-popups-2.md`, T7: verifier independiente + prueba en vivo; T8: gates, commits y PR a `forgejo` (sin merge).
