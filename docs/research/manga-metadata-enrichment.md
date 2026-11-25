# Research: manga metadata enrichment — PanSofía P0/P1

Fecha: 2026-11-24 · Estado: **VEREDICTO + DISEÑO PROPUESTO** (docs-only) · ODD
`manga-metadata-enrichment` T3, specs S1–S3.

Alcance: responder si el enrichment de manga para PanSofía necesita texto de
capítulo, ordenar los adaptadores por la evidencia relevada, proponer un esquema
P0/P1 con los nombres de campo ya existentes y dibujar las fases sin salir del
flujo unidireccional. No crea workload, no toca cluster, no hace fetch en vivo,
no escribe en Komga, no escribe en el vault y no maneja material secreto.

Convención `[!]`: **fuente secundaria o afirmación no verificada**. Un `[!]` es
un candidato con caveat, nunca una autoridad P0 y nunca una excusa para rellenar
un campo con un valor inferido. `MangaUpdates [!]` está además marcado
explícitamente como API no verificada.

Evidencia: los hechos verificados por los scouts T1/T2 entregados a este T3.
Este documento no añade URL nuevas ni re-verifica upstream; lo que no fue
verificado queda marcado `[!]`.

## 1. Veredicto (S1, S2)

**El tracking y la identidad no necesitan texto de capítulo.** La pregunta del
operador —«estoy leyendo un manga de 150 capítulos, ¿por cuántos voy y qué
porcentaje llevo?»— se responde con identidad, números de capítulo/volumen y una
declaración humana de progreso. Ninguno de esos datos exige el contenido del
capítulo.

- Los cinco upstream relevados y Komga **no exponen texto de capítulo**:
  MangaDex entrega metadata de capítulo y **solo imágenes**; AniList [!] no
  tiene texto ni flag de spoiler por media; Jikan/MAL [!] no tiene texto;
  Komga [!] sirve páginas como imágenes. Kitsu [!] tiene `synopsis` de
  capítulo, que es metadata, no el cuerpo; no se ingiere.
- La metadata de capítulo sí alcanza: `volume`/`chapter`/`pages`/`publishAt`
  y los endpoints de aggregate de MangaDex; `lastVolume`/`lastChapter`;
  `MediaList.progress`/`progressVolumes` de AniList [!]; `chapterCount` y
  `number`/`volumeNumber` de Kitsu [!]; `latest_chapter` y
  `chapter`/`volume`/`groups`/fechas de MangaUpdates [!];
  `chapters`/`volumes` de Jikan/MAL [!]; `number`/`links`/`isbn`/`tags` de
  Komga [!]. Con eso se construye `progreso_ch` y `total_chapters` sin OCR, sin
  descarga de páginas y sin leer el contenido.
- La identidad se acuña con una clave opaca y se enriquece con crosslinks; el
  título es etiqueta legible, **nunca** clave de join (`title_is_key = false`).
- El progreso **no se deriva de un sitio que cambia**: `progreso_ch` es
  declaración explícita del operador; `progreso_pct` y `spoiler_ceiling` son
  también declaración humana (AniList [!] no ofrece flag de spoiler por media,
  así que no hay fuente que lo infiera). El `total_chapters` de la caché P1 es
  estado renovable del catálogo y **no** es input de progreso: puede cambiar
  sin mover la nota.

NO-GO derivado: no pipeline de texto/OCR, no inferencia de spoiler desde
capítulos, no canonización de crosslinks sin compuerta, ninguna escritura en
Komga [!], ninguna escritura P3/P4 por agente, ningún canal inverso hacia la
biblioteca.

## 2. Superficies relevadas

| Fuente | Rol | Hechos que deciden | Límite |
| --- | --- | --- | --- |
| MangaDex | candidato P0 primario | UUID; crosslinks `al`/`mu`/`mal`/`ap`/`nu`; `title`/`altTitles`; `lastVolume`/`lastChapter`; `status`; `tags`; capítulos con `volume`/`chapter`/`pages`/`publishAt` y endpoints de aggregate | GET públicos; OAuth `password grant` para cliente personal; ToS exige crédito y honrar bajas; respuestas autenticadas **no cacheables**; sin texto, solo imágenes |
| AniList [!] | crosslink y catálogo secundario | `Media.id`/`idMal`, external links, campos de catálogo, `MediaList.progress`/`progressVolumes` | 90 req/min (actualmente degradado a 30); ToS prohíbe backup/acaparamiento; sin flag de spoiler por media; sin texto |
| Kitsu [!] | crosslink secundario | `id`/`slug`; `mappings.externalSite`/`externalId` para `anilist`/`manga`/`mal`; `chapterCount`; capítulos con `number`/`volumeNumber`/`synopsis`/`length` | OAuth; **no se encontraron** límites de tasa (ausencia de evidencia, no garantía) |
| Jikan/MAL [!] | verificación secundaria | `mal_id`; `chapters`/`volumes`; `score`/`popularity` | 60/min y 3/seg; caché 24 h con ETag/304; **no oficial**; sin texto |
| MangaUpdates [!] | fuente secundaria bloqueada | `series_id`; autores; `latest_chapter`; releases con `chapter`/`volume`/`groups`/fechas | API **no verificada [!]**; AUP pide espaciado y caché; **no se encontraron** IDs de crosslink |
| Komga [!] | binder local de archivos | `SeriesDto`/`BookDto` locales; providers ComicInfo/EPUB/arte local/Mylar/ISBN; `number`/`links`/`isbn`/`tags` | **sin provider de crosslink externo**; **sin texto de capítulo** (páginas/imágenes); lectura local, sin escritura |

P2 queda fuera por definición: `score`/`popularity` de Jikan/MAL [!] son
recepción alquilada, referenciable con instrumento y procedencia, nunca un
criterio de admisión ni un campo que la biblioteca posea.

## 3. Orden recomendado de adaptadores (S1, S2)

Orden de upstream; Komga [!] es un binder local y entra en F3, no en esta lista.

1. **MangaDex** — primero y único candidato a P0: es quien acuña UUID, expone
   los crosslinks `al`/`mu`/`mal`/`ap`/`nu` y entrega la metadata de capítulos
   y aggregate que S2 necesita. Modo: GET públicos; crédito obligatorio; baja
   upstream ⇒ degradar/retirar el registro; respuestas autenticadas nunca se
   ponen en caché.
2. **Kitsu [!]** — segundo porque mapea explícitamente
   `externalSite`/`externalId` (`anilist`/`manga`/`mal`) y aporta
   `chapterCount`/`volumeNumber` para reconciliar el total. Solo enriquece
   crosslinks y caché P1; OAuth y límites no verificados impiden tratarlo como
   autoridad.
3. **AniList [!]** — tercero: `idMal` y external links son útiles para el
   puente, pero `progress`/`progressVolumes` son estado de usuario **ajeno a la
   declaración del vault**, así que nunca se promueven a `progreso_ch`. Su ToS
   prohíbe backup/acaparamiento y su tasa está degradada (30/min); caché
   mínima, sin dump.
4. **Jikan/MAL [!]** — cuarto: contraste de `chapters`/`volumes` con
   procedencia; unofficial, 24 h de caché con ETag/304 y cuello 3/seg lo
   dejan detrás de las fuentes con identidad más estable.
5. **MangaUpdates [!]** — quinto y **bloqueado** hasta verificar la API [!].
   Aunque `latest_chapter` y releases con grupos/fechas son atractivos para
   seguimiento, no se encontraron crosslink IDs y su AUP exige espaciado;
   entrar solo como fuente admitida por la compuerta, no por entusiasmo.

## 4. Esquema P0/P1 propuesto (S3)

Propuesta **no adoptada**: el registro de manga hoy no tiene clave primaria ni
allowlist. Los nombres de campo son los que ya usan la plantilla de manga del
vault y el contrato de proveniencia; no se inventa un vocabulario paralelo.

### 4.1 Biblioteca — sidecar P0/P1 (dueño: library)

| Campo | Plano | Regla |
| --- | --- | --- |
| `id` | P0 | **una sola clave**, valor candidato = UUID de MangaDex; pendiente de decisión humana. El título nunca es clave (`title_is_key = false`). |
| `mal_id` | P0 crosslink | De MangaDex `mal` o de `mappings.externalId` de Kitsu [!]; referencia de join, no clave primaria. |
| `anilist_id` | P0 crosslink | De MangaDex `al` o Kitsu [!]/AniList [!]; referencia de join. |
| `kitsu_id` | P0 crosslink | De Kitsu [!] `id`/`slug` cuando exista evidencia de mapping. |
| `mangaupdates_id` | P0 crosslink | De MangaDex `mu`; MangaUpdates [!] no aportó crosslinks propios [!], así que no se confirma de vuelta. |
| `comicvine_id` | P0 crosslink | Ya existe en la plantilla, pero **ninguna fuente relevada lo emite** [!]: queda vacío, nunca se rellena a ojo. |
| `total_chapters` | P1 caché | Renovable desde `lastChapter`/aggregate de MangaDex o `chapterCount` de Kitsu [!]; con `transform_version` y fecha. Cambia sin permiso de la nota; no es input de progreso. |
| `status`, `tags`, `lastVolume`, `lastChapter` | P1 caché | Nombres upstream, sin alias nuevos; derivables y descartables. |
| `volume`, `chapter`, `pages`, `publishAt` | P1 caché | Metadata de capítulo de MangaDex; **nunca** texto ni imagen del capítulo. |

### 4.2 Vault — campos de la nota (dueño: humano; interfaz, no espejo)

| Campo | Plano | Regla |
| --- | --- | --- |
| `progreso_ch` | P4 | Declaración explícita del operador. No puede venir de `MediaList.progress` de AniList [!] ni de ningún sitio que cambie. |
| `progreso_pct` | P4 | Derivado solo de entradas declaradas por el humano; la biblioteca nunca lo calcula desde `total_chapters` de la caché. |
| `spoiler_ceiling` | P4 | Declaración humana; AniList [!] no tiene flag por media, así que no existe inferencia upstream. |

Estos tres nombres viven en la nota y la nota cita la obra por `id`. La
biblioteca **no guarda** `vault_note`, **no lee** estos campos y **no resuelve**
vínculos inversos: `library_never_reads_vault`. El puente sigue con
`status = "planned"` en `config/arr-stack/pkm/bridge-contract.toml`; este doc
no lo activa ni lo edita.

### 4.3 Proveniencia y registro de fuentes

Toda línea capturada lleva, como mínimo:

```json
{"url": "...", "retrieved_at": "2026-11-24T00:00:00Z", "sha256": "<64 hex chars>", "source": "mangadex", "transform_version": "v1"}
```

- `retrieved_at` UTC ISO-8601; `sha256` de los bytes **antes** de transformar;
  `transform_version` se sube cuando cambia la normalización.
- Re-corre el mismo input y la misma transformación ⇒ salida byte-idéntica y
  diff vacío; sin timestamp de ejecución, PID ni random.
- Registro de fuentes con **default deny**: `identifier`, URL/dominio, modo de
  acceso (API pública / OAuth / dump / HTML), cobertura y era, hueco con
  nombre, y estado `viva`/`degradada`. Fuente sin modo documentado o sin hueco
  nombrado no entra; baja upstream ⇒ degradar, nunca inventar reemplazo.

## 5. Diseño por fases (S3)

**F0 — compuerta de admisión (humana, sin código).** Responder las cuatro
preguntas de admisión («¿sirve a PANSOFÍA?», dominio, costo de guardar, costo
de leer), elegir la clave P0 de manga y aprobar el allowlist. Hoy no hay ni
clave ni allowlist: ningún adaptador corre en F0. La nota spine actual es un
placeholder `null` y no se promueve a evidencia.

**F1 — MangaDex, adaptador offline de P0/P1.** Con fixtures y servidor falso en
loopback: GET públicos, normalizar `id`/crosslinks/capítulos/aggregate a JSONL,
manifest con los cinco campos, crédito y honrar bajas, cero caché de respuestas
autenticadas. Sin fetch en vivo, sin OAuth, sin texto de capítulo, sin escribir
en Komga [!] ni en el vault.

**F2 — crosslinks [!] con compuerta.** Kitsu [!] y AniList [!] primero,
Jikan/MAL [!] después; MangaUpdates [!] solo cuando la API esté verificada [!].
Espaciado y caché según cada AUP, ETag/304 donde aplica, sin dumps (AniList [!]
prohíbe backup/acaparamiento), sin mezclar P2 con P0/P1, sin usar
`progress`/`popularidad` como verdad de progreso.

**F3 — binder local Komga [!], read-only.** Correlacionar `SeriesDto`/`BookDto`
con el `id` P0 y los providers locales (ComicInfo/EPUB/arte local/Mylar/ISBN),
leyendo `number`/`links`/`isbn`/`tags`. **Ninguna escritura en Komga [!]**:
ni metadata, ni ComicInfo, ni tags, ni re-scan. Komga [!] no tiene provider de
crosslink externo y sus páginas son imágenes: no se usa como fuente de texto
ni de identidad externa.

**F4 — salida hacia el vault, solo staging.** Emitir un stub repo-local con
P0/P1 candidatos, procedencia y líneas `[!]` para P3/P4. El humano acepta y
escribe la nota; el agente no redacta crítica, puntaje, progreso ni
`spoiler_ceiling`. No hay webhook, watcher, importador ni reconcile que devuelva
estado al library manager o al cluster. Cambiar una nota nunca dispara re-scan,
descarga ni metadata write.

**Verificación de las fases:** determinismo (segunda corrida con diff vacío),
todas las líneas con `sha256`, default-deny efectivo (URL rechazada no genera
manifest ni stub), ninguna llamada de escritura a Komga [!], ningún campo P3/P4
rellenado por el agente, ninguna inferencia de progreso desde un upstream y
ninguna lectura de vault desde la biblioteca.

## 6. Pending operations

- **Admisión nunca ejercitada**: las cuatro preguntas y el allowlist no se
  corrieron; ninguna fuente está admitida hoy.
- **Sin clave primaria de manga ni allowlist**: MangaDex UUID es candidato,
  no decisión adoptada.
- **Sin esquema P0/P1 de manga adoptado**: §4 es una propuesta; no se creó
  sidecar ni se cambió la plantilla.
- **Primer spine snapshot de manga**: placeholder `null`; no es evidencia de
  identidad ni de progreso.
- **MangaUpdates API no verificada [!]**: adaptador bloqueado hasta verificar;
  no se asume crosslink propio.
- **Sin convención de ancla página/nivel**: queda como gap declarado si algún
  día se quiere citar una página; el veredicto de tracking no la necesita.
- **F1–F4 no implementadas**: fixtures, adaptadores, binder local y staging son
  diseño; no hay corrida, ni live fetch, ni prueba ejecutada en este slice.
- **Fuera de alcance por decisión, no por olvido**: escribir en Komga [!],
  autorizar P3/P4, activar el bridge `planned`, tocar el cluster y escribir en
  el vault.

## 7. Fuentes y método

Los hechos de la §2 y del orden de la §3 son los entregados por el scouting
T1/T2 del ODD `manga-metadata-enrichment` (L3 del Log: MangaDex expone
metadata de capítulo y páginas-imágenes, no texto; no existe fuente canónica
de texto por capítulo). Este T3 no añade evidencia nueva: toda afirmación
secundaria lleva `[!]`, y la única fuente sin verificar de forma explícita se
nombra como tal en la §6.
