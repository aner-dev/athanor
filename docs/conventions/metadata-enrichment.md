# Metadata enrichment — protocolo agnóstico de dominio

Estado: Activo (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Especificación: `odd/tasks/arr-stack-videogames.md` S3.
Scope: qué es el *metadata enrichment* como intención, cómo se separa en planos, y qué reglas lo hacen verificable. **No** prescribe herramientas por dominio: cada dominio instancia el protocolo con su propia tabla. Sin MATERIAL secreto.

## 1. El intent, antes de la mecánica

Enriquecer metadata no es completar campos. Es **reconstruir el contexto que hace interpretable un artefacto**: quién lo hizo, cuándo, bajo qué condiciones, contra qué tradición, y qué dijo la crítica que lo pensó en serio. Un archivo sin eso es un objeto; con eso es una obra.

De ahí la consecuencia que ordena todo lo demás: **el conjunto de campos que elegís enriquecer es el conjunto de preguntas que vas a poder hacer después**. No es una decisión de formato, es un compromiso epistemológico. Un catálogo que enriquece año, carátula y género produce una biblioteca que parece completa y no enseña nada; uno que enriquece autoría, recepción contemporánea y crítica posterior produce una biblioteca que admite preguntas.

Y la intención viene de más arriba que el homelab: PANSOFÍA — *"aspirar a conocer de forma unificada la totalidad de lo real … como una sola obra de aprendizaje de largo plazo"* (`~/pkm/200 - memoria/SILO - pkm/glosario del vault.md:41-45`). El puente entre esa intención y la biblioteca se declara en `docs/guides/arr-stack-intent.md` (S1/S2).

## 2. El invariante observado (no inventado)

Se relevaron cinco dominios —cine, música, videojuegos, ciencia, literatura— buscando qué tienen en común. El resultado no es una lista de sitios, es una **asimetría que se repite**:

> **La identidad se acuña y se posee. La recepción se alquila y se revoca. La crítica sólo es legible por humanos.**

| Plano | Estado en los cinco dominios | Evidencia |
|---|---|---|
| Identidad | Registro que acuña una clave opaca, la expone por API documentada sin pago y permite dumps locales: `tconst`/TMDB id, MBID/Discogs, IGDB id, DOI, ISBN/OLID | ver §4 |
| Recepción | Siempre plural y en disputa, y siempre en manos de un tercero que **cobra** (Metacritic/Fabric Origin, MobyGames, Grove, MLA), **prohíbe el uso masivo** (Letterboxd API excluye explícitamente análisis de datos; RYM/Glitchwave prohíben acceso automatizado; Goodreads no tiene API desde 2020) o es **eventual, no escalar** (retracciones Crossref, PubPeer) | ver §4 |
| Crítica | **Ningún** dominio tiene API de crítica de largo formato: Senses of Cinema, Criterion, Critical Distance, Kill Screen, Grove, MLA/JSTOR son HTML o suscripción | ver §4 |

De esa asimetría se deduce todo el resto. Los tres planos del anexo de cine (`~/pkm/anexos/fuentes-cine/00-INDEX.md:32-38`) no son una elección local: son la forma que toma el invariante cuando se aplica a cine. El protocolo es el mismo en todas partes.

**El corolario operativo** es la única cosa que viaja sin cambios entre dominios: **el export propio es el único artefacto de recepción que poseés, y `manifest.jsonl` + `sha256` es la única evidencia durable de haber leído algo.**

## 3. Los cinco planos

| Plano | Qué contiene | Quién lo miente | ¿Puede vivir en la biblioteca? |
|---|---|---|---|
| **P0 Identidad** | una clave, una: id de registro | el registro del dominio | **Sí, y sólo como sidecar.** Es la única llave de join |
| **P1 Bibliografía** | año, autoría, estudio/sello, formato, duración, plataforma, créditos | API del registro (derivable) | **Sí, como caché renovable.** Si se pierde, se vuelve a pedir |
| **P2 Recepción ajena** | puntajes, consenso, premios, retractaciones | agregadores y terceros | **No.** Se referencia; se exporta lo que se pueda |
| **P3 Crítica y erudición** | ensayo largo, liner notes, scholarship, review articles | nadie: es HTML o suscripción | **No, jamás en la biblioteca.** Anexo en el vault, con procedencia |
| **P4 Recepción propia** | mi nota, mi puntaje, mi diario | yo | **No en la biblioteca.** En el vault; es el único plano que se posee del todo |

El plano P3 es el que la intención compra y el que ninguna herramienta resuelve: no hay endpoint, no hay catálogo, hay lectura. Por eso el anexo es markdown en un vault y no una tabla en una base.

## 4. Las reglas

**R1 — Una identidad por artefacto, y es del registro.** Sin clave de registro no hay entrada. Si un dominio no acuña identidad gratis y consultable, el dominio no entra al protocolo (por eso "libro sin ISBN" y "paper sin DOI" son casos degradados, no normales).

**R2 — Lo re-derivable es caché; lo escrito a mano es activo.** Nunca guardes un activo dentro de un caché ni un caché dentro de un activo. La base de un library manager es descartable porque se reconstruye desde P0+P1; una nota de crítica no se reconstruye. Invertir esto es la falla clásica: meter horas de escritura en un `nfo` que el próximo re-scan pisa.

**R3 — La biblioteca posee P0+P1; el vault posee P3+P4; P2 no se posee.** Formulación vigente del repo: *"Knowledge/metadata enrichment is NOT part of the library"* — reescribir un archivo para agregarle metadata crea un inodo nuevo y huérfana el torrent sembrado (`apps/media/radarr/base/README.md:87-91`), y el library manager nunca lee del vault (`~/pkm/anexos/fuentes-cine/05-implicaciones-arr-stack.md:27-37`).

**R4 — Ningún plano se mezcla con otro en el mismo artefacto.** El error a evitar está nombrado en el precedente: poner P3 dentro del `nfo` que consume el reader (`~/pkm/anexos/fuentes-cine/00-INDEX.md:38`). Un plano por artefacto, un dueño por plano.

**R5 — Procedencia obligatoria en P3.** Toda afirmación guardada lleva fuente (URL), fecha de captura y `sha256` del dump, en `manifest.jsonl`. Lo que no tiene procedencia no es conocimiento, es impresión.

**R6 — Un puntaje sin su instrumento no es un dato.** Todo P2 se registra con quién puntuó, sobre cuántos casos, cuándo y con qué método. En ciencia esto no es una preferencia: DORA Recomendación General 1 prohíbe usar métricas de revista (JIF) como sustituto de la calidad de un artículo individual, porque son dependientes del tiempo y del contenedor. Un 94 en Metacritic y un `cited_by_count` son la misma clase de objeto: **medidas situadas, no propiedades de la obra.**

**R7 — Admisión de fuentes con compuerta, no con entusiasmo.** Una fuente entra a la index curada sólo si: (a) se une a P0 sin ambigüedad, (b) su modo de acceso está documentado (API/export/dump/suscripción/HTML), (c) su cobertura y su era están declaradas, (d) cierra un hueco con nombre, no una categoría. Es la misma forma que la compuerta de cinco pasos de los trackers (`docs/guides/torrent-provider-criteria.md`) aplicada al conocimiento en vez de a los bits.

**R8 — Decaimiento.** Una fuente que deja de ser alcanzable (WAF, API retirada, negativa a uso masivo) se **degrada a archivo**: el dump ya capturado se vuelve el artefacto durable y la fuente sale de la lista viva. La lista se versiona; la historia de degradaciones es parte del conocimiento.

## 5. El flujo, por deployment

El enrichment es un flujo operacional **desacoplado e individualizado por cada deployment del arr-stack** (S3), no un servicio global. Cada pata instancia el mismo flujo con su tabla:

```
adquisición ──▶ P0 identidad ──▶ P1 caché (library manager) ──▶ lectura
                     │
                     ├──▶ P2 recepción: referencia + export propio ──▶ P4
                     └──▶ P3 crítica: anexo en vault (manifest + sha256)
                                        │
                                        ▼
                              index curada por dominio (agentes leen acá)
```

Cuatro propiedades de forma:

1. **La adquisición no sabe nada del conocimiento.** Un tracker o una fuente de datos nunca se acopla al anexo.
2. **El library manager es el dueño de P0+P1 y de nada más.** Su DB es regenerable; por eso puede vivir en un PVC descartable.
3. **El anexo es texto versionado.** Se lee y se escribe a mano o con agente, admite `git diff`, y sobrevive a cualquier herramienta.
4. **El enriquecimiento es idempotente.** Correr dos veces no duplica ni corrompe: si un paso no es idempotente, no es un paso del flujo, es una ceremonia.

## 6. Instancias por dominio

| Dominio | P0 identidad | Dueño de P1 | P2 recepción *(alquilada)* | P3 crítica | P4 propio |
|---|---|---|---|---|---|
| Cine | TMDB id (`tconst` de respaldo) | Radarr | Metascore + Sight & Sound; agregados de usuario **no** son el plano | Senses of Cinema, MUBI Notebook, Criterion | export de Letterboxd |
| Música | MusicBrainz release-group MBID (Discogs para prensado) | Lidarr | RYM/Glitchwave bloqueados por diseño; AllMusic editorial | Grove, liner notes, prensa especializada | diario de escucha |
| Videojuegos | IGDB id (Wikidata Q-id de respaldo) | RomM / gestor de biblioteca | OpenCritic (Top Critic Average) y Metacritic; **créditos individuales: sólo MobyGames los tiene** (IGDB no expone personas ni compositor) | Critical Distance, Kill Screen, Heterotopias, Game Studies | backlog propio |
| Ciencia | DOI (PMID/PMCID en biomedicina) | gestor de referencias | **eventual, no escalar**: retracciones (Crossref + Retraction Watch), PubPeer, `cited_by_count` contextualizado | review articles + hilos de PubPeer | notas propias |
| Literatura | ISBN → Open Library OLID/work | gestor de biblioteca | MLA para lo erudito; **Goodreads es recepción de consumidor, no de literatura** (y no tiene API desde 2020) | corpus académico + ediciones críticas | marginalia propia |

**Los dos casos que rompen el molde**, porque son los que el pedido nombra explícitamente:

- **Ciencia.** No hay "puntaje". La recepción es un evento (retractado / expresión de preocupación / comentado) más discurso. Copiar la forma de un agregador de cine produce un número que mide antigüedad y contenedor, no verdad. El plano P2 científico se guarda como *historia de eventos*, no como escala.
- **Literatura.** Goodreads cumple el rol de P4 (recepción de consumidor) y no de P2. La literatura separa sistemáticamente juicio experto (programas, antologías) de juicio de multitud (ratings), y tratarlos como intercambiables es un error de categoría documentado. Y mecánicamente no hay API: sólo puede ser P4 por export propio.

## 7. La index curada

Una por dominio, en el anexo del vault, con esta forma y nada más:

```
00-INDEX.md      → el registro: fuente | plano | modo de acceso | cobertura/era | hueco que cierra | estado (viva/degradada)
01-identidad.md  → P0: la clave y sus sinónimos
02-recepcion.md  → P2: instrumentos, no números sueltos
03-critica.md    → P3: dónde se lee la crítica seria, y por qué esas
04-propia.md     → P4: el export propio y su fecha
manifest.jsonl   → procedencia: url, fecha, sha256
```

Que exista una index no es documentación: es la interfaz que los agentes leen antes de investigar. Un agente que no encuentra la index inventa fuentes; uno que la encuentra cita las que el humano ya validó.

## 8. Cómo se verifica que el protocolo se sostiene

Comprobaciones baratas, cada una falsable:

- `stat -c %d %i` idéntico a ambos lados de un hardlink en la biblioteca → nadie reescribió un archivo (R3/R4).
- `rg -l 'knowledge|critic|essay' /data/media` vacío → P3 no se filtró a la biblioteca (R4).
- Toda entrada del anexo tiene su línea en `manifest.jsonl` con `sha256` → R5.
- Ningún P2 guardado sin instrumento → R6.
- Toda fuente del `00-INDEX.md` tiene modo de acceso y hueco nombrado → R7.
- La lista de fuentes degradadas crece y nunca se borra → R8.

## 9. Fuentes consultadas

Precedente local: `~/pkm/anexos/fuentes-cine/00-INDEX.md`, `03-*`, `04-*`, `05-*`; `~/pkm/SSOT music data.md`; `apps/media/radarr/base/README.md:87-91`; `docs/guides/music-player-intent.md`; `docs/conventions/runtime-settings-as-code.md`.

Acceso y límites citados (no exhaustivo, sí el que sostiene una regla): `developer.themoviedb.org/docs/rate-limiting`, `imdb.com/interfaces`, `letterboxd.com/api-beta` (rechaza proyectos de análisis de datos), `rateyourmusic.com/robots.txt` (prohíbe medios automatizados), `musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting` (1 req/s, User-Agent obligatorio), `discogs.com/developers` (60/min), `api-docs.igdb.com` (4 rps; `involved_companies` sin entidades de persona), `mobygames.com/info/credits_classification/` (créditos individuales y de música), `giantbomb.com/api` (API no disponible tras la separación de Fandom), `opencritic.com/partners`, `goodreads.com/api/terms` (sin claves nuevas desde 2020-12-08), `openlibrary.org/developers/api` (CC0, dumps), `crossref.org/blog/retraction-watch-retractions-now-in-the-crossref-api/`, `pubpeer.com/integrations`, `github.com/ourresearch/openalex-docs` (rate limits), `dora.guru` Recomendación General 1.

Gaps declarados: MobyGames devolvió 403 en `/info/api/`, así que el mapeo tier↔endpoint sale de la página de suscripción; AllMusic "sin API pública" es inferencia (no hay docs); los modos de acceso de venues de crítica literaria más allá de MLA no fueron verificados.

## 10. Instancia ejecutable del puente PANSOFÍA ↔ videojuegos (T5, S4–S6)

El protocolo de §§3–4 se instancia en la pata de videojuegos con un dato mínimo: `config/arr-stack/pkm/bridge-contract.toml` (`status = "planned"`: acordado y especificado, sin applier ni gate automático). La forma completa, con un título y una autora ficticios, está en `docs/guides/pkm-bridge-worked-example.md`; la comparación con el intent del vault está en `docs/research/videogames-polymath-learning.md`. Esta sección no crea un segundo glosario ni una herramienta nueva.

**Compuerta de admisión (cuatro preguntas, sin excepción):** «¿esto sirve a la PANSOFÍA?», «¿cuál es su dominio?», «¿cuánto cuesta guardarlo?», «¿cuánto cuesta leerlo?» (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:29,31-43`). La nota citante debe existir antes de admitir; la prueba real de restore de T3 es un prerrequisito separado: sin ella no hay admisión ni liberación de espacio. Un puntaje P2 no responde ninguna de las cuatro.

**Dueñidad y dirección (R3):** la biblioteca posee P0+P1; el vault posee P3+P4; P2 se alquila y se referencia, nunca se posee. `library_never_reads_vault`: el vault cita la biblioteca, nunca al revés. Mover el vault no debe cambiar el catálogo.

**Cita de identidad (R1):** `igdb_id` es la clave primaria, `wikidata_qid` el respaldo y `steam_appid` un ref adicional **sólo** para builds de PC (sin DAT verificable). El título es etiqueta legible, nunca clave de join. La nota atómica del vault cita la obra por identidad; la biblioteca no guarda campo `vault_note` ni resuelve vínculos inversos.

**Forma en el vault:** `PANSOFÍA → dominio → silo → MOC → nota atómica`, con notas `kind = "author"` y `kind = "technique"`. Un MOC enlaza notas atómicas; cada nota cita obras por id y lleva procedencia (R5: URL, fecha y `sha256`). El grafo de personas es construcción del vault alimentada por P0/P1, no un campo que RomM inventa: IGDB no expone entidad de persona.

**Límite exacto de la IA (R2/R5):** puede proponer preguntas de admisión y candidatos de autoría/técnica **desde P0/P1**, señalar contradicciones entre fuentes P0/P1 con procedencia y preparar una nota de staging con URL, fecha y `sha256`. No puede autorizar ni redactar P3/P4 con la voz del operador, inventar `igdb_id`/`steam_appid`/procedencia, escribir en el vault ni escribir en el catálogo de la biblioteca. Aceptación y escritura de P3/P4 son humanas; el staging nunca se convierte en crítica sin revisión.

**Deriva conocida, registrada y no reparada acá:** la nota del vault afirma que `docs/conventions/metadata-enrichment.md` no existe (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:95`); eso fue cierto el 2026-11-17 y es falso hoy. La corrección la hace el operador en el vault; este repo no edita el vault.

**Verificación y alcance:** `bash scripts/check-doc-links.sh docs/guides/pkm-bridge-worked-example.md docs/research/videogames-polymath-learning.md docs/conventions/metadata-enrichment.md` → PASS. Los ids, títulos, notas y costos del ejemplo son sintéticos; quedan fuera de alcance el applier, la admisión real, las escrituras en el vault, la configuración con UI y toda escritura de P3/P4 por IA.
