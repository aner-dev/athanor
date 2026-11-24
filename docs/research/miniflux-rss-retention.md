# Research: retención de entradas RSS en Miniflux

Fecha: 2026-11-22. Estado: VEREDICTO — con los defaults upstream no hay acumulación plurianual; no programar un wipe de la DB; medir antes de decidir.
Origen: pregunta del operador (2026-11-22, §1) + evidencia de la documentación oficial de Miniflux, código de `miniflux/v2` v2.3.5 y estado local del repo (spec `odd/tasks/miniflux-rss-retention.md`, L4). Alcance: solo research; sin manifest, cluster, secretos ni mutación de datos.

## 1. Respuesta corta

**No: con los valores por defecto de Miniflux las noticias RSS no se acumulan durante años.** El archivado automático corre cada 24 horas y elimina físicamente las entradas leídas con más de 60 días y las no leídas con más de 180 días (excepto las destacadas/shared). **Un wipe semanal o mensual de la base no está justificado y sería destructivo**: destruiría estado útil sin una causa medida y, con el gap actual de Barman/copia off-site, sin forma de recuperarlo. La decisión de este research es **no crear ningún schedule de wipe**; instrumentar o muestrear el crecimiento primero y volver a evaluar con datos.

Pregunta del operador, verbatim: «¿se puede hacer un análisis de la evolución en el tiempo sobre la naturaleza de los datos de RSS? Ya que no sé si acumularé noticias a lo largo de los años si nunca se borrarán o en realidad tendríamos que hacer un wipe semanal o mensual, un schetchule del wipe de la MiniFlox DB. ¿Qué opinás?».

## 2. Camino rápido

1. Mantener los `CLEANUP_*` sin fijar: ya aplican los defaults upstream (§3).
2. Empezar un muestreo programado de tamaño de DB y conteo de entradas; hoy vmsingle no tiene series de aplicación para este job (§6).
3. Revisar el trigger de decisión —uso sostenido cerca del 50 % de 5 GiB— antes de cualquier cambio de retención. Ningún borrado se ejecuta sin autorización explícita por operación (§7).

## 3. Defaults exactos upstream

Fuente: [Miniflux configuration](https://miniflux.app/docs/configuration.html).

| Variable | Default | Efecto documentado |
| --- | --- | --- |
| `CLEANUP_ARCHIVE_READ_DAYS` | `60` | Días hasta archivar entradas leídas. |
| `CLEANUP_ARCHIVE_UNREAD_DAYS` | `180` | Días hasta archivar entradas no leídas. |
| `CLEANUP_ARCHIVE_BATCH_SIZE` | `10000` | Tamaño de lote por corrida de archivado. |
| `CLEANUP_FREQUENCY_HOURS` | `24` | Frecuencia de las tareas de limpieza. |
| `CLEANUP_REMOVE_SESSIONS_DAYS` | `30` | Días de retención de sesiones. |

La documentación dice literalmente «Set to `-1` to disable automatic archiving of read entries»: `-1` desactiva el archivado automático de entradas leídas. No hay que confundirlo con un valor por defecto. La limpieza también puede correrse una vez desde la CLI ([Miniflux CLI](https://miniflux.app/docs/cli.html)): `miniflux -run-cleanup-tasks`, descrita como «Run cleanup tasks (delete old sessions and archive old entries)». Es una corrida explícita, no un schedule nuevo.

## 4. Qué significa «archivar» (semántica física)

| Aspecto | Comportamiento upstream (v2.3.5) |
| --- | --- |
| Entradas/archivo | `ArchiveEntries` (`upstream:internal/storage/entry.go`) ejecuta `DELETE FROM entries ...` con `starred is false AND share_code=''`: **borrado físico**, no movimiento a una tabla de archivo legible. |
| Tombstones | Después del DELETE se hace `INSERT INTO entry_tombstones` para impedir que la misma entrada vuelva a importarse. La corrida de limpieza (`upstream:internal/cli/cleanup_tasks.go`) no documenta purga de tumbas. |
| Destacadas/shared | Sobreviven al archivado por el predicado `starred is false AND share_code=''`. No se borran por antigüedad. |
| Lo que queda | Las tumbas y los iconos permanecen tras el archivado de entradas; las sesiones se limpian por separado a los 30 días y los iconos huérfanos también se limpian en la tarea de limpieza. Archivar entradas **no** equivale a vaciar la DB. |
| Retención por feed | No existe. El [issue #770](https://github.com/miniflux/v2/issues/770) resume: «Today there is only one global retention policy». |
| Filtrado previo | Las reglas permiten bloquear items viejos **antes** del almacenamiento con `EntryDate=max-age:30d` ([Miniflux rules](https://miniflux.app/docs/rules.html)); es una decisión de ingest, no un reemplazo de la limpieza. |

## 5. Modelo de estado estacionario y tamaño

El modelo razonable con defaults es **≈180 días de ingest como cota superior** (las leídas se eliminan mucho antes, a los 60 días) **más destacadas/shared, tumbas, iconos y sesiones**. Es retención acotada, no historia infinita. Por eso el dimensionamiento local de 5 GiB de datos + 3 GiB de WAL se leyó como capacidad para un estado estacionario acotado, no como justificación para acumular un año de noticias.

No se encontró guía autoritativa upstream de tamaño de DB: cualquier cifra de foros o experiencias de terceros es **anécdota**, no evidencia de diseño, y no se usa para dimensionar. Tampoco existe una medición local publicada: `apps/miniflux/base/README.md` pide rechequear el tamaño después de 48 h de feeds sanos en vez de tratar 5 GiB + 3 GiB como probado. El mismo README enmarca el archivo local (full-text + OPML) como el activo *lifespan-oriented*, en línea con `docs/research/rss-reader-selection.md`: RSS es protocolo pull, no un archivo eterno dentro de la DB del lector.

## 6. Estado local y límites de la evidencia

- `apps/miniflux/base/helm-release.yaml` no define ninguna variable `CLEANUP_*`; solo `DATABASE_URL`, `METRICS_*` y las dos variables de proxy. **Aplican los defaults de la §3.** No hay retención por feed ni excepción local escrita.
- `apps/miniflux/base/README.md` documenta 5 GiB + 3 GiB (`longhorn-strict-local`, ADR-145) y el lane de backup ya cableado: payload `k8s/miniflux`, `barmanObjectStore` y `ScheduledBackup` diario. El backup `20261124T174603` fue restaurado con conteos idénticos antes del cutover; las PVCs live están en `longhorn-strict-local`.
- No hay decisión de retención específica de Miniflux en `docs/` ni en `odd/tasks/miniflux.md`; este documento es el primer registro del criterio.
- Hoy vmsingle solo tiene metadata `scrape_*` para el job `miniflux`: **no hay series de aplicación** que permitan graficar evolución de entradas o tamaño. Un estudio necesita muestreo programado de DB/conteos o instrumentación `/metrics` confirmada de extremo a extremo; `METRICS_COLLECTOR=1` en el manifest no prueba que las series existan en TSDB.

## 7. Plan de medición y triggers

Checklist — registrado antes de cualquier cambio de retención:

- [ ] Muestrear diariamente, con consultas de solo lectura, el tamaño total de la DB y por tabla relevante (`entries`, `entry_tombstones`, iconos, sesiones).
- [ ] Contar entradas totales, leídas/no leídas, destacadas y compartidas, tumbas y sesiones; fecha de la entrada más antigua aún no archivada.
- [ ] Registrar ingest diario, número de feeds y fecha/método de cada muestra para comparar series en el tiempo.
- [ ] Confirmar si `/metrics` produce series de aplicación en vmsingle; mientras no esté probado, el muestreo de DB es la única evidencia.
- [ ] Revisar el trigger: **si el uso steady-state se acerca al 50 % de 5 GiB (≈2,5 GiB) de forma sostenida**, reabrir la decisión con datos; también revisar si cambia la tasa de ingest/tumbas o si se desactiva el archivado.
- [ ] Ante cualquier delete/prune: verificar copia recuperable y obtener autorización explícita para esa operación concreta. Este documento **no autoriza** un wipe.

## 8. Doctrina aplicable

`AGENTS.md:62` exige confirmación explícita antes de borrar, podar o sobrescribir; `docs/adr/115-agent-exec-lanes.md:59` exige autorización por operación, «one grant, one operation», y prohíbe autoridad de mutación permanente. `docs/guides/storage-management.md:100,163-165,225` define Barman como el único plano de backup de Postgres y señala que un Cluster sin `barmanObjectStore` no mergea. Con ese gap abierto hoy, un wipe periódico no tendría PITR ni copia off-site: el riesgo es mayor que el supuesto ahorro. Cualquier cambio futuro de `CLEANUP_*` o de backup va por su propia lane y autorización.

## 9. Fuentes

- [Miniflux configuration](https://miniflux.app/docs/configuration.html) — defaults y sintaxis `-1`.
- [Miniflux CLI](https://miniflux.app/docs/cli.html) — `miniflux -run-cleanup-tasks`.
- [Miniflux rules](https://miniflux.app/docs/rules.html) — `EntryDate=max-age:30d`.
- [miniflux/v2 #770](https://github.com/miniflux/v2/issues/770) — política global de retención.
- Código v2.3.5 (referencias de otro repo): `upstream:internal/storage/entry.go`, `upstream:internal/cli/cleanup_tasks.go`.
- Local: `odd/tasks/miniflux-rss-retention.md`, `apps/miniflux/base/helm-release.yaml`, `apps/miniflux/base/README.md`, `docs/research/rss-reader-selection.md`, `AGENTS.md:62`, `docs/adr/115-agent-exec-lanes.md:59`, `docs/guides/storage-management.md:100,163-165,225`.
