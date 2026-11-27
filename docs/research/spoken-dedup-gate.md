# Gate de dedup: no transcribir lo que ya existe como texto

## Regla

Antes de disparar el Job de transcripción, match normalizado
(minúsculas, sin puntuación) de `título + autor` contra el inventario de la
biblioteca de texto (pipeline PDFs). Match → se linkea el texto existente y el
Job NO corre. Sin match → gap, se transcribe.

## Dónde corre el gate (GP2 resuelto)

Workstation-side, en el momento del vendoreo — no en el cluster. Motivo: la
biblioteca vive en el vault personal del operador; un Job del cluster husmeando
el vault invierte la frontera. El cluster solo transcribe lo que le llega con
marca `gap`.

## Excepciones

- La voz del operador (voice memos del celular) **siempre es gap**: se
  transcribe sin pasar por el gate.
- Audiolibros cuya edición-audio difiere del texto (resumidos, dramatizados,
  con música/comentario como los AMA): el operador puede forzar `gap` con
  override manual. Default = match manda.

## Traza

La decisión queda en el frontmatter de la nota PKM:
`dedup: matched:<id-texto> | gap | gap-forced`.
