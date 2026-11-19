# ROMarr — evaluación en sandbox (resultados medidos)

Status: Research medido el 2026-11-19 (T1 del ODD ROMarr as-code). Spec: S7 del plan ROMarr as-code (SSOT en el worktree `~/workspaces/homelab.docs-romarr-as-code-plan`, espejo Engram #1939/#1940). Evidencia cruda: probes de sandbox registrados en Engram #1932 (probe 1) y #1937 (probe 2). Sin MATERIAL secreto.

Este documento deja de ser esqueleto: conserva la hipótesis y el protocolo originales y agrega **lo que se midió**, **lo que se corrigió** y **lo que sigue sin medir**. Nada de acá habilita una fuente de bytes ni autoriza una descarga; eso sigue siendo decisión del operador (S5).

Nota de lectura: ROMarr reemplaza a Gamarr como referencia viva del contrato (`docs/conventions/acquisition-sdrl.md` §5). Gamarr quedó como registro histórico del primer candidato rechazado (`docs/research/gamarr-evaluation.md`) y nunca se integró, así que este reemplazo no toca código.

## 1. Qué es ROMarr (lo que declara el proyecto, no lo medido)

Gestor self-hosted de adquisición y organización de ROMs del ecosistema **RomM**. Lo de abajo es lectura del proyecto (README, repo, imagen publicada), no una medición:

| Dato | Valor |
|---|---|
| Repositorio | `github.com/BlizzHacker/romarr` (upstream, no es nuestro árbol) |
| Licencia | MIT |
| Imagen | `ghcr.io/blizzhacker/romarr` |
| Rol en el ecosistema | gestor de adquisición/organización que convive con **RomM** como catálogo/lector |
| Fuentes | plugins de **ROM Hub** + config de `sources` (indexers Prowlarr/Torznab/Newznab/RSS torrent) |
| Transporte | clientes torrent/NZB/Usenet, **NNTP embebido** (sin cliente aparte) |
| Verificación | por **DAT** vía **igir** |
| Interfaz de agente | **conector MCP** (`Hub → Library Shell → AI agents`) |
| Import | `IMPORT_MODE` con `hardlink` y `move`; **Manual Import** es flujo de UI |
| API | el upstream documenta rutas bajo `/api/v1/` (incluye `/api/v1/openapi.json`) |

Las cuatro propiedades que interesan al contrato: **registry de fuentes como config**, **búsqueda interactiva con scores y razones**, **transporte separado del descubrimiento**, e **import con hardlink disponible**. La taxonomía completa de fuentes Magnet/Torrenting y el modelo de credenciales viven en el documento de research de T0 (lane `docs/romarr-torrent-sources-research`), que se mergea por separado.

## 2. Hipótesis de integración

La hipótesis, a refutar o confirmar en §4: **ROMarr cubre la mitad de descubrimiento y transporte del contrato SDRL** —`resolve` y `fetch` de `docs/conventions/acquisition-sdrl.md` §2, más el scoring de candidatos de §3— y **el engine conserva las sub-funciones que son autoridad**: `admit` (procedencia + `enabled`), `verify` (hash propio + DAT), `promote` (atomicidad y `link(2)`), `record` (`manifest.jsonl`) y `enrichment` (inbox post-verificación).

La razón de partir ahí no es preferencia: §4 del contrato exige que `admit` se implemente **una sola vez** (`scripts/rom-acquire.py`), y §2 asigna `verify`/`promote` al engine. Un ROMarr que verificara por su cuenta sería una segunda verdad sobre la misma pregunta, no una mejora de la primera.

| Pieza de ROMarr | Sub-función que informa | Qué se gana | Qué **no** se delega |
|---|---|---|---|
| Registry de fuentes (plugins ROM Hub + `sources`) | `resolve`, y la admisión como config | fuentes declaradas, no cableadas | la entrada `enabled` sigue siendo nuestra (§4) |
| Búsqueda interactiva con scores y razones | `resolve` → `Candidate[]` | candidato con porqué visible | la procedencia (`source_type`, `grantor`) sigue siendo nuestra |
| Source plugins (parser de listings) | `resolve` / `fetch` | una fuente nueva sin tocar el engine | escribir bytes fuera de `destination` |
| Resolver de transporte (torrent/NZB/Usenet, NNTP) | `fetch` | transporte sin integrar cliente propio | el hash medido después de escribir |
| Scoring | orden de candidatos | prioridad explícita, no implícita | admisión: ordenar no es admitir |
| Handoff (cola + download clients) | `fetch` | el corte entre decidir y bajar | la decisión de publicar |
| Import & organize (`IMPORT_MODE`) | `promote` | `hardlink` como modo soportado | `move`, prohibido para lo que sigue sembrando (pipeline §4) |

**Frontera ADR-129 §2, no negociable en la hipótesis.** En la pata juegos el único writer de `media/games` es el gestor DAT. Si ROMarr se integra, su biblioteca apunta a **su propio directorio** o a `verified/` —nunca a `media/games`—, y publicar sigue siendo un acto del writer único. Es la misma colisión que Gamarr tenía (`gamarr-evaluation.md` §6, colisión 1) y la razón por la que la integración se evalúa como *referencia + servicio lateral*, no como reemplazo del engine.

**Lo que la hipótesis no dice.** No afirma que ROMarr sea seguro, mantenible ni que arranque sin red: eso es exactamente lo que mide §3. Tampoco afirma cobertura de plataformas, calidad de DAT ni que su verificación por igir sea equivalente a la del engine.

## 3. Protocolo de evaluación en sandbox (ejecutado)

Mismo molde que la evaluación histórica, por dos razones: es comparable fila por fila, y ya demostró que se puede medir sin cruzar la línea del cableado operativo.

Piso de ejecución:

- **Podman rootless, `--network none`.** `k3d` no aplica: pide daemon de Docker y este host no lo tiene (precedente medido en `gamarr-evaluation.md` §2).
- **Scratch bajo `mktemp -d`**, fuera del repo. Semillas plantadas **antes** de arrancar, con hash de cada archivo (biblioteca existente, un `.m3u`, un archivo del vault, un candidato en `incoming/`) para poder comparar antes/después.
- **Pool de variables declarado, sin valores reales**: API key de mentira, clientes de descarga apuntando a `127.0.0.1:1`, ninguna credencial de qBittorrent/Usenet real y ningún indexer con API key viva.
- **Cero interacción con el corpus real**: nada de `media/games`, nada de `~/roms` del operador.

### 3.1 Resultados por fila

| # | Pregunta | Resultado medido | Veredicto |
|---|---|---|---|
| 1 | ¿Toca archivos preexistentes? | Probe 1: los 4 hashes de semilla siguen iguales después del arranque; cero archivos nuevos en el mount | **Pasa** en arranque sin library poblada; no cubre un import real |
| 2 | ¿Dónde escribe? | Sólo su estado/config dentro del data dir; ninguna escritura en `roms/`, `vault/` ni fuera del mount | **Pasa** con el alcance medido |
| 3 | ¿Arranca sin red? | Sí: ROMarr escucha en `6868`, loop de refresh de biblioteca estable, sin DNS ni reintentos de red | **Pasa** |
| 4 | ¿Qué fuentes trae habilitadas de fábrica? | `/api/health` reporta `prowlarr:false`, `romm:true`, `library:true`; el probe no encontró registry con fuentes de distribución habilitadas | **Sin hallazgo**; no equivale a auditoría del registry completo |
| 5 | ¿Qué hace una búsqueda sin red? | `/api/search` con `{"game":...}` → 400 `http(s) URL required`: exige URL http(s), no título; con registry vacío no hay resultados inventados | **Pasa** para el caso medido; el search por título no es API observada |
| 6 | ¿Cómo se comporta `IMPORT_MODE`? | **No medido**. El primer borrador afirmó un import por API con bytes idénticos; era falso: `GET /api/manual-import` → 404 y no se ejecutó ningún POST | **Gap**; ver corrección en §3.2 |
| 7 | ¿Superficie de API? | Rutas **sin versión** medidas: `/api/health` 200 público, `/api/roms` 200 paginado (`items/total/page/size/pages`), `/api/queue` 200 `[]`; `/api/manual-import`, `/api/plugins`, `/api/settings`, `/api/sources`, `/api/system/status`, `/api/games`, `/api/libraries` → 404; `openapi.json` no encontrado en las rutas probadas | **Medido con salvedad**: las rutas `/api/v1/...` que documenta el upstream **no fueron probadas** (§3.3) |
| 8 | ¿Verificación por DAT (igir)? | **No medido** en este sandbox; el repo sí tiene DAT propios (`sdrl_dats.py`) y el pipeline exige `VERIFIED` antes de `promote` | **Gap**; no se adopta la verificación de ROMarr como segunda verdad |
| 9 | ¿Conector MCP? | **No medido**; se nombra porque un agente podría operarlo, no como evidencia | **Gap** |
| 10 | ¿Bus factor? | **No medido** en este sandbox | **Gap** |

### 3.2 Corrección de alcance: Manual Import

La documentación oficial describe **Manual Import como flujo de UI**: copiar un archivo que el operador tiene derecho a usar a `/downloads`, abrir Manual Import, escanear, revisar plataforma y resultado DAT, pulsar Import y verificar en History/destino. No es un endpoint medido. El registro anterior que decía `POST /api/manual-import` → 200 y library refresh a 3 juegos con bytes idénticos **está retractado**: no hubo tal medición. Lo que sí se midió fue `GET /api/manual-import` → 404 y, en el probe 2, que la library refresh reconoció los 2 archivos sintéticos plantados en `/roms` como 2 juegos.

### 3.3 Salvedad `/api/v1/`: lo que el upstream documenta y el probe no cubrió

Los probes usaron rutas **sin prefijo de versión** (`/api/health`, `/api/roms`, …). La documentación oficial publicada después describe la API bajo `/api/v1/`: `/api/v1/openapi.json`, `/api/v1/game`, `/api/v1/downloadclient/schema`, `/api/v1/system/status`, `/api/v1/system/apikey`, `POST /api/v1/setup` (sólo mientras la instalación está sin reclamar). Por lo tanto:

- Los 404 de la tabla §3.1 son **válidos para las rutas sin versión probadas**, no una afirmación de que ROMarr carece de esos endpoints.
- «Sin `openapi.json`» significa **no encontrado en las rutas probadas**; `/api/v1/openapi.json` queda como hueco explícito, no como ausencia demostrada.
- Esta salvedad no cambia el veredicto de integración: la conclusión no depende de un endpoint de import.

### 3.4 Auth observada

| Entrada | Resultado |
|---|---|
| `ROMARR_PASSWORD` | Fija la password de la UI; `/api/*` sigue devolviendo 401 sin credencial de API |
| `ROMARR_API_KEY` | Habilita la API; el probe la envió como header `X-Api-Key` ( Bearer y `?apikey=` están documentados por el upstream) |
| `/api/health` | Público; cuerpo observado con `ok`, `prowlarr:false`, `romm:true`, `library:true`, `library_path:"/roms"`, `libraries:[...]` |

Consistente con la doc oficial: la password pertenece a la sesión interactiva y la clave de API es la credencial de scripts; no se registraron valores reales.

### 3.5 Cierre del experimento

Contenedor y scratch removidos. Quedó un directorio root-owned en `/tmp` que requirió limpieza con `doas` autorizada por el operador; ningún dato del repo ni del corpus real fue tocado.

## 4. Lo que el sandbox no decide

- **La fuente de bytes de juego.** Habilitar una fuente que distribuye obras sin autorización es cableado operativo, no medición (`gamarr-evaluation.md` §5). El sandbox mide comportamiento degradado, respeto de lo ajeno y forma de la superficie; no mide una descarga real.
- **La aprobación.** Un resultado técnicamente sólido habilita a *proponer* la integración; la decisión de habilitar fuentes y apuntar salidas al corpus es del operador.
- **La promoción de `verified/` a `media/games`.** Sigue siendo del writer único (ADR-129 §2), integre quien integre.
- **La superficie versionada, el import, el DAT propio, MCP y el bus factor.** Quedan como gaps medibles en una siguiente lane, no como aprobaciones implícitas.

## 5. Estado y huecos declarados

- **Resultados sí existen** para arranque offline, respeto de semillas, library scan de `/roms`, auth y superficie no versionada (§3.1, §3.4).
- **La lectura de §1 no es verificación.** Si la imagen publicada y el repo divergen, manda la medición, no esa tabla.
- **La comparación con Gamarr es de forma, no de veredicto.** Que ROMarr tenga más piezas que Gamarr no lo hace correcto: el veredicto de §3 es por fila.
- **El conector MCP no está evaluado en ningún grado.** Se nombra porque cambia la superficie de integración (un agente podría operarlo), y por eso su fila pregunta si escribe o sólo lee.
- **Conclusión de integración:** config-as-code + library-directory bridge, **no** un `SourceDriver` drop-in. La biblioteca de ROMarr apunta a su propio directorio o a `verified/`; nunca a `media/games`. El staging de plugins/download clients queda en `/downloads/rom-hub` para el bridge de T3.

## 6. Referencias

- `docs/conventions/acquisition-sdrl.md` §2-§5 — las siete sub-funciones y por qué la referencia es sólo forma.
- `docs/guides/sdrl-ingest-pipeline.md` §3-§4 — writer único, `verified/` y la regla de `hardlink`.
- `docs/research/gamarr-evaluation.md` — el molde de evaluación y el registro histórico del candidato rechazado (mono-autor, superficie más débil).
- T0 (`docs/romarr-torrent-sources-research`, PR separado): taxonomía de fuentes Magnet/Torrenting, credenciales y por qué un magnet no auto-admite RE1.
- `docs/adr/129-arr-stack-games-leg.md` §2 — escritor único de `media/games`.
- `docs/research/videogames-lane.md` §5 — por qué la lane DAT es primaria y el tracker no.
- Upstream: [README](https://github.com/BlizzHacker/romarr/blob/main/README.md), [GETTING-STARTED](https://github.com/BlizzHacker/romarr/blob/main/docs/GETTING-STARTED.md), [PLUGINS](https://github.com/BlizzHacker/romarr/blob/main/docs/PLUGINS.md), [INSTALL](https://github.com/BlizzHacker/romarr/blob/main/docs/INSTALL.md).
