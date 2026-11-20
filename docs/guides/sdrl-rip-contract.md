# Contrato de volcado en el host — discos ópticos propios

Implementación: `scripts/rip-disc.sh`. Prueba hermética: `tests/scripts/test_rip_disc.sh`.
Cubre T4 (S1, S3) de `odd/tasks/games-acquisition-ingest-lane.md`.

## 1. Alcance y frontera

Este contrato convierte un disco **propiedad del operador** en bytes de staging, con
trazabilidad mínima: una pista por archivo, un SHA-1 por pista y un log por corrida.
El destino es `incoming/<platform>/<title>/`; de ahí lo toma el verificador DAT y,
después, la conversión a CHD y el writer único de la biblioteca. El orden es
**bytes → DAT → promote → publish** (`docs/guides/arr-stack-rebuild-from-scratch.md`);
la conversión y el arranque se documentan en `docs/guides/ps1-dry-run.md`.

Este script **no** es un tracker, un indexador ni un descargador: no consulta índices
Torznab/Newznab, no abre red, no elige fuentes, no aplica DAT, no convierte CHD y no
escribe en `media/games`. Un hash acá prueba integridad del volcado, **no** autorización
ni coincidencia con un DAT.

## 2. Forma del comando

```bash
bash scripts/rip-disc.sh \
  --platform psx \
  --drive /dev/sr0 \
  --out /data/inbox \
  --tool redumper \
  --title "Final Fantasy VII (USA)" \
  --run-id r1
```

| Opción | Valor | Regla |
|---|---|---|
| `--platform` | `psx` \| `ps2` | obligatoria; decide el directorio `incoming/<platform>/` |
| `--drive` | `DEVICE` | obligatoria; debe existir. Sin hook debe ser `/dev/...` |
| `--out` | `DIR` | obligatoria; raíz absoluta donde se crea `incoming/` |
| `--tool` | `redumper` \| `cdrdao` | obligatoria; sin hook debe estar en `PATH` |
| `--title` | `TITLE` | obligatorio; letras, dígitos, espacio, `.` `_` `(` `)` `+` `-`; sin `..` ni `/` |
| `--run-id` | `ID` | opcional, por defecto `r1`; `[A-Za-z0-9_-]`; único por título |
| `--help` | — | muestra el contrato y sale 0 |

El título lo escribe el operador: no se infiere de metadatos del disco ni del tool.
Esto mantiene el nombre estable entre lectoras, herramientas y corridas.

## 3. Nomenclatura y hashes deterministas

Cada corrida es un directorio propio:

```text
<out>/incoming/<platform>/<title>/<run-id>/
  track01.bin
  track02.bin          # uno por pista, numeración continua desde 01
  SHA1SUMS
  rip.log
  tool.stdout.log
  tool.stderr.log
  disc.cue             # u otros artefactos del dumper: se conservan, no se hashean
```

Reglas observables:

- Un disco de una sola pista produce `track01.bin`; no se inventa `track02.bin`.
- `SHA1SUMS` tiene una línea por pista, en orden de número de pista:
  `<sha1-minúsculas-40-hex>  trackNN.bin` (dos espacios, nombre **relativo**).
- El hash se calcula sobre el contenido de cada `trackNN.bin` con `sha1sum`; no hay
  timestamps, rutas absolutas, tamaños ni salida del tool dentro de `SHA1SUMS`.
- Dos corridas con el mismo `--platform`, `--title`, `--tool` y bytes producen el mismo
  `SHA1SUMS` aunque cambie `--run-id`. El `run-id` evita sobrescribir: si el directorio
  ya existe, el script falla en vez de mezclar resultados.
- Cualquier archivo que no siga `trackNN.bin` (por ejemplo `disc.cue` o `unrelated.txt`)
  queda en el directorio pero no entra al manifiesto de hashes.
- `rip.log` registra `tool`, `platform`, `drive`, `title`, `run_id`, `hook`, y al final
  `status=ok`/`status=fail` con `tracks=` o el código de salida del dumper. La salida
  estándar y de error del dumper se guarda en `tool.stdout.log` y `tool.stderr.log`.
- Un volcado fallido deja `rip.log` con `status=fail` y **no** genera `SHA1SUMS`; un
  conjunto de pistas con huecos (`track01`, `track03`) se rechaza igual.

## 4. Hook de inyección (sin hardware)

`RIP_DISC_TOOL_HOOK=/ruta/al/dumper` sustituye la herramienta real. Es el único camino
probado en CI; el acceso a una lectora real queda fuera de este slice.

- El hook debe ser un archivo ejecutable. Se invoca con `cwd = RUN_DIR` y argv
  posicional exacto: `TOOL PLATFORM DRIVE RUN_DIR` (en ese orden).
- Debe crear `trackNN.bin` secuenciales dentro de `RUN_DIR` y salir 0. Todo lo que
  escriba en stdout/stderr se captura en los logs de la corrida.
- Con hook, `--drive` puede ser un archivo fixture: el script sólo comprueba que
  exista, nunca lo abre ni lo monta.
- Sin hook, el tool real se invoca desde `RUN_DIR`: `redumper disc --drive "$drive"
  --retries=100` o `cdrdao read-cd --device "$drive" --datafile track01.bin disc.cue`.
  Estas dos líneas son la forma prevista, **no evidencia de hardware**: la prueba con
  disco real está pendiente del operador. En medios DVD de PS2, `cdrdao` está pensado
  para CD: el operador debe confirmar la herramienta antes de usarla en producción.

## 5. Fail-closed

| Exit | Significado |
|---|---|
| 0 | corrida completa; `SHA1SUMS` y `rip.log` con `status=ok` |
| 2 | argumento inválido o ausente, plataforma/tool fuera del conjunto, ruta no absoluta, título o `run-id` inseguro, flag desconocido |
| 3 | `--drive` inexistente (se comprueba antes de llamar al tool) |
| 4 | herramienta ausente: `redumper`/`cdrdao`, hook no ejecutable o `sha1sum` ausente |
| 5 | corrida ya existente; no se sobrescribe nada |
| 6 | fallo del dumper, pistas ausentes o no secuenciales, o fallo al calcular/escribir hashes |

El orden de las compuertas es: argumentos → dispositivo → herramientas → directorio de
corrida → dumper → pistas → hashes. Ninguna compuerta fallida crea `incoming/`, salvo
un fallo del dumper, que deja el log de esa corrida para diagnóstico. No hay modo
"continuar aunque falle": no se publica bytes sin `SHA1SUMS`.

## 6. Verificación

```bash
bash tests/scripts/test_rip_disc.sh
bash scripts/check-doc-links.sh docs/guides/sdrl-rip-contract.md
```

La suite usa un dumper fixture y un dispositivo ficticio: 70 aserciones cubren
nombrado, hashes, logs, determinismo entre corridas y todos los senderos de fallo.
No hay prueba con disco ni lectora real: esa evidencia depende de hardware del
operador y sigue bloqueada en este slice.
