# Formatos de texto: contenedor, modelo de layout, procedencia — y la doctrina de dos roles

Status: research (VEREDICTO). Fecha: 2026-11-17. ODD `odd/tasks/literature-realm.md` (T4, specs S2–S4).
Alcance: **SSOT de formatos de texto de este repo**. Todo documento posterior que afirme algo sobre un
formato de texto cita este archivo (por §) y no lo repite. Este documento **no** decide adquisición, no
bendice ninguna fuente, no opina sobre legalidad (eso está fuera de alcance, ver §10) y no reescribe el
ladder del arr-stack: eso vive en `docs/guides/arr-stack-standards.md` y
`docs/guides/arr-stack-topology.md`.

Etiquetas de evidencia (misma taxonomía que `document-management-alternatives.md`):

- **VERIFIED** — frase leída hoy (2026-11-17) en la fuente citada y transcrita abajo; la URL responde.
- **SECONDARY** — fuente terciaria (wiki, writing lab, blog) que no es la spec ni el doc oficial del proyecto.
- **REPO** — leído en este repo (`path:line`) o en el log de evidencia de `odd/tasks/literature-realm.md`.
- **INFERRED** — consecuencia de la evidencia de arriba, sin medición propia.
- **UNVERIFIED** — no se pudo abrir ni medir en este slice; se dice qué faltaría.

## 0. Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| ¿Un formato = una extensión? | **No.** Son tres ejes: contenedor, modelo de layout y procedencia. El eje que decide es la **extractabilidad del texto**, y no la fija la extensión: un PDF born-digital y un PDF escaneado son el mismo MIME y dos formatos distintos en la práctica (§1). |
| ¿PDF sirve para leer en teléfono o escuchar? | No por sí mismo. El PDF es un formato de **página fija**; el reflow y el TTS son propiedades del **modelo de layout**, no de la app que abre el archivo (§2). |
| ¿EPUB sirve para citar con número de página? | No. La paginación de un reflowable la produce el reading system en el momento de renderizar, así que "p. 199" no es una dirección estable ni citable (§5). |
| ¿Convierto el PDF a EPUB y listo? | No. La conversión es lossy por diseño y **no crea texto donde no lo hay**: una imagen de página sigue siendo una imagen (§4, §6). |
| ¿Entonces qué hacemos? | **Dos representaciones, dos roles** (§7): un objeto archival/attestation (como se adquirió, inmutable, con paginación) y un objeto working/ingestion (derivado, reflowable, descartable). |

## 1. Tres ejes, no uno

Un archivo de texto se describe con tres propiedades ortogonales. Confundirlas es el error que produce
afirmaciones del tipo "el PDF no se puede leer en el teléfono" o "el EPUB no sirve para citar": ambas son
ciertas **para un rol**, y las dos se explican por ejes distintos.

| Eje | Qué responde | Valores |
| --- | --- | --- |
| **Contenedor** | ¿en qué está empaquetado el texto? | PDF, EPUB (OCF/ZIP), MOBI, AZW3/KF8, FB2 (XML), CBZ/CBR (ZIP/RAR de imágenes), TXT, MD |
| **Modelo de layout** | ¿quién decide dónde cae cada línea? | **fijo/paginado** (el autor del archivo) vs **reflowable** (el reading system) |
| **Procedencia** | ¿de dónde salió el texto? | **born-digital** (texto nativo) vs **escaneado** (imagen de página, sin capa de texto) |

El eje decisivo es la **extractabilidad**, y se lee en la intersección de layout + procedencia, no en la
extensión:

| Caso | Modelo de layout | Texto extraíble | Comentario |
| --- | --- | --- | --- |
| PDF born-digital (exportado de Word/LaTeX/InDesign) | fijo, paginado | **sí**, glifo a glifo, con reconstrucción heurística de palabras y líneas | el texto existe pero no está estructurado (§3) |
| PDF escaneado | fijo, paginado | **no**, cero | hay una imagen por página; el texto solo aparece si algo lo reconoce (§4) |
| EPUB | reflowable por default (fijo es posible, §2) | **sí**, es markup | los caracteres son nodos de un documento XML, no dibujos posicionados (§3) |
| CBZ/CBR | fijo (secuencia de imágenes) | **no** | "a type of archive file for the purpose of sequential viewing of images" — SECONDARY: <https://en.wikipedia.org/wiki/Comic_book_archive> |
| TXT / MD | ninguno | **sí**, es el archivo mismo | MD es texto plano con estructura en la sintaxis (CommonMark 0.31.2: <https://spec.commonmark.org/>) |

**INFERRED**: por eso "elegir formato" no es elegir extensión, sino elegir qué objeto se guarda (§7) y en
qué momento se decide (en la selección, nunca en la conversión: §6).

## 2. Reflow: qué obliga la spec y qué no

Fuente normativa: **EPUB Reading Systems 3.4**, W3C Candidate Recommendation
(<https://www.w3.org/TR/epub-rs-34/>), y la spec de publicación **EPUB 3.4** (<https://www.w3.org/TR/epub-34/>).

- **El reflowable es el default y es obligatorio para el lector.** §6.1.1, VERIFIED, texto exacto:
  > "Reading systems MUST support reflowable layouts. The default value `reflowable` MUST be assumed by EPUB
  > reading systems as the global value if no `meta` element carrying the `rendition:layout` property occurs
  > in the package document metadata."

  O sea: un EPUB sin declaración de layout **es** reflowable, y ningún reading system conforme puede negarse
  a componerlo a lo ancho del viewport.

- **El layout fijo también es obligatorio, y no reflowea.** §6.1.2.1, VERIFIED:
  > "Reading systems MUST support pre-paginated layouts. Reading systems MUST produce exactly one page per
  > spine itemref when rendering."

  Un EPUB pre-paginated es un lienzo fijo: el teléfono lo escala, no lo recompone. Por eso "tengo EPUB" no
  implica "tengo reflow": el layout fijo existe justamente para el contenido cuya forma final son imágenes de
  página — la spec lo dice de SVG content documents (EPUB 3.4 §7.2.1, VERIFIED): "typically only needed for
  certain special cases, such as when final-form page images are the only suitable representation of the
  content (e.g., for cover art or in the context of manga or comic books)".

- **La paginación del reflowable la decide el lector, y la spec lo autoriza.** §6.1.1, VERIFIED: "Reading
  systems MAY apply dynamic pagination when rendering reflowable EPUB content documents." (Consecuencia para
  citas: §5.)

- **La accesibilidad del layout fijo es un problema aparte y más difícil.** W3C Group Note *EPUB
  Accessibility — Fixed Layout Challenges and Best Practices*, 02 April 2026
  (<https://www.w3.org/TR/epub-fxl-a11y/>), VERIFIED en su abstract: "outlines the goals for EPUB accessible
  fixed layout ebooks while acknowledging the challenges unique to the fixed layout format", con una sección
  §1.3 dedicada a "The limits of fixed layout accessibility". No es que el fijo sea inaccesible por
  definición; es que cumple WCAG 2.x AA **por otro camino, más caro**.

- **El TTS es opcional en la spec.** §9.1, VERIFIED: "Reading system support for text-to-speech playback is
  OPTIONAL. If a reading system has audio playback capabilities, it is strongly encouraged to provide
  text-to-speech playback functionality to improve the accessibility." **INFERRED**: la spec no promete voz;
  lo que sí garantiza es que hay una secuencia de texto para alimentar un motor de voz, y esa garantía viene
  del reflowable (§6.1.1), no de una cláusula de audio.

**Consecuencia (INFERRED)**: reflow en teléfono y TTS son **propiedades derivadas del modelo de layout**. Un
reader no "agrega" reflow a un PDF; lo re-maqueta. Y esa re-maquetación es exactamente lo que destruye la
paginación original (§5), que es lo único que el PDF tenía de más.

## 3. Extracción: el PDF no tiene palabras

El PDF es un formato de descripción de página. La spec (ISO 32000-1:2008, copia oficial gratuita publicada
por Adobe: <https://opensource.adobe.com/dc-acrobat-sdk-docs/pdfstandards/PDF32000_2008.pdf>):

- §9.4.3 "Text-Showing Operators", VERIFIED: "The text-showing operators (Table 109) shall show text on the
  page, repositioning text space as they do so."
- §9.3.3 "Word Spacing", VERIFIED: "Word spacing works the same way as character spacing but shall apply only
  to the ASCII SPACE character (20h). The word-spacing parameter, **Tw**, shall be added to the glyph's
  horizontal or vertical displacement."

Traducido: en el archivo hay **operadores que pintan glifos y desplazan el cursor**, y "palabra" solo existe
como un parámetro de separación que se aplica al código de carácter `32`. No hay objeto "palabra", ni "línea",
ni "párrafo".

El motor de extracción lo dice sin rodeos — pdfminer.six (el motor debajo de pdfplumber),
<https://pdfminersix.readthedocs.io/en/latest/topic/converting_pdf_to_text.html>, VERIFIED:

> "Most PDF files look like they contain well-structured text. But the reality is that a PDF file does not
> contain anything that resembles paragraphs, sentences or even words. When it comes to text, a PDF file is
> only aware of the characters and their placement."

> "Spaces need to be inserted between characters because the PDF format has no notion of the space character.
> A space is inserted if the characters are further apart than the `word_margin`."

Y el algoritmo es explícitamente heurístico (misma página, VERIFIED): agrupa caracteres por **bounding box**
usando `char_margin` (distancia horizontal máxima) y `line_overlap` (solape vertical mínimo) para formar
líneas, y luego agrupa líneas en cajas. Los umbrales son parámetros del usuario, no del archivo.

pdfplumber expone esa misma realidad como API — `.extract_words(x_tolerance=3, x_tolerance_ratio=None,
y_tolerance=3, keep_blank_chars=False, use_text_flow=False, ...)` y `.extract_text(...)` que "collates all of
the page's character objects into a single string" (VERIFIED en el README/API del proyecto,
<https://pypi.org/project/pdfplumber/>; el sitio readthedocs del proyecto devolvió 404 desde este host el
2026-11-17 — ver §10). Que la reconstrucción de palabras dependa de una **tolerancia en puntos** es la
definición operativa de "no hay palabras": hay que decidirlas.

**Ligaduras: caso abierto por diseño.** La doc de pypdf lista la decisión como pregunta sin respuesta
canónica (VERIFIED, <https://pypdf.readthedocs.io/en/stable/user/extract-text.html>): "Ligatures: The Unicode
symbol U+FB00 is a single symbol ﬀ for two lowercase letters 'f'. Should that be parsed as the Unicode symbol
'ﬀ' or as two ASCII symbols 'ff'?" Una ligadura es **un glifo para dos grafemas**; el archivo no dice cuál de
las dos respuestas querés, así que cada extractor elige. (Esta es la razón por la que "ligadura fuera del
alcance" es correcto en el sentido fuerte: no es un bug pendiente, es una decisión que el formato no contiene.)

**EPUB, en cambio, no tiene paso de reconstrucción de glifos.** Un EPUB es un contenedor ZIP (OCF) con
documentos XHTML dentro; la spec define el tipo así (EPUB 3.4 §1.2, VERIFIED): "XHTML content documents are
expressed using the XML syntax". Extraer texto es recorrer nodos de un documento: no hay coordenadas que
interpretar.

## 4. OCR: dónde está la frontera exacta

OCRmyPDF define la frontera por sí solo — <https://ocrmypdf.readthedocs.io/en/latest/advanced.html>, VERIFIED:

> "If a page in a PDF seems to have text, by default OCRmyPDF will exit without modifying the PDF. This is to
> ensure that PDFs that were previously OCRed or were 'born digital' rather than scanned are not processed."

Y el modo forzado, VERIFIED en la misma página (§ "When OCR is skipped"): si se pasa `--mode force` (alias
legacy `--force-ocr`, verificado en la tabla de modos de v17) "all pages will be rasterized to images,
discarding any hidden OCR text, rasterizing any printable text, and flattening form fields or interactive
objects into their visual representation".

Dos conclusiones, ambas **INFERRED** y ambas importantes:

1. Detectar "esto es un escaneo" es una operación trivial y confiable (¿hay texto?), así que el par
   born-digital/escaneado no es una impresión subjetiva: es una medición.
2. El OCR **no mejora** un PDF con texto: lo destruye y lo reconstruye. Sobre un born-digital es una pérdida.

**Calibre no hace OCR: consume el que ya existe.** La doc de conversión dice, VERIFIED
(<https://manual.calibre-ebook.com/conversion.html>): "Some PDFs are made up of photographs of the page with
OCRed text behind them. In such cases calibre uses the OCRed text, which can be very different from what you
see when you view the PDF file." Y en la misma sección, entre las limitaciones de entrada: "Complex,
multi-column, and **image based documents are not supported**". Verificado además sobre la página completa de
opciones de `ebook-convert` (<https://manual.calibre-ebook.com/generated/en/ebook-convert.html>): cero
menciones de OCR entre las opciones; los controles de PDF son `--pdf-engine {calibre, pdftohtml}` y regexes de
header/footer. **INFERRED**: calibre no tiene etapa de reconocimiento; una página sin capa de texto sale como
página sin capa de texto.

**Estado del host (REPO)**: `document-management-alternatives.md:38` midió el 2026-11-16 `tesseract` y
poppler (`pdftotext`, `pdftoppm`) presentes y **`ocrmypdf` MISSING**. Traducido a operación: hoy un pre-pase
de OCR es `pdftoppm` + `tesseract` en dos pasos, no un comando con `--mode`. Eso es tooling, no doctrina; la
doctrina es que **el OCR es una decisión por documento**, no un paso del pipeline de import.

## 5. Lo que el PDF sí tiene y el reflowable no puede tener

Paginación por dirección. Un PDF es una secuencia de páginas con un rectángulo fijo cada una, y el render de
una página dada **no depende del dispositivo**: el archivo dice qué va en la página 199. Eso es lo que hace
que "p. 199" sobreviva al cambio de teléfono, de tamaño de fuente y de año.

Un reflowable no puede ofrecer eso, y la spec lo dice: la paginación es "dynamic" y la aplica el reading
system (§6.1.1, citado en §2). La página 199 de tu teléfono es otra página 199 en el mío, y la de mañana con
fuente más grande es otra distinta. **Una paginación que depende del lector no es una dirección citable.**

Esto no es una preferencia bibliotecaria: está en el estándar de citación que usamos. APA 7 exige localizador
para cita directa (SECONDARY: Purdue OWL, que reproduce la regla —
<https://owl.purdue.edu/owl/research_and_citation/apa_style/apa_formatting_and_style_guide/in_text_citations_the_basics.html>):
la cita parentética lleva autor, año y **número de página**; y explícitamente "Direct quotations from sources
that do not contain pages should not reference a page number. Instead, you may reference another logical
identifying element: a paragraph, a chapter number, a section number, a table number, or something else." (La
página normativa de APA está detrás de un WAF que devolvió 403/Incapsula desde este host el 2026-11-17: la
regla se cita por el OWL y queda marcada SECONDARY — §10.)

**INFERRED, y es la asimetría que sostiene todo el resto:**

| | PDF (born-digital) | Reflowable |
| --- | --- | --- |
| reflow en teléfono | no (re-maquetar = otro objeto) | sí, garantizado por spec |
| TTS | depende del lector y del texto extraído | alimentable desde el markup |
| dirección citable | **página estable por archivo** | solo capítulo/sección (substituto APA), nunca página |
| fidelidad visual | total | la define el lector |

Ninguna de las dos columnas gana. Por eso se guardan las dos (§7) y por eso la elección de formato no es una
decisión única.

## 6. La conversión: qué pasa de verdad

Todo lo de esta sección sale de la doc de calibre (**VERIFIED**, mismo URL de `conversion.html` salvo donde
se indique), y es la fuente que decide.

- Diagnóstico del propio conversor: "PDF documents are one of the worst formats to convert from. They are a
  fixed page size and text placement format. Meaning, it is very difficult to determine where one paragraph
  ends and another begins."
- Por eso el conversor tiene un parámetro para adivinar párrafos: "**Line un-wrapping factor** ... Valid values
  are a decimal between 0 and 1. The default is 0.45, just under the median line length." Un default que se
  define por debajo de la longitud mediana de línea es la confesión de que el límite de párrafo no está en el
  archivo.
- Contaminación de página: "they often have headers and footers as part of the document that will become
  included with the text" — de ahí `--pdf-header-regex` / `--pdf-footer-regex`, que "only looks at the last
  line of a page and works only with the calibre PDF engine" (VERIFIED en `ebook-convert.html`). El número de
  página no se preserva: se filtra con regex y a veces sobrevive.
- Pérdida estructural, en lista: "Links and Tables of Contents are not supported"; "PDFs that use embedded
  non-Unicode fonts to represent non-English characters will result in garbled output"; ligaduras: "Some PDFs
  use special glyphs to represent ll or ff or fi, etc. Conversion of these may or may not work".
- Veredicto del conversor: "To re-iterate PDF is a really, really bad format to use as input. If you absolutely
  must use PDF, then be prepared for an output ranging anywhere from decent to unusable, depending on the
  input PDF."
- Y no es el orden recomendado por el proyecto: el FAQ ordena las mejores fuentes de conversión "In order of
  decreasing preference: LIT, MOBI, AZW, EPUB, KEPUB, AZW3, FB2, FBZ, DOCX, HTML, PRC, ODT, RTF, PDB, TXT,
  PDF" — el PDF va **último, detrás de TXT**, y la misma página lo dice sin anestesia: "PDF is a terrible
  format to convert from." (<https://manual.calibre-ebook.com/faq.html>, VERIFIED).

**Escaneos**: combinando §4 (calibre no reconoce; "image based documents are not supported") con esta sección,
un PDF escaneado convertido a EPUB sale como **páginas-imagen**: cero palabras recuperadas, porque nadie las
reconoció. Con un pre-pase de OCR el techo deja de ser cero, pero el piso sigue siendo el error del OCR más
el error de la re-maquetación.

**SECONDARY + UNVERIFIED**: los reportes de terceros que miden cuántas palabras sobreviven de un escaneo
convertido —incluso con OCR previo— apuntan a valores cercanos a cero. Son blogs, no mediciones nuestras, y
las cifras concretas **no quedaron capturadas en la evidencia de este slice**, así que acá se afirma solo el
mecanismo (§4 + arriba) y se deja la cifra como UNVERIFIED (§10). No se transcribe ningún número que no
hayamos leído.

**INFERRED — el principio que ordena todo**: la conversión **no puede rescatar una mala selección**. Puede
degradar una buena. Por lo tanto la decisión de formato vive en el momento de **selección** (qué objeto se
adquiere/acepta y en qué tipo), nunca en el momento de conversión.

## 7. La doctrina: dos representaciones, dos roles

Consecuencia directa de §1–§6, y la parte que el ADR registra. No es "siempre ebook" ni "siempre PDF": son
**dos objetos con dos roles**, y cada uno se justifica por una propiedad del formato, no por preferencia.

| | **archival / attestation** | **working / ingestion** |
| --- | --- | --- |
| qué es | el objeto como se adquirió, byte a byte | un derivado, regenerable desde el archival |
| formato | el que llegó (típicamente PDF born-digital) | reflowable (EPUB, o texto extraído) |
| inmutable | sí: es la evidencia de qué se adquirió | no: se puede tirar y rehacer |
| se hashea | sí (identidad de la atestación) | opcional, para trazabilidad del derivado |
| lo que solo él tiene | **paginación estable** (§5) y fidelidad visual | **reflow + TTS** (§2) y texto para extracción/embeddings (§3) |
| lo que no puede hacer | reflow, voz, extracción limpia | citar por página |
| costo de equivocarse | alto: si se descarta, se perdió la atestación | nulo: se regenera |

Justificación **en términos intrínsecos al formato** (nada de salud, nada de longevidad de hardware):

1. El modelo de layout decide reflow y TTS (§2). No se negocia con software: se negocia eligiendo otro objeto.
2. La paginación del PDF es la única dirección citable que existe entre los formatos de este documento (§5),
   y desaparece en cuanto se re-maqueta.
3. La conversión es lossy y de una sola dirección en la práctica (§6): derivar working desde archival es
   barato; reconstruir el archival desde el working, imposible.
4. La calidad de extracción es función de la **procedencia**, no del esfuerzo posterior (§3, §4): un escaneo no
   se vuelve born-digital.

Corolario, y nada más que un corolario: las reglas de higiene nocturna / protocolo de longevidad **no** son la
premisa de esta doctrina ni se citan como justificación — a lo sumo, un lector con reflow habilita leer sin
zoom en la cama, que es un efecto, no un fundamento (S4).

**Lo que esta doctrina no dice**: no dice qué fuente adquirir, no dice que el PDF sea mejor o peor libro, no
autoriza descartar el archival después de derivar, y no implica que todo libro tenga las dos representaciones
(hay libros que solo existen en un formato, y eso se registra como tal, no se "arregla").

## 8. Tabla de veredicto por formato

| Formato | Modelo de layout | Extracción de texto | Reflow / TTS | Fidelidad de cita | Rol en este homelab |
| --- | --- | --- | --- | --- | --- |
| **PDF born-digital** | fijo, paginado (ISO 32000; §3) | glifos + posiciones; palabras y líneas reconstruidas por tolerancia (§3) | ninguno nativo; el TTS depende del lector y del texto extraído | **alta**: página estable por archivo (§5) | **archival/attestation**; derivar working antes de leerlo en teléfono |
| **PDF escaneado** | fijo, paginado | **cero** sin OCR; imagen por página (§4) | ninguno | la página existe, el texto no (cita visual) | archival tal cual; working **solo** con un OCR explícito por documento (§4) |
| **EPUB** | reflowable por default; fijo posible (§2) | DOM de XHTML, sin reconstrucción de glifos (§3) | **sí** (RS `MUST` reflowable; TTS opcional en la spec, §2) | baja: la página la produce el lector (§5) | **working/ingestion** por defecto |
| **MOBI** | formato Mobipocket de texto en flujo (`Mobi6`/KF7), con un flag EXTH `fixed-layout` para casos especiales — SECONDARY: <https://wiki.mobileread.com/wiki/MOBI>; "MOBI books can be of two types Mobi6 and KF8" (calibre FAQ, VERIFIED) | parseo propietario | sí en Kindle | baja | no es objetivo de acopio; si aparece, derivar (§6) |
| **AZW3 / KF8** | reflowable; "basically a compiled ePub", incluye una base MOBI por compatibilidad — SECONDARY: <https://wiki.mobileread.com/wiki/KF8> | ídem | sí | baja | ídem MOBI. Nota Amazon: desde marzo 2025 no acepta MOBI para fixed-layout; EPUB sí (KDP, VERIFIED: <https://kdp.amazon.com/en_US/help/topic/G200634390>) |
| **FB2** | reflowable: "describes the eBook's structure, rather than defining its layout", un solo XML con imágenes base64 — SECONDARY: <https://en.wikipedia.org/wiki/FictionBook> (schema: <http://www.fictionbook.org/index.php/Eng:XML_Schema_Fictionbook_2.1>) | parser XML | sí en lectores FB2 | baja | ídem MOBI/AZW3 |
| **CBZ / CBR** | fijo: secuencia de imágenes (§1) | **cero** (no hay capa de texto) | no | n/a (no hay texto que citar) | carril comics/manga: `docs/research/manga-comics-lane.md`; no es un formato de literatura textual |
| **TXT** | ninguno | directa | sí | ninguna (no hay página ni estructura) | working mínimo / intermedio de pipeline |
| **MD** | ninguno; estructura en la sintaxis (CommonMark, §1) | directa | sí | ninguna | working de notas propias; nunca archival de un libro ajeno |

## 9. Nota de formato en la adquisición

Solo el hecho de formato; nada de legalidad (§10).

- **REPO** (`odd/tasks/literature-realm.md`, L3): el importador ya pondera por tipo — `Quality.PDF` peso 5
  contra EPUB 11, AZW3 12, MOBI 10 — así que un perfil default prefiere EPUB y un "upgrade automático"
  reemplaza el archivo de menor peso. Consecuencia: **el formato se decide en la selección**, y el importador
  ya tiene una opinión al respecto; la nuestra es §7.
- **REPO** (mismo log, L5): el proveedor denegado no vende títulos por unidad; lo pagado es una donación
  (acceso de miembro por API, sin search API declarada) y un nivel enterprise (SFTP sobre la colección
  completa). El camino de un usuario individual es el índice de metadata + plano torrent.
  See XREF-005 in docs/research/external-research-index.md.
- **UNVERIFIED**: que el proveedor denegado exponga un **filtro por tipo de archivo** y distribuya
  epub/pdf/mobi/azw3. El sitio primario no resolvió desde este host el 2026-11-17 (DNS/conexión: `curl`
  sin respuesta), así que la afirmación queda como reportada por la investigación de la feature, no
  re-verificada acá. Lo que sí se sigue de ella, si es cierto: **el PDF no es la única opción** en la
  selección, y por lo tanto elegir formato es una decisión disponible, no una restricción del proveedor.
  See XREF-005 in docs/research/external-research-index.md.
- Si el filtro no existiera, la doctrina **no cambia**: se registra el formato que llegó como archival y se
  deriva el working lo antes posible (§7). Lo único que cambia es cuánto margen hay en la selección.

## 10. Fuera de alcance y UNVERIFIED

Fuera de alcance, explícito: **legalidad o conveniencia de cualquier fuente de adquisición** (vive en otro
feature, S7); el ladder y la topología del arr-stack (`docs/guides/arr-stack-standards.md`,
`docs/guides/arr-stack-topology.md`); y el protocolo de salud/longevidad como premisa (§7, corolario).

UNVERIFIED en este slice, con lo que faltaría para cerrar cada uno:

1. **Filtro por tipo de archivo del proveedor denegado** — el sitio primario no resolvió (§9). Cerraría con
   una lectura del sitio desde una red donde resuelva, o con la evidencia curada; See XREF-005 in
   docs/research/external-research-index.md.
2. **Cifras de recuperación de palabras en conversión de escaneos** — son blogs (SECONDARY) y las cifras no
   están capturadas (§6). Cerraría midiendo en este host: un PDF escaneado → `ebook-convert` → conteo de
   palabras, con y sin pre-pase de OCR.
3. **Sin medición propia de OCR ni de extracción**: no se corrió ningún benchmark acá. `ocrmypdf` además no
   está instalado (`document-management-alternatives.md:38`, medido 2026-11-16).
4. **pdfplumber**: su sitio readthedocs devolvió **404** desde este host el 2026-11-17; la API se leyó en la
   página de PyPI del proyecto (§3). La URL de readthedocs no se cita como fuente viva.
5. **APA**: la página normativa está detrás de un WAF (403/Incapsula) desde este host; la regla de localizador
   se cita vía Purdue OWL, marcada SECONDARY (§5).
6. **MOBI/AZW3/FB2**: los detalles internos vienen de MobileRead y Wikipedia, SECONDARY; no se leyó ninguna
   spec de Amazon (no hay pública). Lo que sí es VERIFIED es el estado de MOBI en KDP (§8).

## Fuentes

Normativas y de proyecto (VERIFIED hoy, 2026-11-17): EPUB RS 3.4 <https://www.w3.org/TR/epub-rs-34/> (¶6.1.1,
6.1.2.1, 9.1) · EPUB 3.4 <https://www.w3.org/TR/epub-34/> (§1.2 terminología "XHTML content document") · W3C
Group Note *EPUB Accessibility — Fixed Layout Challenges and Best Practices* <https://www.w3.org/TR/epub-fxl-a11y/>
(abstract, §1.3) · ISO 32000-1:2008, copia Adobe <https://opensource.adobe.com/dc-acrobat-sdk-docs/pdfstandards/PDF32000_2008.pdf>
(§9.3.3, §9.4.3) · pdfminer.six <https://pdfminersix.readthedocs.io/en/latest/topic/converting_pdf_to_text.html>
· pypdf <https://pypdf.readthedocs.io/en/stable/user/extract-text.html> · pdfplumber
<https://pypi.org/project/pdfplumber/> · OCRmyPDF <https://ocrmypdf.readthedocs.io/en/latest/advanced.html> ·
calibre conversión <https://manual.calibre-ebook.com/conversion.html> · calibre FAQ
<https://manual.calibre-ebook.com/faq.html> · calibre `ebook-convert`
<https://manual.calibre-ebook.com/generated/en/ebook-convert.html> · CommonMark <https://spec.commonmark.org/>
· KDP formatos <https://kdp.amazon.com/en_US/help/topic/G200634390>.

SECONDARY: Purdue OWL (APA, localizador) <https://owl.purdue.edu/owl/research_and_citation/apa_style/apa_formatting_and_style_guide/in_text_citations_the_basics.html>
· MobileRead KF8 <https://wiki.mobileread.com/wiki/KF8> · MobileRead MOBI <https://wiki.mobileread.com/wiki/MOBI>
· Wikipedia FictionBook
<https://en.wikipedia.org/wiki/FictionBook> · FictionBook2 schema <http://www.fictionbook.org/index.php/Eng:XML_Schema_Fictionbook_2.1>
· Wikipedia Comic book archive <https://en.wikipedia.org/wiki/Comic_book_archive>.

REPO: `odd/tasks/literature-realm.md` (L3, L5) · `docs/research/document-management-alternatives.md:38`
(tooling de OCR del host) · `docs/research/manga-comics-lane.md` · `docs/guides/arr-stack-standards.md` ·
`docs/guides/arr-stack-topology.md`.

Consumidores: el ADR que registra §7 (S3) cita este documento en una línea y no repite el análisis. Ese ADR
se numera al autorarse: `127` ya está tomado en esta base por `docs/adr/127-mise-task-cluster-target-declaration.md`.
