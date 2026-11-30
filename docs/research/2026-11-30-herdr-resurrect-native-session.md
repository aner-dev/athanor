# herdr-resurrect: por qué la sesión nativa nunca llega (y qué sí funciona)

Mecanismo medido el 2026-11-30 sobre herdr 0.9.5 + bridge `herdr-agent-state.ts`
(`~/.gentle-shell/agent/extensions/`, también espejado en `~/.pi/agent/extensions/`).
Pregunta: tras cada reboot, 10 Headless Shells reaparecían sin hash (sesiones nuevas).

## Lo probado

1. **Orden importa y el server lo dice**: `pane.report_agent_session` con `resume_argv` sin `pane.report_agent` previo responde `resume_not_accepted` ("report its state first"). Reproducido por CLI contra pane pelado: estado→sesión = aceptado silencioso; sesión sola con resume = error logueado. Fix aplicado al bridge: `sendState` directo antes de `reportSession` + retry a 1.5s/2s.
2. **El ok es silencioso**: en todo `herdr-server.log` hay 27 errores de `report_agent_session` y **cero** ok; `report_agent` no se loguea nunca. Ausencia de líneas ≠ ausencia de entrega: se prueba con `pane get`/`api snapshot`, no con `grep`.
3. **`api snapshot` nunca expone `agent_session`** (dump completo de `pane get` verificado post-reporte aceptado): la rama `native` del plugin (`p.agent_session`) es inobservable en 0.9.5. El plugin entonces vive de `argv` (`--session <path>` en cmdline, 4/11 panes) y del store (`~/.gentle-shell/agent/sessions/...`, mtime-order + claimed-set).
4. **El guard `shared-cwd` era el asesino**: 7/11 panes comparten cwd → `unresolved: shared-cwd` → `commandFor` lanzaba `gentle-shell` pelado → sesión nueva sin hash → el autosave post-restore la convertía en el nuevo restore point (ciclo que empeora cada reboot). Fixes: store-guess también con cwd compartido (round-robin por claimed), sin sesión = pane pelado (no lanzar nada), y sin `save()` inmediato tras auto-restore. Validado: `save` 11/11 con sesión, `restore --dry-run` 11 `run ... --session <hash>.jsonl`, 0 recreates (todo `rehydrate` por id).
5. **Atribución 11:15**: 9 errores simultáneos = auto-restore del primer attach post-boot (server 08:05, usuario 11:15) con el snapshot viejo (7 sin sesión) bajo el código pre-fix.

## Precedentes y estado

- Server ya corría 0.9.5 (mismatch solo en el pin `mise.toml` 0.9.3 → PR #1152, lane separada).
- `GENTLE_SHELL_PREFIX` no está en el env del pane pero sí dentro del proceso del agente (el wrapper lo setea): el bridge reporta `gentle-shell`, el server lo adopta en el snapshot.
- Probes del bridge por archivo (`/tmp/herdr-bridge-probe.log`, ya removidos): `session_start` tui + `hasFile/hasId` true, `sendState`/`reportSession` resuelven sin throw, socket `connect` ok.

## Open threads

- ¿Expone 0.9.6+ `agent_session` en `api snapshot`? Si sí, la rama nativa revive sin cambios (el plugin ya la lee primero).
- Cross-wire residual del store-guess con cwd compartido (mtime ≠ orden de panes): preferible a sesión nueva, pero documentado como riesgo (`Risk: item 6`).
- `doas -n crictl` con regla instalada sigue pidiendo auth (¿falta `include` en `doas.conf`? — ver postmortem §7).
