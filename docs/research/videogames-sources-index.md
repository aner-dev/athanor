# Videojuegos — registro curado de fuentes con compuerta (R7)

Status: Research (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Spec: `odd/tasks/arr-stack-videogames.md` S10 / T14.
Instancia la compuerta R7 y los cinco planos de `docs/conventions/metadata-enrichment.md` (§3 planos, §4 reglas, §7 forma de la index) para el dominio videojuegos. **No** reescribe el protocolo: sólo nombra el dominio. Sin MATERIAL secreto.
Procedencia de cada afirmación: `docs/research/videogames-lane.md`, `docs/conventions/metadata-enrichment.md`, `docs/research/games-hardware-viability.md`. Lo que no está verificado ahí va marcado `[?] sin verificar` y se lista con su razón en §6. Este archivo es la interfaz que un agente lee **antes** de investigar; no es una lista de links. Las filas de carátulas y de fuentes de bytes agregadas el 2026-11-19 tienen procedencia de research directo sobre las URLs que el operador pasó (registradas en `odd/tasks/games-sources-r7.md` L4), no de las tres fuentes originales.

## 0. La compuerta, en una regla

Una fuente entra a este registro sólo si cumple las cuatro letras de R7:

- **(a) Une a P0 sin ambigüedad** — existe una clave de registro que la identifica y la matchea con el id de IGDB o con el manifiesto DAT.
- **(b) Su modo de acceso está documentado y tiene nombre** — API / export / dump / suscripción / HTML a mano — con su límite real declarado, no "se puede scrapear".
- **(c) Su cobertura y su era están declaradas** — qué plataformas o qué clase de título, y desde cuándo.
- **(d) Cierra un hueco con nombre** — un campo que falta y que el intent pide. "Tener más datos" no es un hueco, es una categoría.

Una fuente que falla una sola letra **no se usa**: se lista como `rechazada (x)` nombrando la letra. `degradada` no es lo mismo que `rechazada`: degradada estuvo viva, hoy se lee a mano o desde el dump ya capturado (R8, §5). La lista de admitidas sólo crece por propuesta con las cuatro letras escritas, nunca por conveniencia de una sesión.

## 1. El registro

`viva` = consultable hoy con el modo declarado. `degradada` = el modo automatizado está cerrado y sólo queda lectura a mano o el archivo. `rechazada` = falla una letra de §0.

| fuente | plano | modo de acceso | cobertura / era | hueco que cierra | estado |
|---|---|---|---|---|---|
| **IGDB** | P0 (+P1) | API REST documentada (`api-docs.igdb.com`), límite **4 rps**; credenciales de Twitch `[?]` | catálogo multi-plataforma; era `[?]` | acuña el id del dominio: sin clave de registro no hay entrada (R1) | viva |
| **Wikidata (Q-id + P5794)** | P0 respaldo | API pública; sin clave `[?]` | ítems de juego con `P5794` = id de IGDB (corrección registrada en T2 del spec) | join cruzado y desambiguación entre registros cuando la app no tiene id de IGDB | viva |
| **No-Intro** | P0 integridad | manifiesto DAT publicado: nombre + tamaño + checksum por archivo, verificación por CRC32+tamaño (`videogames-lane.md` §5.2) | cartucho; era por set, declarada por el DAT | prueba falsable de posesión de los bytes: un hash es la única afirmación que sobrevive a re-descargas y diez años de mover discos | viva |
| **Redump** | P0 integridad | idem DAT | óptico (PS1 en adelante); era por set | idem | viva |
| **MAME / FBNeo** | P0 integridad | idem DAT | arcade; era por set | idem | viva |
| **MobyGames** | P1 (créditos) + P2 | API de pago por tiers (mapeo tier↔endpoint `[?]`, la página `/info/api/` respondió 403) | créditos individuales con clasificación de rol, y créditos musicales; era `[?]` | **créditos**: el único campo del intent que ningún registro gratuito devuelve (§2) | viva (pago) |
| **ScreenScraper** | P1 | `[?] sin verificar` | arte y medios por plataforma `[?]` | P1 cuando IGDB no tiene el título: la DB de RomM se re-deriva de IGDB **o** ScreenScraper (`videogames-lane.md` §3) | viva `[?]` |
| **`gamelist.xml`** (export de RomM ≥5.4.0) | P1 local | export local, `scan.gamelist.export: true` | acotada a lo que la biblioteca ya tiene | P1 portable sin red ni API, y caché regenerable — no un activo (R2) | viva (local) |
| **GiantBomb** | P1/P2 | API **no disponible** tras la separación de Fandom (`metadata-enrichment.md` §9) | `[?]` | hueco histórico: era la vía gratuita a personas y créditos; hoy cerrado | degradada |
| **OpenCritic** | P2 | API por programa de partners (`opencritic.com/partners`); instrumento: Top Critic Average | agregado de crítica publicada; era `[?]` | consenso de crítica con instrumento declarado (R6) | viva |
| **Metacritic** | P2 | licencia comercial (Fabric Origin); sin API self-serve `[?]` | agregado de crítica y de usuario; era `[?]` | referencia de consenso histórico, sólo a mano | degradada |
| **Backloggd** | P2 / P4 | anti-bot, sin API `[?] sin verificar` | registro de usuario; era `[?]` | canon comunitario **como referencia**, no como dato | degradada |
| **Glitchwave** | P2 | prohíbe el acceso automatizado (misma política que RYM, `metadata-enrichment.md` §2) | recepción curada de nicho; era `[?]` | recepción experta-de-usuario que los agregados no dan; se lee, no se exporta | degradada |
| **HowLongToBeat** | P1 (duración) | sin API pública; rompe scrapers `[?]` | duración declarada por jugadores `[?]` | dimensión temporal por título, que ningún registro de identidad entrega | degradada |
| **Critical Distance** | P3 | HTML a mano (sin API: ningún dominio tiene API de crítica, §2) | ensayo largo y compilaciones; era `[?]` | crítica en el sentido del intent: la que piensa la obra, no la que la puntúa | viva (lectura) |
| **Kill Screen** | P3 | HTML a mano (§2); paywall/archivo `[?]` | crítica de autor; era `[?]` | idem | viva (lectura) |
| **Heterotopias** | P3 | HTML a mano (§2) | ensayo largo; era `[?]` | idem | viva (lectura) |
| **Game Studies / DiGRA** | P3 | HTML a mano (§2) | erudición del dominio y actas; era `[?]` | marco académico: interpretación con bibliografía, no recepción | viva (lectura) |
| **libretro-database** | P1 local (propuesta) | rechazada **(b)**: modo de acceso no documentado en las tres fuentes | rechazada **(c)**: cobertura y era sin declarar | candidata a tabla de nombres canónicos offline; queda como propuesta abierta, no como fuente usable | rechazada (b, c) |
| **Repacks de scene como fuente de P1** | — | rechazada **(a)**: no hay clave de registro que los una a P0 | rechazada **(d)**: no cierra un hueco con nombre, es una categoría de archivo | el archivo es el que armó el uploader: es el ruido que un corpus de estudio tiene que excluir (`videogames-lane.md` §5.2) | rechazada (a, d) |
| **`xlenore/psx-covers`** | P1 (carátulas) | URL determinista del Cover Downloader de DuckStation ≥0.1-5227: `https://raw.githubusercontent.com/xlenore/psx-covers/main/covers/default/${serial}.jpg` y variante `/covers/3d/${serial}.png`, con "Use Serial Files Name". Sin API; límite real = el archivo existe o no para ese serial | PS1/PS2 por serial; era `[?] sin verificar` (el README declara cobertura por prefijo, no rango de años). SLUS 1218/1316 (92,55 %), SLES 2261/2318 (97,54 %), SLPS 3083/3662 (84,19 %), SCES 591/616 (95,94 %), SCPS 398/518 (76,83 %); SCED 1/354 y SLED 1/236 | carátula por serial cuando IGDB o ScreenScraper no devuelven la del título: el nombre de archivo **es** la clave de registro del DAT, así que el join con P0 no necesita heurística | viva (HTTP pública) |
| **`DiogoDeMendonca/PSX-Capas`** | — | rechazada **(b)**: mismo esquema `${serial}` y el README propio apunta al repo de xlenore, sin modo diferenciado | rechazada **(c)**: cobertura por prefijo distinta (SLPS 3012/3146, SCPS 387/417, SCED 0/349, SLED 0/223) pero sin era declarada | rechazada **(d)**: no cierra un hueco nuevo; es un fork con otro barrido del mismo conjunto | rechazada (b, c, d) |
| **`duckstationbios.com`** | — | rechazada **(b)**: sitio HTML de guías; su política DMCA declara «We do not host BIOS files, game ROMs, ISOs» | rechazada **(c)**: sin cobertura ni era propias | rechazada **(d)**: el hueco de BIOS lo cierra el dump propio, no un artículo | rechazada (b, c, d) |
| **`archive.org/details/Duckstation-PS1`** | — | rechazada **(b)**: descarga directa, sin modo documentado para agente; además un APK DuckStation 0.1-4582 de 2022 | rechazada **(c)**: 6 archivos, entre ellos `SCPH7501.BIN` (524.288 B, MD5 `1e68c231d0896b7eadcad1d7d8e76129`), sin era declarada | rechazada **(a, d)**: un BIOS de consola no tiene serial de juego que lo una a P0; ADR-129 §4 ya asignó el hueco al dump propio | rechazada (a, b, c, d) |
| **GBAtemp «My PS1 Packs For DukStation»** | — | rechazada **(b)**: HTML leído a mano y carpeta de 4shared, sin límite declarado | rechazada **(c)**: packs de texturas para títulos sueltos, sin era | rechazada **(d)**: textura derivada no es un campo de identidad P0/P1 | rechazada (b, c, d) |
| **`digitalfoundry.net/games/browse?system=ps3`** | — | rechazada **(b)**: HTML de catálogo; sin API declarada | rechazada **(c)**: catálogo multi-plataforma con scores y fechas, era `[?]` | rechazada **(a, d)**: sin id de IGDB publicado y los agregados de puntaje ya están cubiertos por OpenCritic/Metacritic (§2.2) | rechazada (a, b, d) |

Conteo: **26 filas** — 14 `viva`, 5 `degradada`, 7 `rechazada`. De las vivas, cuatro son de lectura (P3), así que quedan **9 fuentes consultables por máquina**: IGDB, Wikidata, los tres DAT, MobyGames (pago), ScreenScraper `[?]`, OpenCritic (partners) y el export `gamelist.xml`. La carátula de xlenore no suma a ese número: es un template determinista de archivos que consume el emulador, no una API de enriquecimiento. Ese es el número que importa cuando alguien planifica un pipeline de enrichment.

### 1.1 Procedencia del research de 2026-11-19

No son fuentes: son las once URLs que el operador pidió evaluar. Los veredictos viven en las filas de §1 y en `videogames-pc-integration.md` §4; se listan acá para que la procedencia sea trazable sin reconstruir el prompt original.

- `https://github.com/xlenore/psx-covers` — admitida como P1 (§1).
- `https://github.com/DiogoDeMendonca/PSX-Capas` — rechazada (b, c, d).
- `https://duckstationbios.com/` — rechazada (b, c, d); es documentación, su DMCA declara no hostear BIOS.
- `https://archive.org/details/Duckstation-PS1` — rechazada (a, b, c, d); contiene `SCPH7501.BIN` y un APK obsoleto.
- `https://gbatemp.net/threads/my-ps1-packs-for-dukstation-updated-28-05-2025.668845/` — rechazada (b, c, d); texture packs en 4shared.
- `https://coolrom.com/roms/psx/38514/Crash_Bash.php` — rechazada por integridad; ver tabla de bytes.
- `https://vimm.net/vault/PS3` — rechazada por licitud pese a su DAT verificable; ver tabla de bytes.
- `https://www.romspedia.com/roms/playstation-3` — rechazada por integridad y acceso; ver tabla de bytes.
- `https://romsdl.com/es/roms/playstation-3` — rechazada por integridad y acceso; ver tabla de bytes.
- `https://romsmania.games/playstation-3/` — rechazada por integridad y acceso; ver tabla de bytes.
- `https://www.digitalfoundry.net/games/browse?system=ps3` — rechazada (a, b, d) como metadata; sirve a lo sumo para wantlist.

## 2. Los tres huecos que importan

### 2.1 Créditos — el punto débil de todo el ecosistema

El intent pide "qué director lo hizo, qué banda sonora con qué autores". Es exactamente el campo que la infraestructura no sirve: **IGDB expone sólo `involved_companies` y no tiene entidad de persona** (`metadata-enrichment.md` §9, §6), así que puede decir *qué estudio*, nunca *quién*. **MobyGames es la única fuente con créditos individuales clasificados por rol y con créditos musicales** (`mobygames.com/info/credits_classification/`), y es de pago.

Consecuencia que este dominio agrega al protocolo: los créditos son el **único campo de P1 que no es gratis de re-derivar**. Todo lo demás en P1 es caché (R2); esto se captura una vez, con procedencia (R5), y se trata como activo. Un re-scan que lo pise borra lo único que no vuelve.

Corolario para el veredicto del gestor (`videogames-lane.md` §3): RomM dueño de P0+P1 funciona para título/año/editor/carátula, **no** para autoría individual. El hueco de créditos no se cierra con software: se cierra pagando o no se cierra.

### 2.2 Recepción — los agregados son puntajes, no crítica

OpenCritic (Top Critic Average) y Metacritic son **agregados de puntaje**: dicen cuánto consenso hay, no qué se dijo. Se registran con su instrumento (R6: quién puntuó, sobre cuántos casos, cuándo, con qué método) y no se guardan (R3). Metacritic además **cobra** licencia (Fabric Origin) y su API no es self-serve `[?]`, así que no hay camino de escalado: es referencia a mano. Sin instrumento, un 94 no es un dato — es una impresión con formato de número.

### 2.3 Crítica — no existe crítica de largo formato legible por máquina

En este dominio no hay endpoint, ni catálogo, ni dump de ensayo: P3 es **HTML leído a mano**, igual que en cine, música, ciencia y literatura (`metadata-enrichment.md` §2). Por eso Critical Distance, Kill Screen, Heterotopias y Game Studies viven acá como fuentes de lectura y no como fuentes de datos, y por eso la evidencia durable de haber leído algo es `manifest.jsonl` con URL, fecha y `sha256` (R5) — no un campo en la base del gestor. Un agente que "consulta la crítica" por API está alucinando una fuente.

## 3. Modos de acceso y sus límites reales

| fuente | modo | límite real declarado | consecuencia operativa |
|---|---|---|---|
| IGDB | API REST | **4 rps**; sin entidades de persona (`involved_companies`) | sirve P0/P1 de título; no sirve autoría |
| Wikidata | API pública | sin clave `[?]` | resolver joins y desambiguar; no es barrido masivo |
| MobyGames | API de pago | tiers; mapeo tier↔endpoint no verificado (403 en `/info/api/`) | presupuesto, no scraping |
| GiantBomb | — | **API no disponible** tras la separación de Fandom | sale de la lista viva (R8) |
| OpenCritic | API de partners | programa de partners, no autoservicio | P2 con atribución, no almacenamiento |
| Metacritic | licencia comercial | Fabric Origin; sin self-serve `[?]` | referencia a mano, nunca escala |
| HowLongToBeat | sin API | rompe scrapers `[?]` | se lee; no se integra |
| Backloggd | sin API | anti-bot `[?]` | se lee; no se integra |
| Glitchwave / RYM | HTML | prohíbe acceso automatizado (§2) | archivo, no pipeline |
| DAT (No-Intro / Redump / MAME-FBNeo) | manifiesto publicado | verificación CRC32+tamaño, determinista y repetible; sin ratio, sin invite, sin seeding | forma de CronJob, no de humano (`videogames-lane.md` §5.3) |
| `gamelist.xml` | export local | depende de RomM ≥5.4.0 y de que el export siga existiendo | re-verificar antes de apostar (gap declarado en `videogames-lane.md` §8) |
| carátulas `xlenore/psx-covers` | URL template + "Use Serial Files Name" | un archivo por serial; sin API, sin rate limit declarado; la cobertura real es la del README (los prefijos SCED/SLED están casi vacíos) | no es fuente de identidad: se deriva del serial que ya dio el DAT; es caché regenerable (R2), no activo |

### Carátulas por serial — operación (P1)

DuckStation ≥0.1-5227 trae Cover Downloader propio. Se usa el template `.../covers/default/${serial}.jpg` (o `/covers/3d/${serial}.png`) y se activa **"Use Serial Files Name"**; el nombre de archivo queda igual al serial del DAT. Es P1: caché que se puede perder y regenerar, no un activo de procedencia. La cobertura es desigual y por eso se declara por prefijo: SLES/SCES/SLUS por encima del 92 %, pero SCED 1/354 y SLED 1/236. Un título sin serial resuelto en P0 no tiene carátula por esta vía; se cae a IGDB/ScreenScraper o se registra el hueco.

## 4. Protocolo del agente, mecánico

Para un título nuevo, en este orden y sin saltos:

1. **P0 primero.** Resolver el id de IGDB; si la app no lo tiene, resolver el Q-id de Wikidata vía `P5794`. Sin clave de registro no hay entrada (R1) — se registra el hueco y se sigue.
2. **P1 desde la API de identidad.** Pedir título, año, editor, plataforma, carátula. Es caché: se regenera, se puede perder, vive en el gestor.
3. **Créditos: paso aparte y explícito.** Si el hueco de §2.1 importa para el título, se captura de MobyGames con procedencia. No se deriva de IGDB porque no existe.
4. **P2 como referencia, con su instrumento.** Se anota qué agregado, qué métrica, sobre cuántos casos y en qué fecha (R6). No entra a la biblioteca (R3).
5. **P3 a mano.** Se lee, se cita la URL y se asienta en `manifest.jsonl` con fecha y `sha256` (R5). Es lo único que la intención compra.
6. **P4 en el vault.** Nota propia; ni en la biblioteca ni en este registro.

**Regla dura:** un agente que usa una fuente que no está en §1 ha producido un **defecto**, no una mejora. La respuesta a "me falta una fuente" no es usarla: es **proponer una fila** con las cuatro letras de §0 escritas — qué P0 la une, cómo se accede, qué cobertura y era, qué hueco con nombre cierra — y esperar admisión. Una fuente nueva sin esa propuesta es una invención con URL.

## 5. Registro de degradación (R8)

Una fuente que deja de ser alcanzable (WAF, API retirada, negativa a uso masivo) **se degrada a archivo**: el dump ya capturado se vuelve el artefacto durable y la fuente sale de la lista viva. La historia se versiona acá y **nunca se borra**.

| fecha | fuente | qué falló | evidencia | a qué se degrada | reemplazo admitido |
|---|---|---|---|---|---|
| — | — | — | — | — | — |

## 6. Gaps declarados

Todo lo marcado `[?] sin verificar` en este archivo, con la razón:

- **Credenciales de Twitch en IGDB** — la única afirmación verificada es el límite de 4 rps y la ausencia de entidades de persona (`metadata-enrichment.md` §9); el mecanismo de auth no está en las tres fuentes.
- **Wikidata sin clave y endpoints** — `metadata-enrichment.md` sólo nombra el Q-id como respaldo de P0; el modo de acceso no está documentado ahí.
- **Mapeo tier↔endpoint de MobyGames** — gap declarado en `metadata-enrichment.md` §9: la página de API respondió 403 y el mapeo se infirió de la página de suscripción.
- **Metacritic sin API self-serve** — las fuentes verifican que cobra y que el agregador es un tercero; la ausencia de autoservicio no está escrita.
- **ScreenScraper** — aparece sólo como alternativa de derivación de P1 en `videogames-lane.md` §3; modo de acceso y cobertura no están en las tres fuentes.
- **HowLongToBeat y Backloggd** — nombradas en el brief de T14; sin cobertura en las tres fuentes del repo.
- **Era de casi todas las fuentes** — la columna se declara como obligación de la compuerta (c), pero los rangos no están verificados en las tres fuentes. Es la primera cosa a completar antes de tratar este registro como cerrado.
- **Estado vivo de Kill Screen y Heterotopias** — nombradas como P3 en `metadata-enrichment.md` §6; vigencia editorial y paywall no verificados.
- **Era de `xlenore/psx-covers`** — el README publica cobertura por prefijo de serial y créditos (`psxdatacenter.com`, `duckstation.org`), pero no un rango de años; la compuerta (c) queda incompleta hasta que se declare o se verifique contra el DAT.
