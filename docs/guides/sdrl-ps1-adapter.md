# Adapter PS1 — discos propios con verificación DAT

Status: Active (`feat/sdrl-ps1-disc-adapter`, base `forgejo/main@524ca3de`). Spec: `odd/tasks/sdrl-ps1-disc-adapter.md` S2, S4-S6.
Contrato del driver: `docs/conventions/acquisition-sdrl.md`. Topología de bytes: `docs/guides/sdrl-ingest-pipeline.md`. Motor previo (procedencia + manifiesto + conversión): `docs/guides/rom-acquisition.md`.
Este documento describe **cómo se opera** el primer adapter de bytes de juego. No provee ni transporta firmware ni obras: los bytes son discos del operador, y el adapter no descarga nada.

## 1. Qué es, en una línea

**`sdrl_ps1_disc` (`PS1DiscDriver`) toma volcados `.cue`/`.bin` que ya están en el disco del operador, los identifica contra un DAT estilo Redump por tamaño + CRC32 y, sólo si coinciden, devuelve el artefacto como promovible.** Si no coinciden, el artefacto se queda en cuarentena con su motivo.

Es el adapter de la fuente `ps1-own-media`, `source_type=own_media`, con un grantor nombrado por corrida. Las cuatro cosas que **no** hace:

| No hace | Por qué |
|---|---|
| **no descarga ROMs** | el adapter lee directorios locales; no hay cliente HTTP en el camino (S4) |
| **no descarga ni genera BIOS** | el firmware es otra cosa y vive en la config del emulador (`docs/guides/sdrl-ingest-pipeline.md` §6) |
| **no adivina identidad** | sin DAT, o con un mismatch, el veredicto es `UNVERIFIED` y el artefacto no avanza (S5) |
| **no escribe en `media/games`** | el único writer de la biblioteca es el gestor DAT (`docs/adr/129-arr-stack-games-leg.md` §2) |

## 2. Contrato de entorno

Dos variables, nada más. Ambas son **entradas del operador**: el adapter no las busca, no las completa y no las cachea.

| Variable | Forma | Qué significa |
|---|---|---|
| `SDRL_PS1_SOURCE_DIRS` | directorios separados por `:` | un directorio **por disco**, en orden de disco; cada uno contiene el volcado de ese disco (`.cue` + su(s) `.bin`) |
| `SDRL_PS1_DAT` | ruta a un archivo | DAT estilo Redump en XML con **tamaño y CRC32** por entrada (y MD5/SHA1 cuando el DAT los trae) |

Reglas del contrato de entorno, cada una con consecuencia medible:

- **El orden es jerárquico: primero el directorio declarado, después orden natural de `.cue` dentro de él.** Concat `.../ff7-disc1:.../ff7-disc2` produce dos discos en ese orden; si un directorio contiene varios `.cue`, se ordenan con orden natural (`Disc 2` antes que `Disc 10`), pero un directorio por disco es la forma explícita de fijar la secuencia.
- **El orden de `SDRL_PS1_SOURCE_DIRS` es el orden de discos.** Es lo que después se escribe en el `.m3u` (§5); invertirlo produce una partida que arranca en el disco equivocado.
- **Sin `SDRL_PS1_DAT` no hay verificación, y sin verificación no hay promoción.** El DAT se aporta; no está versionado en el repo y el adapter no lo descarga.
- **El DAT describe el volcado, no el contenedor.** Un DAT de Redump PS1 está hecho sobre `.cue`/`.bin`; verificar contra él un `.chd` ya convertido no matchea nunca (misma regla "verificar antes de convertir" que `docs/research/sdrl-bytes-source-adapters.md` fija para GameCube).

La raíz del corpus sigue siendo la del engine: `--library DIR` > `SDRL_ROMS_ROOT` > `~/roms`.

## 3. Identidad: tamaño + CRC32 (y MD5/SHA1 cuando el DAT los trae)

El veredicto del adapter se apoya en el único par que el DAT de Redump garantiza para CD: **tamaño exacto en bytes + CRC32**. Cuando la entrada del DAT trae además MD5 o SHA1, se comparan también; cuando no los trae, no se inventan (`scripts/sdrl_dats.py` es el helper que aplica esa regla).

El DAT que se aporta tiene una sola forma: `datafile` → `game` → `rom`, con `size` y `crc` obligatorios en cada `<rom>`.

```xml
<datafile>
  <game name="Final Fantasy VII (USA) (Disc 1)">
    <rom name="Final Fantasy VII (USA) (Disc 1).bin"
         size="644544912" crc="1a2b3c4d" md5="..." sha1="..."/>
  </game>
</datafile>
```

| Situación | Veredicto | Qué pasa después |
|---|---|---|
| tamaño y CRC32 coinciden con una entrada del DAT | `VERIFIED` | el artefacto es promovible |
| tamaño o CRC32 difieren | `UNVERIFIED` | queda en cuarentena con el motivo; `promote` lo rechaza |
| no hay `SDRL_PS1_DAT`, o el disco no está en el DAT | `UNVERIFIED` | igual que arriba: no se promueve |

**Un hash prueba identidad, no procedencia.** Que el volcado matchee el DAT prueba que los bytes son los del disco; de dónde salieron y bajo qué concesión se registra aparte, en los campos opcionales `source_type` y `grantor` del manifiesto (`docs/guides/rom-acquisition.md` §4).

## 4. La secuencia completa

Cuatro pasos, en este orden, más un chequeo previo del registry. El orden no es estilo: el registry decide antes de escribir bytes y la verificación corre antes de convertir.

```bash
# el operador aporta las dos entradas
export SDRL_PS1_SOURCE_DIRS="/mnt/dumps/ff7-disc1:/mnt/dumps/ff7-disc2:/mnt/dumps/ff7-disc3"
export SDRL_PS1_DAT="/mnt/dumps/redump-psx.dat"

# 0. estado del registry: la fuente tiene que estar ON (los placeholders de otras
#    plataformas siguen OFF y no resuelven nada)
scripts/sdrl.py sources

# 1. resolve: qué ve el driver, sin mover un solo byte
scripts/sdrl.py resolve --source ps1-own-media

# 2. acquire: procedencia -> staging -> alta como incoming/ (manifiesto de rom-acquire.py)
scripts/sdrl.py acquire --source ps1-own-media
```

`acquire` imprime el `Artifact` completo: `path` en `incoming/`, `sha256` y `size` medidos, y `verification` con el método aplicado. **Ese `verification` es lo que decide el paso 4** — si dice `UNVERIFIED`, no hay promoción posible.

```bash
# 3. conversión para el emulador: un solo llamado, discos en orden
#    (cada ruta es el `path` que imprimió acquire para ese disco)
scripts/ps1-ingest.sh "<ruta disco 1>.cue" "<ruta disco 2>.cue" "<ruta disco 3>.cue" \
                      --out ~/roms/incoming

# 4. promoción: sólo acepta VERIFIED, y el archivo es el que quedó en incoming/
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform psx --title "Final Fantasy VII" \
    --source-type own_media --grantor "disco propio PS1 <serial>" \
    --verification VERIFIED
```

| Paso | Quién lo hace | Efecto observable |
|---|---|---|
| 0 `sources` | engine | `ON ps1-own-media … own_media / <grantor>`; los placeholders OFF imprimen su `disabled_reason` |
| 1 `resolve` | driver | `Candidate[]` en JSON: afirmaciones, cero bytes movidos |
| 2 `acquire` | engine + driver | archivo en `incoming/` + línea en `manifest.jsonl` |
| 3 `ps1-ingest.sh` | `chdman` | `.chd` verificado (el veredicto es el exit code) y `.m3u` si hay más de un disco |
| 4 `promote` | engine | `verified/psx/<archivo>` + línea en `enrichment/inbox.jsonl` |

Códigos de salida del engine (`scripts/sdrl.py`), que son el dialecto de `rom-acquire.py`:

| Código | Significado | Cuándo aparece en la secuencia PS1 |
|---|---|---|
| 0 | ok | — |
| 2 | uso inválido / fuente desconocida | `--source` mal escrito |
| 3 | archivo o adaptador ausente | `SDRL_PS1_SOURCE_DIRS` apunta a directorios vacíos |
| 7 | la fuente está deshabilitada por config (`enabled: false` en el registry) | placeholder OFF; la falta de `--grantor` no corta acá |
| 8 | manifiesto inconsistente | `rom-acquire add` no registró el archivo, o el hash cambió tras promover |
| 9 | verificación no `VERIFIED` / artefacto no promovible | DAT ausente o mismatch, `--verification UNVERIFIED` |

## 5. Multi-disco: `.m3u` en orden de discos

Un juego de PS1 con varios CDs no es un set: es una **secuencia**. El adapter escribe el `.m3u` de staging en el orden de `SDRL_PS1_SOURCE_DIRS`; después `scripts/ps1-ingest.sh` escribe el `.m3u` de los `.chd` cuando recibe más de un disco.

- **El `.m3u` es el artefacto que abre el emulador**, no un índice decorativo: DuckStation sigue el orden de líneas para pedir el disco siguiente.
- **El orden sale del argumento, no del nombre del archivo.** `ps1-ingest.sh` escribe una línea por `.chd` en el orden en que los recibió; si el orden de `SDRL_PS1_SOURCE_DIRS` está mal, la secuencia queda mal.
- **La identidad sigue siendo por disco.** Cada `.cue`/`.bin` se verifica contra su propia entrada del DAT; un `.m3u` no tiene CRC32 y no se verifica.
- **Se promueve el artefacto, no el índice.** `promote` recibe el archivo que `acquire` registró en `manifest.jsonl`; el `.m3u` acompaña al juego, no lo reemplaza.

Caso que este documento fija como prueba: **FF7 de tres discos** (S6) — tres directorios, tres entradas de DAT, un `.m3u` con tres líneas en orden.

## 6. `UNVERIFIED` nunca se promueve

La compuerta de la promoción es explícita y no tiene excepción "para probar rápido":

```bash
# rechazo observable, sin tocar verified/ ni el inbox
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform psx --title "Final Fantasy VII" \
    --source-type own_media --grantor "disco propio PS1 <serial>" \
    --verification UNVERIFIED
# ERROR: no se promueve sin verificación VERIFIED (verificación observada: UNVERIFIED)
# exit 9
```

- **El engine re-mide al promover.** `promote` calcula el `sha256` del archivo destino y lo compara con el del origen: si difieren, exit 8 y el artefacto no queda publicado con nombre definitivo (la escritura es un `.sdrl-tmp` + `os.replace`).
- **`UNVERIFIED` no llega al inbox de Enrichment.** La entrada de `inbox.jsonl` la emite `promote`, así que un artefacto no verificado no puede producir metadata enriquecida de algo que nadie probó.
- **Un rechazo no deja basura.** El archivo se queda en `incoming/` con su motivo y el contador de `manifest.jsonl` no se mueve.

## 7. Frontera legal y qué falta para el primer volcado real

La clase de origen es **`own_media`** y el grantor se nombra **por corrida** (`disco propio PS1 <serial>`). Los dos campos son procedencia registrada, no un requisito de admisión: lo que admite una fuente es su `enabled: true` en el registry. Nada de esta cadena requiere una fuente comercial habilitada, y ninguna lo está: los placeholders de PS2/N64/GC/PS3 siguen `enabled: false` en `config/arr-stack/sdrl/sources.json`.

Lo que **falta es hardware, no código**. El host no tiene lectora óptica (`docs/guides/hardware-inventory.md` §Node), así que el primer volcado real espera:

1. una **lectora CD de la lista de compatibilidad de Redump** — una unidad fuera de lista corre el *pregap*/offset y el volcado no matchea el DAT por más que el disco esté perfecto;
2. **DiscImageCreator** para producirlo;
3. **los discos propios**.

Hasta entonces el adapter se ejercita con fixtures sintéticos: bytes generados en `tests/scripts/`, sin contenido con copyright y sin red. El pipeline completo (registry → DAT → conversión → promoción → inbox) corre igual; lo único que no existe es el disco.

## 8. Verificación por efecto

| Chequeo | Comando | Resultado que prueba |
|---|---|---|
| Suite sintética del adapter y del engine | `python3 -m unittest discover -s tests/scripts -v` | verde, sin red y sin escribir en `~/roms` |
| La fuente está habilitada con la clase correcta | `scripts/sdrl.py sources` | `ON ps1-own-media … own_media / <grantor>` |
| Nada se movió antes de `resolve` | `ls -A ~/roms/incoming` antes y después | igual: `resolve` no transporta bytes |
| Sin DAT no hay veredicto | ciclo con `SDRL_PS1_DAT` sin definir | `verification: UNVERIFIED` y `promote` con exit 9 |
| Multi-disco en orden | `cat ~/roms/incoming/<Juego>.m3u` | una línea por disco, en el orden de `SDRL_PS1_SOURCE_DIRS` |
| Promoción atómica | `sha256sum <origen> ~/roms/verified/psx/<archivo>` | hash idéntico; el nombre definitivo aparece sólo tras `os.replace` |
| Handoff idempotente | correr `promote` dos veces y `wc -l ~/roms/enrichment/inbox.jsonl` | mismo número de líneas |

## 9. Referencias

- `docs/conventions/acquisition-sdrl.md` — contrato `resolve`/`fetch` y las siete sub-funciones que el adapter no re-implementa.
- `docs/guides/sdrl-ingest-pipeline.md` — topología `incoming/` → `verified/` → `media/games`, writer único, handoff a Enrichment.
- `docs/guides/rom-acquisition.md` — procedencia `source_type` + `grantor` (opcional), `manifest.jsonl`, códigos de salida.
- `docs/research/sdrl-bytes-source-adapters.md` — el plan de adapters por plataforma y por qué PS1 va primero.
- `docs/guides/ps1-dry-run.md` — conversión, multi-disco y baseline de rendimiento una vez que hay bytes.
