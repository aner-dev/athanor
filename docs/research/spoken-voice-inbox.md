# Voice inbox: del celular al vault sin app que mantener

## Patrón (research web, probado)

`serg-markovich/local-whisper-obsidian` (y variantes: `fleetingNotes`,
`voice-notes-to-obsidian`): voice memo en el celular → sync por
Syncthing/iCloud a carpeta del host → `inotifywait` dispara faster-whisper
(CPU, local) → nota `.md` con frontmatter directo al vault. Cero cloud, cero
API keys, cero mantenimiento en el teléfono.

## Adaptación nuestra

- Carpeta sync: p. ej. `~/sync/voice-inbox/` (Syncthing ya es el vehículo
  natural; a definir en fase 2 si va al host o a un volumen).
- Watcher (patrón house `watcher-author`): audio nuevo → faster-whisper
  (mismo Job/imagen del pipeline, modelo base por default) → `.md` raw al
  inbox `001 - captura/` con `origen: voz-movil`, timestamp y duración.
- **Protocolo móvil (decisión del operador)**: las notas `origen: voz-movil`
  NUNCA se interrogan al capturar. Entran raw; el refinamiento es en PC al
  día siguiente, iniciado por el operador o por regla del vault.

## Por qué no Gentle Shell mobile

Nada que mantener en el teléfono: el celular es micrófono + sync. Toda la
inteligencia (transcripción, enrichment con progreso del Loop A, integración
PKM) corre en el host Linux. La objeción del creador (maintenance) no aplica
porque no hay app.

## Límite fase 1

El pilot valida faster-whisper con el Kabbalah; el inbox por voz queda
diseñado pero sin implementar hasta fase 2 (necesita la carpeta sync real y
el watcher corriendo donde viva el vault).
