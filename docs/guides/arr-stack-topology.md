# Arr-stack topology — path layout + mount contract (reference)

Status: Active. SSOT del layout `/data` para todo el arr-stack. DECIDED 2026-11-16 (Komga + `comics/`/`manga/` activas). DECIDED 2026-11-17 (pata `games/` — ver §Pata videojuegos). ACTIVA 2026-11-18 (`youtube/` — ver §`youtube/`).
Foundation: `odd/tasks/arr-stack-first-deployment.md`, ADR-114 (single PVC, split prohibido), ADR-047 (re-descargable, sin offsite), L0.5 single namespace `media`.
Companion: `arr-stack-standards.md` (L0 invariantes), `arr-stack-storage-strategy.md` (clase + lifecycle).

## Layout canónico

```text
/data/torrents/{complete,incomplete}
/data/media/{movies,tv,music,comics,manga,games,books,youtube}
```

Reservados sin montar: `anime,audiobooks`. Se activan solo con demanda real + librería dedicada. (`books` salió de esta lista el 2026-11-17: piloto L3d import-only, ver §Pata literatura. `youtube` salió el 2026-11-18: Cine Harness Fase 0, ver §`youtube/`.)

`games` es un **kind de media**, no una jerarquía propia: `roms`, `isos`, `emu` y `retro` quedan prohibidos como nombre de directorio. La plataforma es profundidad 3 (`games/<platform>/`) y la fija el reader, no la taxonomía.

## Mount contract

| Rol | Quién | Mount | Modo |
|---|---|---|---|
| Writer | qBit, *arr, futuro Mylar/Suwayomi, **Chaptarr (libros)** | `/data` sin subPath (hardlink + atomic move) | RW |
| Writer (DAT) | gestor basado en DAT (igir) de la pata juegos | `media/games` **sin subPath** (lo monta entero) | RW |
| Consumer | Jellyfin, Navidrome, Komga, RomM | solo su subárbol (`media/movies` + `media/tv` + `media/youtube` para Jellyfin, `media/comics` + `media/manga` + `media/books/ebooks` para Komga, `media/music` para Navidrome, `media/games` para RomM) vía `subPath` | `readOnly: true` |
| Config | todos | `/config` en PVC propio `longhorn-strict-local` | RW |

Reglas:
- Un solo PVC `qbittorrent-data` (SC `longhorn-media-retain`, replica 1, xfs, Retain, expansion) en namespace `media`. Nada de segundo PVC por tipo o por namespace.
- El aislamiento es el mount, no un permiso: un consumer RO ni ve el resto del árbol.
- Identidad `568:568 + fsGroup + umask 002`. Lifecycle: `incomplete/` sin backup, `complete/` snapshots only, `media/` Retain + snapshots.
- Segundo escritor prohibido por defecto: solo un writer mueve/reescribe cada subtree (Lidarr en música, **Chaptarr en libros**, komf/comictagger a futuro en comics). komf reescribe `ComicInfo.xml` dentro del CBZ → si se enciende, es el único que toca el zip. En juegos el writer único es el gestor DAT, nunca RomM (ver §Pata videojuegos).

## `youtube/` — ACTIVA 2026-11-18 (Cine Harness Fase 0)

Rung: Fase 0 de `odd/tasks/cine-harness.md`; decisión en `docs/research/cine-harness-decision.md` §4.

```text
/data/media/youtube/tv_shows/{show}/Season {yyyy}/sYYYY.eMMDDHH - {title}
```

- **Es un kind de media, no una jerarquía dentro de `movies/`.** Mezclarlo con el pool de cine contamina P0 (identidad) y rompe el naming SSOT de Radarr: el preset del writer difiere, y un archivo de YouTube no es una obra con `tmdb_id`.
- **La profundidad la fija el preset, no la taxonomía.** El path es el del preset `TV Show by Date` de ytdl-sub (`{show}/Season {yyyy}` + `sYYYY.eMMDDHH`): editarlo por gusto rompe el matcher del writer, igual que cambiar el slug de plataforma en `games/`.
- **Jellyfin lo lee como librería separada**, tipo de contenido **TV Show by Date**. Una librería de Jellyfin no puede compartir ninguna parte del path de otra, así que `movies`, `tv` y `youtube` se montan como tres `subPath` hermanos del mismo claim, siempre `readOnly: true`.
- **Todavía no hay writer.** Fase 0 registra el path y la librería; ytdl-sub (o lo que lo reemplace) es una slice posterior. Por eso `media/youtube` se siembra `568:568` en el claim como paso humano/ops (T0), nunca desde un init container: un lector no crea directorios de biblioteca.

## Pata videojuegos (DECIDED 2026-11-17)

Research: `docs/research/videogames-lane.md`. Presupuesto: `docs/research/videogames-storage-budget.md`.
**Enveloping:** este doc decide *dónde viven los bytes*; *dónde corre el cómputo* (RomM, `media/games` e igir dentro; cores, frontend y Sunshine fuera) lo decide `docs/guides/arr-stack-games-enveloping.md`.

**La pata es el molde música, no el molde películas.** En música el tag-writer es externo (Beets) y Lidarr no escribe; Navidrome lee tags RO. En juegos el equivalente es exacto: **el gestor DAT es el único writer de `media/games`; RomM es consumer RO**, dueño de P0+P1 como caché renovable y de nada más.

```text
/data/media/games/<platform>/          ← biblioteca, writer único = gestor DAT (verificada por hash)
/data/torrents/{complete,incomplete}   ← fallback tracker: cae acá y se importa a mano, NO hay manager de juegos
```

- **`<platform>` usa el slug del reader, no el nombre humano** (`snes`, `psx`, `ps2`, `gba`…). El path es una clave, no una etiqueta: el nombre canónico vive en la metadata del reader. Cambiar el slug rompe el catálogo; cambiar el nombre no rompe nada.
- **Dos zonas y una sola dirección.** El fallback por tracker escribe en `torrents/complete` y desde ahí se **importa** a `games/`. Un título sembrado que se importa por copia cuesta 2× y está permitido **porque conserva el original sembrando** — lo que la regla prohíbe es la copia silenciosa que deja el seed huérfano (`arr-stack-standards.md` L0). En la lane primaria (DAT) el problema no existe: no hay torrent que sembrar.
- **No hay `*arr` de juegos.** Prowlarr no tiene tipo de aplicación de juegos (PR #2725 abierto), así que no hay Sync aguas abajo: un indexer de juegos se busca a mano. Escribir un manager de juegos para la lane primaria es sobre-ingeniería; la lane DAT no busca nada.
- **`/config` de RomM es el único lugar irreemplazable de la pata:** DB, save-states y BIOS. Save-states y BIOS **no son re-adquiribles**, así que no entran en el razonamiento de ADR-047 (re-descargable) y sí entran en la lane de backup. Precedente ya escrito: `odd/tasks/audiobook-engine.md:14` (biblioteca de ermitaño → Retain).
- **BIOS y firmware no son media.** Viven con el reader (`/config`), nunca en `games/`: no son obras, son infraestructura de emulación, y sólo se nombran — no se versionan en el repo.
- **RecurringJob por grupo `games`**, nunca selector class-wide (`longhorn-recurring-jobs.md:68-70`). `media/games` es Retain + snapshots; `/config` de RomM es Retain + snapshots + lane S3.

**Por qué no un PVC propio ni un namespace propio** (la alternativa que se descartó): ADR-114 prohíbe partir el filesystem, y un PVC RWO no se monta cross-namespace. Un `games-data` separado costaría la copia 2× en el fallback tracker y rompería el invariante que más plata ahorra. Consecuencia aceptada y visible: RomM es una app web con OIDC que entra a una namespace con PSS `enforce: privileged` (ADR-117). El nivel de PSS es un techo, no un grant: el `securityContext` de RomM va con `drop: [ALL]` explícito y sin capabilities, y el guardrail sigue siendo el gate CI pre-merge sobre `apps/media/`, nunca un policy engine runtime.

## Pata literatura (DECIDED 2026-11-17 — piloto import-only)

Rung: `arr-stack-standards.md` L3d. Plan: `odd/tasks/literature-realm.md`.

```text
/data/media/books/            ← biblioteca eBooks; writer único = Chaptarr (import-only)
```

- **`books` es un kind más, no una jerarquía propia.** Profundidad 2 (`books/<root folder>`), y los root folders los declara el operador en la UI de Chaptarr (`books/ebooks`, …): la taxonomía no los inventa. `audiobooks` sigue reservado (ADR-121 → Audiobookshelf), así que `books/` es **eBooks only** y acá no se escribe ningún subtree de audiolibros.
- **El writer monta `/data` sin subPath** (misma razón que Lidarr): `link(2)` entre `torrents/complete` y `media/books` devuelve `EXDEV` si cada uno llega por su propio `subPath`, el import se degrada a copia 2× y el torrent sembrado queda huérfano sin error. `init-media-books` crea el kind root 568:568; el writer crea sus root folders, un reader nunca.
- **Consumer DECIDIDO: Komga, mismo workload (sin reader nuevo).** Chaptarr sigue sin exponer OPDS, pero Komga ya monta `media/books/ebooks` como tercera librería RO `subPath` + `readOnly: true`, igual que Navidrome/Komga en sus árboles. Sólo ese root folder entra al reader: `books/` sigue siendo del writer L3d y otros root folders no se filtran. El mount contract describe quién monta qué; acá el "día que exista uno" ya llegó reutilizando la app desplegada.
- **Adquisición: cero en Fase A.** Sin indexer de libros en Prowlarr no hay import desde `torrents/`, y el layout ya está listo para cuando exista. No se escribe un PVC propio ni un directorio distinto para "probar": ADR-114.
- **Con reader Komga decidido** ⇒ el estado irreemplazable es el `/config` de Chaptarr (sqlite + `config.xml`, writer) **y** el `/config` de Komga (registro de librerías, progreso de lectura); la biblioteca no: los EPUB/PDF son archivos en el claim compartido y sobreviven al desinstalar cualquiera de las dos apps (kill switch del piloto). ADR-130: EPUB es la representación de trabajo, PDF la archival; Komga no convierte ninguna.

## Reader DECIDED: Komga (2026-11-16; ebooks añadido en esta slice)

Komga como consumer RO sobre `media/comics` + `media/manga` + `media/books/ebooks` (tres librerías separadas, un solo `existingClaim` con tres `subPath`). **Kavita sigue descartada** salvo pedido explícito (mejor web/EPUB, pero pre-1.0 + Kavita+ pago); la decisión de reader para ebooks queda **scoped a Komga, sin workload nuevo**, con HelmRelease/CNP/HTTPRoute existentes. No usar: Mango (muerto), Readarr (archivado), BookLore (maintenance + MariaDB + metadata de libros), GonVisor (Windows-only).

Toolkit fase 2 (no parte del slice reader): komf daemon (manual primero, `EventListener off`, un provider) + comictagger como Job; adquisición Mylar fork solo con demanda comics USA, Suwayomi pendiente para manga.
Cliente de referencia: Komelia (REST nativo, offline, EPUB, komf embebido). Mihon/Neko opcionales BYOD. Komikku no.

## Rationale — por qué esta topología (agentic-oriented)

Esto importa más que el layout en sí: cada decisión reduce una clase de error que los agentes repiten.

1. **Profundidad 2 (`media/<tipo>`) para CLI determinístico.** `fd -t d media/` lista tipos, `rg --files media/comics` scanea solo comics sin excludes, `find media -maxdepth 2` no explota. Un nivel más (`media/comics/marvel/...`) lo crea el manager, no la taxonomía — la taxonomía fija el corte que los scripts asumen.
2. **Minúsculas, plural inglés, sin espacios.** Evita quoting en shell, evita `read -p` roto en zsh, evita word-splitting (`for f in $LIST` con espacios parte nombres). `rg/grep` matchean sin clases raras.
3. **`comics` y `manga` separados, no `books/`.** Los matchers son distintos (ComicVine vs MangaUpdates/AniList) y Komga los quiere como librerías separadas con filtros propios (`metadataLibraryFilter`). Juntarlos mezcla `ComicInfo.xml` con EPUBs y rompe `komf` por biblioteca. `books/` es la pata de literatura (L3d), no un cajón para comics: mezclarla con `comics/`/`manga/` rompe los dos matchers a la vez. Komga lee sólo `books/ebooks` (ADR-130: EPUB de trabajo, PDF archival), nunca `books/` completo ni un root folder ajeno del writer. `anime` queda apagado porque anime va a `tv/` vía Sonarr/Jellyfin hasta tener demanda — abrirlo vacío es sprawl que hay que mantener.
4. **Mount-aislamiento en vez de permiso-aislamiento.** Un agente que lista el FS de Komga nunca ve `torrents/` ni `music/`: el path ni existe en su mount. Eso elimina "leí el dir equivocado" y "borré lo que no debía" por construcción, sin depender de que el agente recuerde flags.
5. **Writer único por subtree.** Lidarr es el único que mueve en música porque trackea por path absoluto; komf sería el único que reescribe CBZ por la misma razón. Dos writers sobre el mismo zip = DB huérfana o tags pisados. La topología lo hace visible: si tu Job toca `media/comics`, sos writer y entrás en la regla.
6. **Single PVC RWO → single namespace.** Un PVC no se monta cross-namespace, así que `media` única no es gusto: es la única forma de tener hardlinks sin copiar. Esto evita que un agente proponga "un namespace por app" y rompa seeding + imports en un solo move.
7. **Reservados explícitos en vez de dirs fantasma.** `anime` y `audiobooks` listados como reservados evitan que cada agente invente su nombre (`book`, `ebooks`, `manga-es`) y fracture `rg` + RecurringJobs + CNPs. Grep encuentra un solo canon. `books` salió de la lista al activarse (L3d) y eso también es información: un nombre que desaparece de reservados está montado, con contrato, en algún lado.
8. **El writer es quien verifica, no quien cataloga.** En juegos el gestor DAT verifica por hash y por eso escribe; RomM cataloga y por eso sólo lee. Elegir al revés (el catálogo escribe) mete un activo irrecuperable adentro de un caché re-scrapeable: el mismo error que el anexo de cine ya prohibe para la crítica, aplicado a los bytes. Corolario general: cuando dos herramientas quieren escribir el mismo subárbol, escribe la que puede *probar* el resultado.

## Referencias

- `docs/guides/arr-stack-standards.md` L0 (invariantes)
- `docs/guides/arr-stack-storage-strategy.md` (clase + lifecycle + L0.5)
- `odd/tasks/arr-stack-first-deployment.md` (7 constraints)
- Research input (commiteado): `docs/research/manga-comics-lane.md` — veredictos Komga/Kavita/Komelia/toolkit fase 2
