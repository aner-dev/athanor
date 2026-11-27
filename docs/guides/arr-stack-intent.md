# Arr-stack intent — por qué existe la biblioteca

Status: Active (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Spec: `odd/tasks/arr-stack-videogames.md` S1, S2.
SSOT del *para qué*. El *cómo* vive en `docs/guides/arr-stack-standards.md` (L0–L4), la topología en `docs/guides/arr-stack-topology.md`, y el protocolo de conocimiento en `docs/conventions/metadata-enrichment.md`. Si este documento y los otros discrepan sobre el propósito, gana este.

## 1. Una frase

**La biblioteca existe para sostener un aprendizaje polímata de largo plazo; no para entretener ni para acumular.** Cada byte que entra tiene que poder justificarse contra esa frase, y el criterio de justificación no es "me gusta" sino un estudio de la obra y de su recepción que se pueda leer dentro de diez años.

## 2. El puente con PANSOFÍA

La intención rectora del vault personal es **PANSOFÍA**: *"aspirar a conocer de forma unificada la totalidad de lo real —de la ciencia al arte, filosofía y esoterismo incluidos— como una sola obra de aprendizaje de largo plazo. No nombra un contenedor ni un resultado: nombra el para qué…"* (`~/pkm/200 - memoria/SILO - pkm/glosario del vault.md:41-45`, acuñado 2026-11-17).

Aplicación en juegos y comparación con esa intención: `docs/research/videogames-polymath-learning.md`.

Ese glosario es explícito en dos cosas que atan este documento:

1. **Prohibe el alias.** La palabra a evitar es "polimatía"; el término canónico es PANSOFÍA. Este repo usa el término canónico.
2. **PANSOFÍA no es un contenedor.** La jerarquía declarada es `PANSOFÍA` (intención) → `dominio` → `silo` → `MOC` → nota atómica. Una biblioteca de medios **no es** un dominio de esa jerarquía: es una fuente para varios dominios a la vez.

### El puente, declarado

> **La biblioteca del arr-stack es el plano de obras completas de PANSOFÍA: no un silo de un dominio, sino el suministro de artefactos que varios dominios del vault citan como evidencia primaria.**

Tres consecuencias, y son normativas:

- **Una obra entra a la biblioteca porque un dominio la va a citar**, no porque esté buena. El asiento de primera clase del catálogo es la nota del vault que la discute.
- **La biblioteca no produce conocimiento; lo alimenta.** Todo lo que el repo guarda de una obra son hechos de identidad y bibliografía (P0+P1); lo que se piensa sobre ella vive en el vault, con procedencia (`docs/conventions/metadata-enrichment.md` §3, R3).
- **El puente es bidireccional pero asimétrico.** El vault cita la biblioteca (por identidad: TMDB id, MBID, IGDB id, DOI, ISBN); la biblioteca **nunca** lee el vault. Un library manager que dependa del conocimiento personal es un library manager roto: se cae cuando el vault se mueve.

El lado del vault de este puente —la nota que declara la relación desde PANSOFÍA hacia la biblioteca, con los cuatro dominios de arte y el criterio de admisión— se escribe en el repo PKM, no acá. Este documento es su contraparte del lado de infraestructura.

## 3. Qué **no** es

- **No es un archivo de completitud.** No hay una meta de "tener todo X". La generación completa de una consola, la filmografía entera de un director o la discografía íntegra de un sello son bibliotecas sin tesis: no admiten preguntas, sólo ocupación.
- **No es un servicio de streaming.** La reproducción es un consumidor de la biblioteca, no su propósito.
- **No es una excusa de almacenamiento.** El almacenamiento es el costo; el intent lo justifica o no lo justifica, pero nunca al revés.
- **No es un caché de la crítica.** La crítica no se cachea en la biblioteca (P3), no se scrapea a escala (las fuentes lo prohíben en los cinco dominios), y no se sustituye por un agregado de puntajes.

## 4. El estudio de ROI — la compuerta de admisión

Antes de este documento, lo único que decidía qué entraba era el gusto, o el puntaje de un agregador. La compuerta cambia eso: una obra entra cuando el estudio de ROI existe y es favorable. El estudio es corto y tiene cuatro preguntas, no cuarenta:

| # | Pregunta | Por qué |
|---|---|---|
| 1 | **¿Qué pregunta de qué dominio la cita?** | Es el puente de §2. Sin esto, no hay asiento de primera clase |
| 2 | **¿Cuánto cuesta tenerla?** (GB reales, y si compite por el mismo pool con otras patas) | El pool es finito y compartido: `docs/guides/arr-stack-storage-strategy.md` |
| 3 | **¿Cuánto cuesta *leerla*?** (horas de obra + horas de crítica; y el tiempo es el recurso escaso, no el disco) | La restricción real de un aprendizaje de largo plazo es la atención, no el almacenamiento |
| 4 | **¿Qué se pierde si no la tengo?** ¿La cita un dominio, o sólo me gustaría? | Es la prueba que separa biblioteca de deseo |

Reglas de la compuerta:

- **Un "no" en (1) es un no.** No hay admisión sin dominio que la cite.
- **(3) es la que se olvida.** Un juego de 80 horas con un ensayo de 400 páginas cuesta más que cinco películas y sus críticas. Presupuestar disco y no presupuestar atención es cómo una biblioteca se vuelve un cementerio de archivos.
- **La obra ya adquirida no queda exenta.** El estudio aplica a lo que entra; una obra que quedó sin pregunta viva se retira o se marca como residuo — no se defiende con el argumento del sunk cost.
- **La compuerta no decide gustos.** Decide orden de adquisición y qué se estudia primero. Que una obra pase no la vuelve obligatoria.

Este estudio se escribe como nota en el vault (lado PANSOFÍA), no como acta en el repo: el repo sólo necesita saber, por identidad, si la obra calificó.

## 5. Los cuatro dominios de arte y su forma

La biblioteca sirve a más de un dominio, y cada uno llega con las mismas piezas en distinta proporción —el protocolo completo está en `docs/conventions/metadata-enrichment.md`:

| Dominio | Qué es la obra | Por qué su recepción es distinta |
|---|---|---|
| Cine | la película | crítica de autor + consenso agregado; export propio como único artefacto poseído |
| Música | la grabación o la obra | crítica especializada y erudición (Grove, liner notes); los agregados están bloqueados por diseño |
| Videojuegos | el juego como sistema + autoría + banda sonora | corpus de crítica **existe** pero es de nicho y sin API; los créditos individuales son el punto débil del ecosistema de datos |
| Ciencia y literatura | el paper, el libro | recepción **eventual**, no escalar: retractaciones, PubPeer, scholarship. Un puntaje acá es un error de categoría |

## 6. Lo que este documento obliga en el resto del repo

- **Ninguna pata del arr-stack se diseña sin su tabla de planos** (§5 de `metadata-enrichment.md`). Una pata sin P0 identificado no se despliega.
- **Ningún library manager guarda crítica** (`apps/media/radarr/base/README.md:87-91` vale para toda la familia).
- **Ninguna adquisición se acopla al vault.** El flujo de adquisición es ciego al conocimiento.
- **Ningún agregado de puntajes entra sin instrumento** (R6).
- **Antes de agregar una pata nueva, se actualiza este documento.** Si la pata no se puede justificar contra §1, no es una pata: es una colección.

## 7. Referencias

- Protocolo: `docs/conventions/metadata-enrichment.md`
- Estándar y topología: `docs/guides/arr-stack-standards.md`, `docs/guides/arr-stack-topology.md`
- Almacenamiento: `docs/guides/arr-stack-storage-strategy.md`
- Criterio de proveedores: `docs/guides/torrent-provider-criteria.md`
- Precedente del plano de conocimiento: `~/pkm/anexos/fuentes-cine/00-INDEX.md`
- Intención rectora del vault: `~/pkm/200 - memoria/SILO - pkm/glosario del vault.md`
