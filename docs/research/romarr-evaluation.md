# ROMarr — esqueleto de evaluación en sandbox

Status: Research — **evaluación pendiente en sandbox** (`docs/romarr-over-gamarr`, base `forgejo/main@65d27ce4`). Spec: `odd/tasks/romarr-over-gamarr.md` S6.
Este documento es **esqueleto, no resultado**: fija qué es ROMarr según su propio proyecto, qué se espera de él en el contrato SDRL y **cómo se va a medir**. Nada acá está medido en este host; las preguntas de §4 están sin responder a propósito. Sin MATERIAL secreto.

Nota de lectura: ROMarr reemplaza a Gamarr como referencia viva del contrato (`docs/conventions/acquisition-sdrl.md` §5). Gamarr quedó como registro histórico del primer candidato rechazado (`docs/research/gamarr-evaluation.md`) y nunca se integró, así que este reemplazo no toca código.

## 1. Qué es ROMarr (lo que declara el proyecto, no lo medido)

Gestor self-hosted de adquisición y organización de ROMs del ecosistema **RomM**. Lo de abajo es lectura del proyecto (README, repo, imagen publicada), no una medición:

| Dato | Valor |
|---|---|
| Repositorio | `github.com/BlizzHacker/romarr` (upstream, no es nuestro árbol) |
| Licencia | MIT |
| Imagen | `ghcr.io/blizzhacker/romarr` |
| Rol en el ecosistema | gestor de adquisición/organización que convive con **RomM** como catálogo/lector |
| Fuentes | plugins de **ROM Hub** + config de `sources` |
| Transporte | clientes torrent/NZB/Usenet, **NNTP embebido** (sin cliente aparte) |
| Verificación | por **DAT** vía **igir** |
| Interfaz de agente | **conector MCP** |
| Import | `IMPORT_MODE` con `hardlink` y `move` |

Las cuatro propiedades que interesan al contrato: **registry de fuentes como config**, **búsqueda interactiva con scores y razones**, **transporte separado del descubrimiento**, e **import con hardlink disponible**.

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

**Lo que la hipótesis no dice.** No afirma que ROMarr sea seguro, mantenible ni que arranque sin red: eso es exactamente lo que mide §4. Tampoco afirma cobertura de plataformas, calidad de DAT ni que su verificación por igir sea equivalente a la del engine.

## 3. Protocolo de evaluación en sandbox (a ejecutar, no ejecutado)

Mismo molde que la evaluación histórica, por dos razones: es comparable fila por fila, y ya demostró que se puede medir sin cruzar la línea del cableado operativo.

Piso de ejecución:

- **Podman rootless, `--network none`.** `k3d` no aplica: pide daemon de Docker y este host no lo tiene (precedente medido en `gamarr-evaluation.md` §2).
- **Scratch bajo `mktemp -d`**, fuera del repo. Semillas plantadas **antes** de arrancar, con hash de cada archivo (biblioteca existente, un `.m3u`, un archivo del vault, un candidato en `incoming/`) para poder comparar antes/después.
- **Pool de variables declarado, sin valores reales**: API key de mentira, clientes de descarga apuntando a `127.0.0.1:1`, ninguna credencial de qBittorrent/Usenet real y ningún indexer con API key viva.
- **Cero interacción con el corpus real**: nada de `media/games`, nada de `~/roms` del operador.

Tabla de preguntas. La columna «qué lo refutaría» existe para que ninguna medición se lea como aprobación por defecto:

| # | Pregunta | Cómo se mide | Qué resultado lo refutaría |
|---|---|---|---|
| 1 | ¿Toca archivos preexistentes? | `sha256sum` de las semillas antes y después | un solo hash distinto, o un rename sobre algo que no creó |
| 2 | ¿Dónde escribe? | inventario del scratch + del data dir del contenedor | escritura en `roms/`, en `vault/` o fuera de su data dir |
| 3 | ¿Arranca sin red? | logs de arranque con `--network none` | crash, bucle de reintento o dependencia de DNS para levantar |
| 4 | ¿Qué fuentes trae habilitadas de fábrica? | listado de `sources` del servicio recién creado | fuentes que distribuyen obras sin autorización con `enabled=true` |
| 5 | ¿Qué hace una búsqueda sin red? | una búsqueda por título contra el registry vacío | resultados inventados, o error en vez de lista vacía |
| 6 | ¿Cómo se comporta `IMPORT_MODE`? | import de un candidato plantado, en `hardlink` y en `move` | `move` como default; hardlink que copia de verdad (inodo distinto) |
| 7 | ¿Superficie de API? | conteo y lista de endpoints; mirar si hay **import manual** por API | ausencia de import por API (limita el test, como pasó con Gamarr) |
| 8 | ¿Verificación por DAT (igir)? | un DAT mínimo con un archivo que matchea y otro que no | aceptar el mismatch; o un «verified» sin hash reproducible |
| 9 | ¿Conector MCP? | presencia, herramientas expuestas, si escribe o sólo lee | herramientas MCP con capacidad de escritura sobre la biblioteca |
| 10 | ¿Bus factor? | autor(es), último commit, issues abiertas, releases | mono-autor sin releases ni forks, con credenciales de descarga en el contenedor |

Cierre del experimento, igual que en el histórico: contenedor y scratch borrados, y la evidencia (hashes, endpoints, logs) queda en este documento — nunca el contenido de un archivo de la biblioteca.

## 4. Lo que el sandbox no decide

- **La fuente de bytes de juego.** Habilitar una fuente que distribuye obras sin autorización es cableado operativo, no medición (`gamarr-evaluation.md` §5). El sandbox mide comportamiento degradado, respeto de lo ajeno y forma de la superficie; no mide una descarga real.
- **La aprobación.** Un resultado técnicamente sólido habilita a *proponer* la integración; la decisión de habilitar fuentes y apuntar salidas al corpus es del operador.
- **La promoción de `verified/` a `media/games`.** Sigue siendo del writer único (ADR-129 §2), integre quien integre.

## 5. Estado y huecos declarados

- **No hay resultados.** Este documento se publica como **evaluación pendiente en sandbox**; su lane propia es la que lo llena.
- **La lectura de §1 no es verificación.** Si la imagen publicada y el repo divergen, manda la medición, no esta tabla.
- **La comparación con Gamarr es de forma, no de veredicto.** Que ROMarr tenga más piezas que Gamarr no lo hace correcto: el veredicto de §3 es por fila.
- **El conector MCP no está evaluado en ningún grado.** Se nombra porque cambia la superficie de integración (un agente podría operarlo), y por eso su fila pregunta si escribe o sólo lee.

## 6. Referencias

- `docs/conventions/acquisition-sdrl.md` §2-§5 — las siete sub-funciones y por qué la referencia es sólo forma.
- `docs/guides/sdrl-ingest-pipeline.md` §3-§4 — writer único, `verified/` y la regla de `hardlink`.
- `docs/research/gamarr-evaluation.md` — el molde de evaluación y el registro histórico del candidato rechazado (mono-autor, superficie más débil).
- `docs/adr/129-arr-stack-games-leg.md` §2 — escritor único de `media/games`.
- `docs/research/videogames-lane.md` §5 — por qué la lane DAT es primaria y el tracker no.
