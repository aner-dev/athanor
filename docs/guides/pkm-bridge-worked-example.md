# Ejemplo trabajado del puente PANSOFÍA ↔ biblioteca (videojuegos)

Estado: contrato documental de T5 (S4/S5/S6), `planned`: dato acordado, sin applier ni gate automático. Dato canónico: `config/arr-stack/pkm/bridge-contract.toml`. No se escribe en el vault.

**Todo el ejemplo es hipotético y sintético.** El título, la autora, los identificadores y las notas del vault no existen ni fueron verificados; sirven para mostrar la forma, no para admitir una obra.

## 1. Qué cambia, cómo se verifica, qué queda sintético

| Eje | Contenido |
|---|---|
| Qué cambia | Contrato mínimo en `config/arr-stack/pkm/bridge-contract.toml`, esta guía, y las secciones ejecutivas de `docs/research/videogames-polymath-learning.md` y `docs/conventions/metadata-enrichment.md`. |
| Cómo se verifica | `bash scripts/check-doc-links.sh docs/guides/pkm-bridge-worked-example.md docs/research/videogames-polymath-learning.md docs/conventions/metadata-enrichment.md` → PASS con 0 NEW y 0 stale. No hay prueba de hardware ni de restore. |
| Qué queda sintético | `igdb_id = 999001`, `steam_appid = 9990010`, «El invernadero de Ícaro», «Irene Vázquez», la nota citante y los importes de almacenamiento/lectura. |
| Fuera de alcance | Aplicador automático, admisión real de un título, escrituras en el vault, autores P3/P4 por IA, lanzadores y configuración de mandos (T1–T4). |

Invariantes de PANSOFÍA que sirve este task: pregunta de admisión (§2), `library_never_reads_vault` (§3), ciclo de vida irreemplazable (Q3 + T3), grafo dominio/MOC (§4) y costo de lectura/almacenamiento (Q3/Q4).

## 2. Plantilla de nota de admisión: las cuatro preguntas

La nota de admisión se escribe antes de incorporar el título. Las cuatro preguntas son obligatorias; no se sustituyen por un puntaje ni por una etiqueta de género.

```text
Título (etiqueta, no clave): El invernadero de Ícaro [hipotético]
P0/P1 disponibles: igdb_id = 999001, steam_appid = 9990010, plataforma = pc [sintético]
Nota citante en el vault: MOC — técnicas (por crear; el humano la nombra)

Q1 ¿esto sirve a la PANSOFÍA?  → sí, hipotéticamente: amplía el silo de diseño.
Q2 ¿cuál es su dominio?        → videojuegos → diseño → técnica de cámara fija.
Q3 ¿cuánto cuesta guardarlo?   → sin medir; requiere el rebuild de T3 y el presupuesto de ADR-129.
Q4 ¿cuánto cuesta leerlo?      → sin medir; el vault es texto, pero la lectura P3 es humana.

Prueba de restore (T3): pendiente. Sin restore real no hay admisión ni liberación de espacio.
Veredicto: NO ADMITIDO en este ejemplo; la plantilla demuestra la forma, no el pase.
```

La compuerta es de cuatro preguntas; la prueba de restore de T3 es un prerrequisito separado, no una quinta pregunta. Fuente de las preguntas: `upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:29,31-43`.

## 3. Cita de identidad de un solo sentido

La biblioteca (RomM/manifiesto de T4) guarda P0+P1 como caché renovable. El vault guarda P3+P4. El vault cita a la biblioteca por identidad; la biblioteca **nunca lee el vault**. No existe campo `vault_note` en el catálogo ni vínculo inverso que el library manager tenga que resolver.

Nota atómica de obra, hipotética, en el vault (no creada aquí):

```toml
kind = "work"
igdb_id = 999001          # clave primaria; sintética en este ejemplo
steam_appid = 9990010     # sólo porque es build de PC; sintético
platform_slug = "pc"
title = "El invernadero de Ícaro"  # etiqueta legible, nunca clave de join
```

- Para un título de consola se cita `igdb_id`; `steam_appid` se omite.
- Para un build de PC se citan `igdb_id` **y** `steam_appid`; el build de PC no tiene DAT verificable y no entra en la lane DAT.
- Sin `igdb_id`, el respaldo es `wikidata_qid`; un nombre parecido no es identidad.

La cita es unidireccional por diseño: mover o borrar el vault no debe cambiar nada en la biblioteca (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:38`).

## 4. Forma MOC / nota atómica para autores y técnicas

El grafo es `PANSOFÍA → dominio → silo → MOC → nota atómica` (`upstream:pkm/200 - memoria/SILO - pkm/glosario del vault.md:45`). Dos MOCs, una por eje, enlazan notas atómicas; ninguna nota atómica guarda la obra dentro de sí: la cita por id.

```text
MOC — autoras (videojuegos)
└── nota atómica kind = "author"  → Irene Vázquez [hipotética]
MOC — técnicas (videojuegos)
└── nota atómica kind = "technique" → cámara fija [hipotética]
```

Nota atómica de autora, hipotética; la procedencia y los campos P3/P4 quedan vacíos a propósito:

```text
kind = "author"
name = "Irene Vázquez"                     [sintético]
works_cited_by_id = ["igdb_id:999001"]     [sintético]
sources = []                               [el humano completa url + fecha + sha256]
P3 — crítica: pendiente. La escribe el humano en el vault; la IA no redacta este campo.
P4 — recepción propia: pendiente. La escribe el humano en el vault; la IA no redacta este campo.
```

La nota atómica de técnica usa la misma forma con `kind = "technique"`; su `works_cited_by_id` apunta a las obras por id, nunca al texto de otra nota. Los créditos individuales son un hueco conocido de IGDB (`involved_companies` no expone personas), así que el grafo de personas es una construcción del vault alimentada por P0/P1, no un campo que RomM inventa.

## 5. Límite exacto de la asistencia de IA

| La IA puede | La IA no puede |
|---|---|
| Proponer preguntas de admisión y candidatos de autoría/técnica **desde P0/P1**. | Autorizar una nota P3/P4 ni escribir crítica o recepción propia con la voz del operador. |
| Señalar contradicciones entre fuentes P0/P1 con procedencia. | Inventar `igdb_id`, `steam_appid` ni procedencia (`url`, fecha, `sha256`). |
| Preparar una nota de staging con url, fecha y `sha256`. | Escribir en el vault ni en el catálogo de la biblioteca; P2 no es identidad. |

Salida de IA = staging; aceptación, rechazo y escritura = humano. El staging nunca se convierte en P3/P4 sin revisión humana, y P3/P4 nunca vuelven a la biblioteca.

## 6. Deriva conocida (registrada, no reparada acá)

La nota del vault afirma que `docs/conventions/metadata-enrichment.md` no existe (`upstream:pkm/000 - objetivos/puente pansofia biblioteca.md:95`). Eso fue cierto el 2026-11-17 y es falso hoy: el archivo existe en este repo y en esta rama. La corrección es del operador dentro del vault; este task no edita el vault y no disfraza la afirmación como vigente.

## 7. Decisiones que siguen siendo del operador

- Elegir el título real y confirmar sus ids reales; los de este ejemplo son sintéticos.
- Completar Q3/Q4 con medición real y ejecutar la prueba de restore de T3 antes de admitir.
- Nombrar las rutas reales de las notas en el vault y escribir P3/P4 a mano.
- Aceptar o rechazar los candidatos propuestos por la IA.
- Reparar la deriva del §6 en el vault, cuando el operador lo decida.
