# Scout: audiobook-harness repos (veredicto)

Fecha: 2026-11-18. Un solo rondín (suficiente: los 4 repos se deciden por
doctrina existente, no por benchmarks).

## heartleo/zlib — RECHAZADO (doctrina, no técnica)

Z-Library CLI + TUI + MCP + agent skills. Bien construido (Go, skills
publicadas, MCP con modo read-only). Pero:
- Z-Library está en la DENY list de `~/pkm/book-metadata-sources-reference.md`
  (indictment criminal EDNY 2022): usarlo mete ese linaje al sistema y
  contradice una decisión propia ya tomada (el lane pdf-acquisition también
  la excluye).
- Es para ebooks de texto (EPUB), no audiobooks: tipo de dato equivocado
  para este lane.
- Lo rescatable es la FORMA (CLI + MCP + skills versionadas), no la
  herramienta. Esa forma ya la usamos.

## readest/readest — NO ADOPTADO (categoría equivocada)

Reader open-source (rewrite de Foliate, Tauri, EPUB/PDF/Audiobook/TTS/
read-along, sync). Es una UI de lectura, no una pata de adquisición:
no descarga, no transcribe, no gestiona bibliotecas servidas. Para el
harness no aporta nada que ABS + vault no cubran.
- Seguimiento futuro (no este lane): el patrón **read-along** (EPUB + MP3
  frase-alineados) es la UX que algún día puede unir tu biblioteca de
  texto con la hablada. Anotado, no accionado.

## lorenzodifuccia/safaribooks — RECHAZADO (muerto + ToS)

Baja EPUBs de Safari/O'Reilly con cuenta propia. Sin mantenimiento (login
roto por cambios de API), requiere suscripción paga, y es texto, no audio.
El patrón de sesión por cookies es conocido; nada que adoptar.

## danielmiessler/Fabric — PATRÓN PRESTADO, HERRAMIENTA NO ADOPTADA

Framework agéntico CLI (patterns = prompts versionados, `yt URL | fabric -p
extract_wisdom`, REST API, flags STT). Tu instinto era correcto: en Gentle
Shell es redundante — el agente YA es la interfaz, no necesita otro CLI
para hablar con modelos (que además pide sus propias provider keys).
- Lo que SÍ se toma: el concepto **pattern** (prompt versionado + transcript
  pipeable) como forma de nuestras skills del vault. Sin worktree separado,
  sin instalación.
- `analyze_spiritual_text` y `extract_wisdom` son los molde a adaptar, no a
  importar.

## Conclusión

Ninguno de los 4 se adopta. Uno presta forma (Fabric patterns), uno queda
en radar UX (read-along), dos se rechazan con causa registrada (zlib por
DENY legal, safaribooks por muerto + ToS).
