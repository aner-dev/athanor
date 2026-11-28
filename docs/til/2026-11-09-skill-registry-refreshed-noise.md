# TIL: "Skill registry refreshed" 2-3 veces por request no es un loop — son los 2 avisos de arranque de gentle-pi 4.7.0

- **Date:** 2026-11-09
- **Context:** en `gentle-shell` aparecía `Skill registry refreshed (40 skills)` 2 o 3 veces por request. Parecía un watcher regenerando en loop. Se investigó contra el código instalado de `gentle-pi@4.7.0` (`extensions/skill-registry.ts`) y contra machine-data del worktree (`homelab.feat-headscale-setup`, branch `feat/headscale-setup`, 40 skills resueltos).

## Lo que confundía

El mismo string sale de **tres emisores distintos**, así que "verlo 3 veces" no significa "regeneró 3 veces por un loop":

1. `session_start` → `regenerate()` diferido (`SR:887`, defer `SR:930-933`, notify `SR:904-908`). Corre una vez por sesión con `lastResolvedSkills = []`, así que contra un cache previo de 40 skills siempre da miss → avisa.
2. `before_agent_start` → `applyResolvedSkillsUpdate` (notify `SR:967-971`). Corre **una vez por agent run**. Es nuevo en 4.7.0: en 4.6.0 solo había 2 notifies (`:677` y `:769`) y no existía este handler. Suma el segundo aviso pegado al primer request.
3. Watcher `refresh()` (notify `SR:808-810`): `fs.watch(recursive:true)` por dir (`SR:820`) + `setInterval(refresh, 2000)` (`SR:835`, `WATCH_FALLBACK_POLL_MS = 2_000`), debounce 500 ms (`WATCH_DEBOUNCE_MS`, `SR:27`).

Además el fingerprint que decide `regenerated=true/false` (`SR:615-695`, `fingerprint()` en `SR:409-437`) incluye **`mtimeMs` por archivo** (`` `${file}:${mtimeMs}:${size}:${sha1}` ``, `SR:430`) y deja `resolvedLines` **sin ordenar** (`SR:408-418` vs `fileLines.sort()` en `SR:436`). O sea: un `touch` o un reordenamiento del set resuelto entre tipos de run dispara rewrite + toast aunque los bytes sean idénticos.

## La sorpresa (medida, no teorizada)

En idle y durante un request de prueba, **no hubo ninguna regeneración**:

- `cat .atl/.skill-registry.cache.json` → `{"fingerprint": "18a06cd17c4c8305a995de16714fe66821dde04f"}` (estable entre sesiones).
- Registry: 40 skills, `Last updated: 2026-11-09 10:58:39`, `md5 d844dfbf1c74d0e2bc8d7f0ef050ceeb` idéntico antes/después de 4 s.
- `while true; do stat -c '%y %s %n' .atl/skill-registry.md .atl/.skill-registry.cache.json; sleep 1; done` → mtime congelado en `10:58:39` durante todo el muestreo.
- `timeout 20/30 inotifywait -m -e modify,create,moved_to .atl/` → vacío (cero writes; `-m` queda colgado por diseño hasta que `timeout` lo mata).
- `ping` de prueba mandado con el watch corriendo: **sin writes y sin toast**.

Conclusión: los 2 avisos de arranque son esperables en 4.7.0 y el estado estable es silencioso. Lo anormal sería toast por request **sin** writes (re-emisión de UI) o writes en cada request (fingerprint inestable).

## Qué hacer la próxima vez

Test de dos paneles para discriminar, en el root del worktree:

```zsh
# panel 1: mirar writes solo durante UN request (corta solo por timeout)
timeout 30 inotifywait -m -e modify,create,moved_to .atl/
# panel 2, mientras corre: mandar un solo prompt en la sesión
```

- `MODIFY`/`CREATE` + toast → regeneró de verdad (set alternante u orden inestable).
- Toast sin writes ni cambio de `stat` → duplicación de notificación, el bug está en `ctx.ui.notify`, no en el fingerprint.
- Para atribuirlo a la extensión: `gentle-shell --no-skill-registry` (o `GENTLE_PI_NO_SKILL_REGISTRY=1`) tiene que silenciarlo por completo.
- Para probar la cláusula mtime: `touch .agents/skills/<cualquiera>/SKILL.md` → exactamente un toast, sin cambio de contenido.

Referencias de código: `WATCH_DEBOUNCE_MS = 500` (`SR:27`), `WATCH_FALLBACK_POLL_MS = 2_000` (`SR:32`), `REGISTRY_SCHEMA_VERSION = 9` (`SR:33`), flag `no-skill-registry` (`SR:34`), artefactos `.atl/skill-registry.md` (`SR:22`) + `.atl/.skill-registry.cache.json` (`SR:23`). Hijos delegados saltean todo con `GENTLE_PI_AGENTS_CHILD === "1"` (`SR:719-735`).
