# ODD ROMarr — registro único de huecos restantes (T6)

Status: cierre documentado del ODD (2026-11-19). SSOT: [plan ROMarr as-code](../../odd/tasks/romarr-as-code-plan.md). Contexto: [evaluación en sandbox](romarr-evaluation.md) (T1) y [research de Magnet/Torrenting](romarr-torrent-sources.md) (T0). Sin MATERIAL secreto.

**Convención de lectura.** Cada fila nombra una cosa que **no se midió, no se ejecutó o no se decidió**, y la acción concreta que la cerraría. No hay resultados inferidos: un 404 observado en rutas sin versión no es ausencia de `/api/v1/...`; un fixture sintético no es un DAT real; una clase representable en política no es una fuente habilitada. Los dos incidentes ya reparados (Forgejo y CI) se registran como historia cerrada, no como trabajo pendiente de código.

Las entregas T0-T5 están mergeadas y el post-merge en `forgejo/main@ac455503c` dejó 323 tests OK. Eso cierra las lanes, **no** el ideal point: la selección de fuentes y la existencia de bytes verificados siguen dependiendo del operador (§Global).

## T0 — research de fuentes Magnet/Torrenting

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| Sin validación en una instancia ROMarr live: la taxonomía (indexers, download clients, ROM Hub, library backends) y el flujo de alta salen de la documentación oficial, no de un despliegue operado. | Repetir el alta en una instancia controlada con política del operador y observar búsqueda, cliente de descarga, cola e import. |
| Sin bytes con copyright reales: no se bajó ningún título ni se probó un magnet/torrent concreto. | Ejecutar el flujo end-to-end con material propio o adquirido y su DAT, sólo bajo decisión registrada del operador. |
| No hay tracker, dominio ni fuente recomendada por el agente; es una propiedad del sistema (S4/S5), no un hallazgo de falta de opciones. | Que el operador aplique el filtro de proveedores y registre la fuente; el agente presenta el filtro y no tildea filas. |

## T1 — evaluación en sandbox

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| La superficie `/api/v1/...` que documenta el upstream quedó **sin medir**: los probes usaron rutas sin prefijo de versión (`/api/health`, `/api/roms`, …). | Probar las rutas versionadas (incluido `/api/v1/openapi.json`) con `X-Api-Key` y registrar códigos y cuerpo observado. |
| Conector MCP de ROMarr **sin medir en ningún grado**; se nombra porque un agente podría operarlo, no como evidencia. | Ejecutarlo en sandbox controlado y medir qué lee, qué escribe y con qué permisos. |
| Bus factor del proyecto **sin medir**. | Recoger evidencia de actividad y mantenedores del upstream con método y fecha, sin inferir salud de una lectura de README. |
| Verificación propia de ROMarr por DAT/igir **sin medir**; no se adoptó como segunda verdad frente al `verify` del engine. | Pasar un volcado conocido por ROMarr y comparar el resultado con la verificación DAT del engine sobre los mismos bytes. |
| `IMPORT_MODE` (`hardlink` frente a `move`) **sin medir**; la regla de preservar el seeding viene de la documentación y del precedente Gamarr, no de un probe de ROMarr. | Medir ambos modos con archivos sintéticos y comparar inodo/dispositivo y supervivencia del original. |
| Manual Import quedó establecido como **flujo de UI**, no como endpoint: `GET /api/manual-import` → 404 y la afirmación anterior de import por API fue retractada. | Recorrer el flujo de UI (`/downloads` → scan → revisión de plataforma/DAT → Import → History) en una instancia controlada y capturar la evidencia, sin reintroducir un API inexistente. |
| Sin instancia live ni corpus real: el sandbox fue Podman rootless `--network none` con semillas sintéticas. | Repetir las preguntas relevantes contra un despliegue real una vez exista decisión de fuente y material legítimo. |

## T2 — config as-code

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| Las variables de conexión siembran **sólo el primer arranque**; no se observó el comportamiento en arranques posteriores ni quién manda entonces. | Levantar una instancia desechable, sembrar variables sintéticas y comparar config antes/después de reinicios. |
| La semántica real de los campos de `/config/romarr.json` está **sin medir**: no se distinguió qué es seed-only y qué es estado mutado por la UI. | Comparar el archivo real tras seed y tras mutaciones de UI, y documentar el mapa de campos con evidencia. |
| El applier no se ejecutó contra ROMarr live: [romarr-apply](../guides/romarr-config-as-code.md) se probó offline con un `romarr.json` sintético en tempdir (backup, `--check`, readback). | Ejecutarlo sobre un config dir real de una instancia desechable y verificar drift detectado, backup y readback. |
| Los secretos son **sólo nombres de variables de entorno** en `config/arr-stack/romarr/profile.json`; no se validó cableado OpenBao/ExternalSecret en esta lane. | Cablear OpenBao/ESO en un namespace controlado y probar la inyección por efecto en un pod nacido después del cambio, sin imprimir valores. |

## T3 — bridge SDRL ↔ ROMarr

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| No hay import por API de ROMarr **medido**: [el bridge](../guides/sdrl-romarr-bridge.md) lee el directorio de staging y no llama al servicio. | Medir el endpoint de import que exista en la superficie versionada y decidir explícitamente si se integra; el bridge sigue siendo de archivos. |
| No hay bytes con copyright reales en `/downloads/rom-hub`: las pruebas usan artefactos sintéticos. | Procesar un volcado propio con su DAT desde staging hasta `verified/` y conservar la procedencia. |
| Hardlink entre filesystems distinto **no probado en almacenamiento real**; la cobertura offline incluye el fallback a copia. | Ejecutar el bridge con staging y destino en montajes/PVC reales distintos y comparar dispositivo + inodo y supervivencia del original. |
| Sin validación en cluster live: no se ejercitaron Flux, Helm ni Kubernetes. | Repetir el flujo en una lane k3d descartable y verificar el efecto en la API y en `verified/`. |
| La identidad DAT es **sólo fixture sintética**; no se contrastó contra un DAT Redump/No-Intro real. | Verificar size + CRC32 de un volcado legítimo contra el DAT correspondiente antes de cualquier conversión. |

## T4 — política de fuentes

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| Ninguna fuente concreta del operador registrada: [el catálogo](../../config/arr-stack/romarr/source-allowlist.json) y [la política](../conventions/romarr-source-policy.md) tienen endpoints de clase (`class://…`), no un proveedor. | Que el operador registre clase, endpoint concreto, motivo y fecha; la clase `magnet`/`torrent` sigue deshabilitada para RE1 hasta esa decisión. |
| Ningún plugin de ROM Hub pinned a `repo@ref`; la entrada `plugin-id` es un placeholder. | Elegir repositorio y ref inmutable y pinnearlos en política antes de habilitar el plugin. |
| Instalación de ROM Hub y seccomp **sin verificación live**: `seccomp_required: true` y `allow_unsandboxed_plugins: false` son declaraciones de política. | Instalar un plugin en instancia desechable y comprobar que el filtro seccomp opera y que `ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` no se usa en producción. |
| FlareSolverr queda como **decisión separada y sin decidir** (`"separate_decision"`). | Que el operador decida URL, cookies y ciclo de vida como acto propio, sin habilitarlo por instalar un plugin. |
| La política **no autoriza bytes**: una verificación DAT demuestra identidad, no derecho de distribución. | Mantener la decisión de clase y grantor por título/fuente; ninguna fila del catálogo sustituye esa autorización. |

## T5 — selector de bytes-source

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| El [selector](../guides/bytes-source-selector.md) **sólo informa una decisión**: imprime clases y `selected_class`, sin verificar ni publicar nada. | Entregar la selección al bridge de T3 con la política explícita y verificar el artefacto promovido a `verified/`. |
| El DAT y `Engine.promote` aguas abajo son T3, no una acción del selector. | Ejecutar ese tramo con bytes reales; el selector no gana una función de writer. |
| Sin llamada a la API de ROMarr; la superficie `/api/v1/...` sigue sin medir. | Medirla por separado y añadir un adaptador explícito si se decide integrar el servicio. |
| RE1 es **fixture de nombre**, no bytes reales con copyright. | Usar un volcado propio o copia adquirida con su DAT y su decisión de política registrada. |
| Sin validación en cluster live: CLI offline con política sintética en tempdir. | Repetir la selección con la política real del repo en una lane k3d y comprobar el handoff aguas abajo. |
| Ningún tracker o dominio precargado **por diseño**; las clases `magnet`/`torrent` se muestran deshabilitadas. | Que el operador registre una fuente concreta bajo los cinco gates; el agente no elige dominios ni genera magnets. |

## T6 — cierre (parent)

| Hueco / hecho (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| Incidente de Forgejo: recuperación de la DB y ref corrupto `refs/pull/734/head`; **reparado administrativamente** antes de reanudar publicaciones. | Nada pendiente: queda registrado como historia; sólo se reabriría si el ref vuelve a fallar. |
| CI run 1254: job `L2+L3 render once` roto por flake de runner/checkout, **no por contenido**; rerun en verde. | Nada pendiente: el diagnóstico y el rerun green cierran el incidente; no se cambió el gate. |
| Sin ejecución live post-merge de un emulador con un juego real. | Abrir el artefacto verificado en DuckStation (`own_media`) o Proton (`purchase`) y capturar la evidencia de arranque. |

## Global — condición del ideal point

| Hueco (no medido / no ejecutado) | Qué lo cerraría |
| --- | --- |
| El ideal point (elegir RE1, ver clases de fuente, habilitar una, obtener bytes verificados y abrir el juego) **sólo es alcanzable cuando el operador registra fuentes concretas y existen bytes reales**. Hoy están la política, el selector y el bridge; faltan la decisión y el material. | Decisión del operador + bytes legítimos + DAT real + verificación y promoción + arranque en emulador, medidos en conjunto. |
| El host **no tiene lectora/dumper óptico ni corpus `~/roms`**. | Incorporar el hardware y el material propio del operador; ninguna lane de documentación los sustituye. |
| Cero bundles, licencias, claves o URLs de fuentes concretas: la salida observable es la selección de clases, no la existencia de un tracker. | No hay tarea del agente aquí: cualquier habilitación es un acto del operador con su motivo registrado. |

## Referencias

- [Plan SSOT del ODD](../../odd/tasks/romarr-as-code-plan.md) — specs S1-S9, tasks T0-T6 y log de cierre.
- [Evaluación en sandbox](romarr-evaluation.md) — mediciones reales y la retractación del import por API.
- [Research Magnet/Torrenting](romarr-torrent-sources.md) — taxonomía, credenciales y por qué un magnet no auto-admite RE1.
- [Config as-code](../guides/romarr-config-as-code.md), [bridge](../guides/sdrl-romarr-bridge.md), [selector](../guides/bytes-source-selector.md) y [política de fuentes](../conventions/romarr-source-policy.md) — entregas T2-T5 y sus propios límites.
- [Contrato SDRL](../conventions/acquisition-sdrl.md) §5 — ROMarr como referencia de forma, nunca dependencia del camino de adquisición.
