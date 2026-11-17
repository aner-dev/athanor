# Arr-stack topology — path layout + mount contract (reference)

Status: Active. SSOT del layout `/data` para todo el arr-stack. DECIDED 2026-11-16 (Komga + `comics/`/`manga/` activas).
Foundation: `odd/tasks/arr-stack-first-deployment.md`, ADR-114 (single PVC, split prohibido), ADR-047 (re-descargable, sin offsite), L0.5 single namespace `media`.
Companion: `arr-stack-standards.md` (L0 invariantes), `arr-stack-storage-strategy.md` (clase + lifecycle).

## Layout canónico

```text
/data/torrents/{complete,incomplete}
/data/media/{movies,tv,music,comics,manga}
```

Reservados sin montar: `anime,books,audiobooks`. Se activan solo con demanda real + librería dedicada.

## Mount contract

| Rol | Quién | Mount | Modo |
|---|---|---|---|
| Writer | qBit, *arr, futuro Mylar/Suwayomi | `/data` sin subPath (hardlink + atomic move) | RW |
| Consumer | Jellyfin, Navidrome, Komga | solo su subárbol (`media/comics` + `media/manga` para Komga, `media/music` para Navidrome) vía `subPath` | `readOnly: true` |
| Config | todos | `/config` en PVC propio `longhorn-strict-local` | RW |

Reglas:
- Un solo PVC `qbittorrent-data` (SC `longhorn-media-retain`, replica 1, xfs, Retain, expansion) en namespace `media`. Nada de segundo PVC por tipo o por namespace.
- El aislamiento es el mount, no un permiso: un consumer RO ni ve el resto del árbol.
- Identidad `568:568 + fsGroup + umask 002`. Lifecycle: `incomplete/` sin backup, `complete/` snapshots only, `media/` Retain + snapshots.
- Segundo escritor prohibido por defecto: solo un writer mueve/reescribe cada subtree (Lidarr en música, komf/comictagger a futuro en comics). komf reescribe `ComicInfo.xml` dentro del CBZ → si se enciende, es el único que toca el zip.

## Reader DECIDED: Komga (2026-11-16)

Komga como consumer RO sobre `media/comics` + `media/manga` (dos librerías separadas). Kavita descartada salvo pedido explícito (mejor web/EPUB, pero pre-1.0 + Kavita+ pago). No usar: Mango (muerto), Readarr (archivado), BookLore (maintenance + MariaDB + metadata de libros), GonVisor (Windows-only).

Toolkit fase 2 (no parte del slice reader): komf daemon (manual primero, `EventListener off`, un provider) + comictagger como Job; adquisición Mylar fork solo con demanda comics USA, Suwayomi pendiente para manga.
Cliente de referencia: Komelia (REST nativo, offline, EPUB, komf embebido). Mihon/Neko opcionales BYOD. Komikku no.

## Rationale — por qué esta topología (agentic-oriented)

Esto importa más que el layout en sí: cada decisión reduce una clase de error que los agentes repiten.

1. **Profundidad 2 (`media/<tipo>`) para CLI determinístico.** `fd -t d media/` lista tipos, `rg --files media/comics` scanea solo comics sin excludes, `find media -maxdepth 2` no explota. Un nivel más (`media/comics/marvel/...`) lo crea el manager, no la taxonomía — la taxonomía fija el corte que los scripts asumen.
2. **Minúsculas, plural inglés, sin espacios.** Evita quoting en shell, evita `read -p` roto en zsh, evita word-splitting (`for f in $LIST` con espacios parte nombres). `rg/grep` matchean sin clases raras.
3. **`comics` y `manga` separados, no `books/`.** Los matchers son distintos (ComicVine vs MangaUpdates/AniList) y Komga los quiere como librerías separadas con filtros propios (`metadataLibraryFilter`). Juntarlos mezcla `ComicInfo.xml` con EPUBs y rompe `komf` por biblioteca. `anime` queda apagado porque anime va a `tv/` vía Sonarr/Jellyfin hasta tener demanda — abrirlo vacío es sprawl que hay que mantener.
4. **Mount-aislamiento en vez de permiso-aislamiento.** Un agente que lista el FS de Komga nunca ve `torrents/` ni `music/`: el path ni existe en su mount. Eso elimina "leí el dir equivocado" y "borré lo que no debía" por construcción, sin depender de que el agente recuerde flags.
5. **Writer único por subtree.** Lidarr es el único que mueve en música porque trackea por path absoluto; komf sería el único que reescribe CBZ por la misma razón. Dos writers sobre el mismo zip = DB huérfana o tags pisados. La topología lo hace visible: si tu Job toca `media/comics`, sos writer y entrás en la regla.
6. **Single PVC RWO → single namespace.** Un PVC no se monta cross-namespace, así que `media` única no es gusto: es la única forma de tener hardlinks sin copiar. Esto evita que un agente proponga "un namespace por app" y rompa seeding + imports en un solo move.
7. **Reservados explícitos en vez de dirs fantasma.** `anime/books/audiobooks` listados como reservados evitan que cada agente invente su nombre (`book`, `ebooks`, `manga-es`) y fracture `rg` + RecurringJobs + CNPs. Grep encuentra un solo canon.

## Referencias

- `docs/guides/arr-stack-standards.md` L0 (invariantes)
- `docs/guides/arr-stack-storage-strategy.md` (clase + lifecycle + L0.5)
- `odd/tasks/arr-stack-first-deployment.md` (7 constraints)
- Research input (commiteado): `docs/research/manga-comics-lane.md` — veredictos Komga/Kavita/Komelia/toolkit fase 2
