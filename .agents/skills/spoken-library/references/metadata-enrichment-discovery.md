# Protocolo: Metadata Enrichment Discovery (fuente de vendoreo → P1 revisable)

**Estado:** normativa del lane `feat/abs-metadata-enrichment` (T6; S3, S4, S5, S6, S7).
**Aplica a:** la generación repetible de la metadata P1 de un título hablado **desde la fuente de
vendoreo** (yt-dlp/YouTube), antes y después de vendorear, sin preguntarle al operador por
autor/narrador/idioma/descripción y sin click-ops.
**No aplica a:** creación de bibliotecas, providers de ABS, egress de portadas en el applier,
escritura de `stats`, ni a la letra de notas P3/P4 (vault).

## Respuesta

La fuente de vendoreo es un **input medible**, no memoria del operador. El protocolo produce un
*candidato P1* con valores derivados, marcadores de confianza y procedencia; el humano revisa las celdas
no deterministas y recién entonces el valor entra a `config/spoken-library/titles/<slug>/title.json`.
Todo lo que no esté en el dump o en el texto público de la fuente queda `null`/`[]`/`pending` y se
marca para revisión. **No se inventa ningún nombre humano; no se usan clicks de UI; no se versiona el
dump crudo.**

## Quick path (cuatro pasos)

| Paso | Acción | Efecto observable |
|---|---|---|
| 1. Capturar | `yt-dlp --dump-single-json --skip-download --no-playlist '<URL>' > "$TMPDIR/<videoId>.info.json"` | dump efímero **fuera del worktree**; sin audio, sin repo, sin ABS |
| 2. Descubrir (sin escribir) | `python3 scripts/abs-metadata-discover.py --check --info <dump> --title <title.json> --cover <thumbnail>` | plan legible con candidato P1, sha256 y `provenance[]`; sin escrituras |
| 3. Revisar | humano revisa celdas `M`/`L`/`P`; compara contra el spec existente | divergencia de P0 o identidad humana → STOP, nunca overwrite silencioso |
| 4. Aplicar | `python3 scripts/abs-metadata-discover.py --info ... --title ... --cover ...` (modo apply: **sin** `--check`; segunda corrida: `unchanged`), luego `python3 scripts/abs-metadata-enrich.py --check` → `--dry-run` → `--apply` → readback | P1 versionado y portada local; el discovery mismo no abre sockets contra ABS |

El dump se guarda en un `mktemp -d` del sistema y se borra al terminar el paso. Si el sha256 difiere
del registrado en `provenance[]`, la fuente cambió: se STOP y se re-mide, no se reutiliza el candidato.

## Input contract

- **Entrada mínima:** URL pública del video y su `id` (videoId). `--skip-download` y `--no-playlist`
  son obligatorios: el discovery lee metadatos, no baja el audio ni sigue una playlist.
- **Campos del dump que se consumen:** `id`, `title`, `uploader`/`channel`, `upload_date`, `duration`,
  `tags[]`, `description`, `thumbnails[]`, `webpage_url`. Un campo ausente no se rellena por
  inferencia: pasa a `null`/`[]` con marcador `P` o `L`.
- **CLI de discovery:** `scripts/abs-metadata-discover.py` consume `--info <dump>`, `--title <spec>`
  y `--cover <thumbnail>`. `--check` imprime el plan sin escribir; la corrida **sin** `--check`
  actualiza el spec y copia los bytes de portada al directorio del título. Falla en cerrado si el dump
  es inválido, si `videoId`/canal no coinciden con el P0 declarado o si la portada no es JPEG/PNG.
- **Salida:** sólo el candidato derivado + `provenance[]`. El dump crudo y el HTML no se copian al
  repo como dato; se registran por digest. Los bytes de portada se materializan como archivo local
  versionado, nunca como URL.
- **Fuentes permitidas:** el dump de la propia fuente de vendoreo y su descripción pública. No se
  consultan providers, ni búsquedas web, ni la UI de ABS en este paso.
- **DENY vigente** (heredado de `.agents/skills/spoken-library/SKILL.md` y
  `docs/research/spoken-library-topology.md`): Amazon, Audible, Goodreads, Google Books y las fuentes
  denegadas del vault; See XREF-010 in docs/research/external-research-index.md. Los enlaces de
  compra/donación que aparezcan en la descripción fuente se tratan como DENY: se eliminan, nunca se
  copian al repo.
- **Sin secretos:** la credencial de ABS no participa del discovery. No se lee, no se imprime, no se
  guarda en el dump ni en el candidato.

## Tabla de derivación de campos

`Conf.` es el marcador definido más abajo. El valor de la derecha es siempre P1 (o P0 provisorio),
nunca P3/P4.

| Clave del spec | Source field(s) | Regla de derivación | Conf. | Límite duro |
|---|---|---|---|---|
| `identity.p0` | `channel`/`uploader`, `id` | `<canal>:<videoId>`, provisorio con `provenance: manual/vendoring` | **H** | Si ya existe otro P0, STOP: no se sobreescribe ni se "corrige" desde la fuente |
| `metadata.title` | `title`, confirmado por `tags[]` | Quitar el prefijo de creador antes de ` - `, quitar paréntesis de marketing y etiquetas de voz entre comillas, quitar Calificadores de idioma; conservar sólo el nombre de la obra | **M** | El `source_title` completo se guarda como procedencia, no como título canónico |
| `metadata.authors[]` | prefijo creditado en `title`, crédito explícito en `description` | Usar **la forma exacta creditada** por la fuente (`Lao Tse`, no una transliteración alternativa). Sin crédito explícito → `[]` + revisión | **H** si el crédito es explícito; **L** si hay que inferirlo | El canal no es autor por defecto; no se normaliza el nombre del credited creator |
| `metadata.narrators[]` | `channel`/`uploader`, crédito explícito en `description` | Por defecto el canal/uploader como string (ABS narrators es `string[]`). Si la descripción nombra explícitamente a una persona (`narrado por …`), esa persona entra y el canal sólo si también está creditado como narrador | **H** para canal; **L** para nombre humano | **Ningún nombre humano inventado.** Un canal/brand no se convierte en persona; duda → STOP y se pide el dato al humano con candidatos concretos |
| `metadata.language` | tokens de idioma en `title`, `tags[]`, `description` | Normalizar a ISO 639-1 en minúsculas (`es`). Conflicto o ausencia → `und` + revisión | **H** si el token es explícito; **L** si se infiere | El país del canal no prueba idioma |
| `metadata.description` | párrafo creditado de `description` | Destilar el párrafo fuente: quitar URLs, enlaces de comercio/donación y CTAs de marketing; normalizar comillas a `« »` cuando el original mezcla comillas tipográficas; no agregar afirmaciones externas | **M** (destilación) | Es P1 bibliográfico: no se convierte en reseña P3; si el párrafo sólo tiene enlaces → `""` + revisión |
| `metadata.genres[]` | `tags[]` | Conservar todos los tags no-DENY con la grafía de la fuente; dedup case-insensitive (primera ocurrencia gana). No se descarta un tag por parecerse al título o al idioma | **H** | No se infieren géneros desde providers; las URLs/tokens DENY se eliminan |
| `metadata.series[]`, `metadata.isbn`, `identity.isbn`, `identity.olid` | — | No derivables del dump | **P** | Quedan `[]`/`null`; jamás se acuña una clave de registro desde la fuente |
| `cover.mode`, `cover.value`, `cover.provenance` | `thumbnails[]` (archivo local entregado a `--cover`) | Elegir thumbnail válido (JPEG/PNG, no sprite) y copiar sus bytes junto al spec: `mode: repo_file`, `value: <dir del título>/cover.jpg`, `provenance` con el origen del thumbnail | **H** si los bytes existen; **P** si faltan | El applier no hace fetch de URL; `cover_sha256` se mide sobre los bytes copiados, nunca se inventa |
| `stats` | — | Calculadas por ABS | — | Ninguna clave; superficie read-only |
| `pkm.*` | — | Dueño del vault | — | El discovery no escribe nota, `dedup` ni `watch_status`; sólo respeta el puntero existente |

## Marcadores de confianza

| Marcador | Significado | Acción |
|---|---|---|
| **H** (high) | Campo explícito en el dump y regla determinista, sin conflicto con el spec | Se propone al revisor; se aplica tras el paso 3 |
| **M** (medium) | Derivación por normalización (título canónico, destilación de descripción, tag filtrado) | Revisión humana obligatoria antes de aplicar |
| **L** (low) | Inferencia, ambigüedad, conflicto o identidad humana | STOP: no se aplica; se muestran los candidatos concretos al humano |
| **P** (pending) | Requiere materialización externa al dump (bytes de portada, clave de registro) o no hay dato | No se escribe valor; se mantiene `_review_required: true` |

Los marcadores son de la revisión del candidato, no un campo de la API. `--check` los muestra;
la corrida de apply limpia `_review_required` **sólo** en los campos derivados que escribe y deja `true` los no
derivables (`series`, `isbn`, `olid`, portada pendiente). El applier de ABS respeta las anotaciones
que queden: no escribe campos marcados.

## Provenance (obligatoria por valor)

Cada título lleva una entrada en `provenance[]` con:

```json
{
  "url": "https://www.youtube.com/watch?v=<videoId>",
  "retrieved_at": "YYYY-MM-DD",
  "sha256": "<sha256 del dump --dump-single-json>",
  "role": "source-dump",
  "cover_sha256": "<sha256 de los bytes de portada ya materializados>"
}
```

- `sha256` es del **dump efímero**, no del audio y no del repo: el dump crudo no se commitea.
- `cover_sha256` se completa **después** de copiar los bytes de portada; mientras tanto es `pending`
  y el campo sigue en revisión. Un digest calculado sobre el dump no sirve como digest de portada.
- `retrieved_at` es la fecha de medición declarada de la fuente (en el ejemplo, `2026-11-20`), no
  `upload_date`.
- La identidad provisoria `canal:videoId` conserva su propia entrada de procedencia; las entradas
  existentes se preservan, nunca se reemplazan por la nueva.
- Sin `url` + `retrieved_at` + `sha256`, el valor derivado no entra al spec (R5).

## Frontera de planos

- **P0/P1:** identidad provisoria y campos de la tabla; viven en el spec y se reconstruyen desde él.
- **P3/P4:** crítica, erudición, nota propia, `dedup`, `watch_status` y listening-log siguen en el
  vault. El protocolo nunca los deriva de la fuente ni los escribe en `title.json` ni en ABS.
- **P2:** recepción ajena (ratings, consenso) no se consulta ni se posee.

## Ejemplo medido: Tao Te King

Fuente observada el **2026-11-20** (lectura pública, sin llamadas live a ABS):

| Dato medido | Valor |
|---|---|
| URL | `https://www.youtube.com/watch?v=uJEYcCgZ7mI` |
| `videoId` | `uJEYcCgZ7mI` |
| dump sha256 | `ef751b326df657c634561235b366d99965cc140fed0564dcf1acc40eb0336dc7` |
| `source_title` | `Lao Tse - Tao Te King (Audiolibro Completo en Español con Música y Texto) "Voz Real Humana"` |
| `channel`/`uploader` | `AMA Audiolibros` |
| `upload_date` | `20171229` |
| `duration` | `6003` |
| `tags[]` (extracto medido) | `tao te king`, `taoismo`, `tao te king español`, `audiolibro` |

Candidato P1 derivado:

| Clave | Valor derivado | Conf. | Por qué |
|---|---|---|---|
| `identity.p0` | `AMA Audiolibros:uJEYcCgZ7mI` | H | canal + videoId; coincide con el P0 provisorio ya declarado |
| `metadata.title` | `Tao Te King` | M | se recorta `Lao Tse - `, los paréntesis de marketing y `"Voz Real Humana"`; el tag `tao te king` confirma el núcleo |
| `metadata.authors` | `["Lao Tse"]` | H | crédito explícito en `source_title` y en el párrafo fuente (`Lao Tse «Viejo Maestro»`) |
| `metadata.narrators` | `["AMA Audiolibros"]` | H | uploader/channel; la fuente no divulgó ningún nombre humano |
| `metadata.language` | `es` | H | `en Español` en el título, tag `tao te king español`, descripción en español |
| `metadata.genres` | `["tao te king", "taoismo", "tao te king español", "audiolibro"]` (extracto del dump) | H | tags de la fuente, sin enlaces DENY y con dedup case-insensitive; la corrida conserva todos los tags no-DENY presentes en el dump |
| `metadata.description` | ver bloque abajo | M | párrafo fuente destilado, con enlaces DENY eliminados |
| `metadata.series` / `metadata.isbn` / `identity.olid` | `[]` / `null` / `null` | P | no derivables |
| `cover` | `repo_file` → `<dir del título>/cover.jpg`; `cover_sha256` medido sobre los bytes copiados | H/P | medible cuando el thumbnail ya está materializado; sin bytes queda `pending` y en revisión |

Descripción canónica (verbatim, ya DENY-sanitized; es el valor que debe quedar en `metadata.description`
tras la revisión **M**):

> El Tao Te King de Lao Tse «Viejo Maestro», texto clásico chino. Su nombre procede de las palabras con las que empiezan cada una de sus dos partes: Tao («El Camino», capítulo 1) y Virtud (capítulo 38), con el añadido King («libro clásico»). Según la tradición fue escrito alrededor del siglo VI a. C. Es uno de los fundamentos del taoísmo filosófico y tuvo fuerte influencia en el legalismo y el neoconfucianismo. Audiolibro completo en español con música y texto, en 81 capítulos, con voz real humana.

Notas de revisión del ejemplo:

- El fixture actual de T2 declara `metadata.authors: ["Lao Tsu"]`; la fuente credita `Lao Tse`. La
  divergencia se reporta al revisor: el protocolo no sobreescribe ni normaliza en silencio.
- Las listas de `tags[]` y `genres` del ejemplo son el extracto medido entregado; el dump contiene más
  tags y la regla conserva todos los no-DENY.
- `duration: 6003` y `upload_date: 20171229` son medición de procedencia; no son campos del spec v1.
- Los enlaces de compra/donación del final de la descripción fuente quedan fuera del repo: sólo se
  documenta que fueron eliminados, nunca su contenido.

## Checklist de salida

- [ ] Dump efímero fuera del worktree; sha256 registrado; dump crudo no commiteado.
- [ ] Toda celda derivada tiene marcador H/M/L/P; las no-H quedan en revisión.
- [ ] P0 existente preservado; ningún nombre humano inventado; ningún click de UI.
- [ ] Descripción canónica verbatim y sin enlaces DENY; géneros sólo desde tags.
- [ ] `cover_sha256` medido o explícitamente `pending`; sin URL fetch en el applier.
- [ ] P3/P4 intactos en el vault; `stats` intactas en ABS; sin secretos en el artefacto.
