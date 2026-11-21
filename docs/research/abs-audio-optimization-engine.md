# Audio storage optimization for ABS: reuse vs build

**Estado:** veredicto de research para T1 de [`odd/tasks/abs-audio-optimization.md`](../../odd/tasks/abs-audio-optimization.md).
**Pregunta:** ¿existe ya un engine/project de GitHub o una skill agentica de ffmpeg que resuelva la optimización de storage de audiolibros sin reinventar una solución?
**Respuesta corta:** el *codec engine* ya existe y no hay que construirlo (`ffmpeg`/`libopus`). La capa que falta es una política delgada y propia del homelab (ABX, backup, paths de ABS, verificación por API): los proyectos encontrados son wrappers genéricos o no auditan lo que nosotros necesitamos. **Reutilizar ideas y disciplina, no importar un dependency.**

## Evidencia medida en nuestros archivos

Muestra de 60 s de habla del Steiner (`_r9d4Mq0keE.mp3`, MP3 128 kbps estéreo, 960.812 bytes/min), recodificada con el ffmpeg local:

| Variante | Bytes/min | Ratio | Proyección sobre 1,1 GiB |
| --- | ---: | ---: | ---: |
| MP3 96 kbps estéreo | 720.908 | 75 % | 0,79 GiB |
| MP3 64 kbps mono | 480.620 | 50 % | 0,53 GiB |
| AAC-LC 64 kbps mono | 497.818 | 52 % | 0,55 GiB |
| Opus 48 kbps mono | 365.608 | 38 % | 0,40 GiB |
| Opus 32 kbps mono | 246.519 | 26 % | 0,27 GiB |

La diferencia entre Opus 32 y MP3 64 es ~0,26 GiB sobre 4 libros; a escala de decenas de libros es el ahorro real. El límite no es el codec: es la decisión perceptiva y la seguridad del reemplazo.

## Proyectos evaluados

| Proyecto | Qué hace realmente | Encaja | Por qué no se adopta como dependencia |
| --- | --- | --- | --- |
| [`kadykov/abopus`](https://github.com/kadykov/abopus) (MIT, README verificado) | "Fast Python tool to convert audiobooks to Opus… optimized for voice"; default **24k**, downmix estéreo→mono, "Skips already converted files; copies Opus files if already optimal", preserva metadata/carpetas/portada, paraleliza por CPU | **Referencia principal de política** | Proyecto muy pequeño; su tabla mezcla recomendaciones RFC con "empirical testing"; no trae ABX, no verifica playback en ABS, no gestiona backup ni proveniencia de generación. Reutilizar sus decisiones, no su ciclo de release. |
| [`kajisho5/ffmpeg-skill`](https://github.com/kajisho5/ffmpeg-skill) (MIT, `SKILL.md` verificado) | 42 tools con disciplina explícita: "Probe what you plan from", "Prefer lossless", "Plan with `--dry-run --json`, then run", "Keep originals", "Verify from the writer's `--json` probe" | **Disciplina de harness** | Es edición audiovisual genérica; en el mapping de salida figura `.mp3`/`.m4a`/`.flac` pero **no `.opus`**, y su regla es "never run raw `ffmpeg`/`ffprobe`". Adoptarla completa nos dejaría sin el códec que queremos. Tomar su secuencia probe→plan→dry-run→verify. |
| [`sandreas/m4b-tool`](https://github.com/sandreas/m4b-tool) (MIT, ~1,6k★) | "wrapper for `ffmpeg` and `mp4v2` to merge, split… with chapters"; acepta `--audio-bitrate 96k --audio-channels 1` | No | Empaquetado/splitting con capítulos, no optimización perceptiva ni integración ABS. |
| [`yermak/AudioBookConverter`](https://github.com/yermak/AudioBookConverter) (GPL-2.0, ~1,1k★) | GUI convierte mp3/flac/… → m4b (aac)/ogg (opus)/mp3 con "Flexible quality management" | No | Convertidor, no decide bitrate transparente; interfaz GUI. |

No se encontró una skill agentica audiobook-specific ni un optimizador que elija automáticamente el bitrate transparente o que sea *generation-loss-aware*. Los detectores de lossy (p. ej. `vamp-lossy-encoding-detector`) solo clasifican el archivo, no optimizan.

## Evidencia de códec y clientes

- [RFC 7587 §3.1.1](https://www.rfc-editor.org/rfc/rfc7587.html#section-3.1.1): "16-20 kbit/s for WB speech", "28-40 kbit/s for FB speech", "48-64 … FB mono music"; "VBR can achieve higher audio quality than CBR". → 32 kbps mono Opus está en el sweet spot de voz fullband; 48 kbps es zona de música mono, no hace falta para habla.
- [Google MUSHRA (vía README de abopus)](https://www.opus-codec.org/static/comparison/GoogleTest1.pdf): 32 kbps = 97,2/100 vs original 99,3/100; 20 kbps = 77,9/100. → 32 kbps es "casi transparente" en pruebas de habla; 24 kbps queda en la zona "buena con diferencias notables".
- [FFmpeg AAC guide](https://trac.ffmpeg.org/wiki/Encode/AAC): "for audible transparency, use 64 kBit/s for each channel"; "If in doubt use AAC-LC". → AAC-LC mono 64 kbps es el fallback de compatibilidad, no el目标.
- [ABS FAQ (verificado)](https://audiobookshelf.org/docs/faq/server/): "MP3 is supported by pretty much everything" **pero** "ABS has some outstanding issues with seeking within very long mp3 files"; "Opus … comparable quality at much lower bitrates"; "Apple has now added opus support to iOS". → Opus además resuelve el seek de nuestros MP3 de 2-9 h. La FAQ advierte que **xHE-AAC no es soportado por FFmpeg 7 o menor**: prohibido generar M4B con xHE-AAC.
- [ABS app issue #553](https://github.com/advplyr/audiobookshelf-app/issues/553): el maintainer probó iOS 18.4.1 con "opus can be direct play via streaming and downloaded and played locally". → el cliente iOS necesita versión reciente; verificar en el dispositivo real antes de aplicar a toda la librería.

## Generation loss: la restricción que nadie resuelve

Nuestros MP3 ya son el resultado de un WebM Opus de YouTube al que `ytdl-sub/youtube-vendor` le aplicó `audio_extract: mp3` ([`docs/research/spoken-audio-preset.md:9-30`](spoken-audio-preset.md)). Recodificar MP3→Opus añade una segunda generación lossy. Las pruebas de Opus muestran degradación medible al transcodificar ([GoogleTest2](https://www.opus-codec.org/static/comparison/GoogleTest2.pdf)). Por eso el preset candidato no es "convertir lo que hay": es **re-bajar la fuente y codificar una sola vez** cuando sea posible, y usar el MP3 actual solo como fallback si la fuente ya no está disponible.

## Veredicto

1. **No reinventar el encoder**: `ffmpeg` + `libopus` ya está instalado y es el estándar. No agregar dependencia de PyPI/Docker por un wrapper de 2 estrellas.
2. **Sí construir una capa delgada propia**, porque ninguna herramienta evaluada cubre el contrato del homelab: ABX antes de fijar bitrate, backup del original, rename atómico, `POST /api/libraries/<id>/scan`, verificación de duración/tamaño/cover por `GET /api/items/:id` y trazabilidad en el `title.json`. Esa capa es una política de ~200 líneas, no un engine.
3. **Preset candidato (sujeto a T2)**: Opus 32 kbps mono VBR en `.opus`, con AAC-LC 64 kbps mono como fallback documentado. Descartar MP3 re-encode salvo que el dispositivo del operador rechace Opus.
4. **SSOT**: los valores van en una convención nueva bajo `docs/conventions/`; `.agents/skills/spoken-library/SKILL.md` solo apunta a ella. `docs/research/spoken-audio-preset.md` queda como evidencia del preset de ingesta, no como norma de optimización.

## Gaps / próximos pasos

- T2 debe ejecutar ABX real sobre muestras del propio operador (no asumir "32 kbps suena igual").
- Verificar en el iOS real si el cliente de ABS hace direct play de `.opus`.
- Confirmar si los WebM originales siguen disponibles en el staging para el one-pass; si no, re-download desde YouTube con el mismo `videoId`.
- No se tocó ABS ni se sobreescribió ningún archivo durante esta research.

Engram mirror: `odd/abs-audio-optimization/tasks` (lane) — este veredicto se reflejará en el log del tracker al cerrar T1.

## A/B protocol (T2)

Muestras generadas desde `_r9d4Mq0keE.mp3` (MP3 128 kbps estéreo) en `/tmp/abs-audio-ab/` — **efímeras, no se versionan**. Dos segmentos: `speech/` (30 s desde el minuto 10) e `intro/` (20 s desde el inicio, con música). En cada carpeta:

| Archivo | Codificación | Speech | Intro |
| --- | --- | ---: | ---: |
| `00-original.mp3` | MP3 128k estéreo (referencia) | 480.812 B | 321.068 B |
| `01-opus24.opus` | Opus 24k mono VBR | 93.970 B | 56.077 B |
| `02-opus32.opus` | Opus 32k mono VBR | 123.396 B | 73.812 B |
| `03-opus48.opus` | Opus 48k mono VBR | 182.855 B | 110.127 B |
| `04-aac64.m4a` | AAC-LC 64k mono | 249.870 B | 160.369 B |
| `05-mp364.mp3` | MP3 64k mono | 240.620 B | 160.748 B |

Reproducción: escuchar `00-original.mp3` y luego los candidatos en orden aleatorio, con auriculares y volumen constante. Regla de decisión:

1. Si `02-opus32` es indistinguible en **ambos** segmentos en tres pasadas → adoptar Opus 32k mono como preset por defecto.
2. Si la música de intro se nota, pero la habla no → mantener 32k y documentar el intro como excepción conocida, o subir a 48k solo si el operador lo pide.
3. Si la habla se nota → subir a `03-opus48`; si aún se nota, `04-aac64` (fallback de compatibilidad).
4. Verificar además direct play en el dispositivo iOS real antes de aplicar a toda la librería; si Opus no reproduce, fallback `05-mp364` (misma extensión, sin cambio de `item_id`).

Nota de generation loss: no quedó ningún WebM original en el staging, así que el one-pass desde la fuente exige re-descargar por `videoId`. El harness debe aceptar explícitamente `--source <webm>` para ese caso y marcar en la proveniencia si la conversión fue one-pass o second-generation.
