# Adapter PS2 — DVD propios, ISO 2048 y verificación antes de CHD

Status: Active (`feat/sdrl-ps2-dvd-adapter`, base `forgejo/main@1febf46c`, post-PR #682). Spec: `odd/tasks/sdrl-ps2-dvd-adapter.md` S2, S4, S5, S7.
Contrato del driver: `docs/conventions/acquisition-sdrl.md`. Topología de bytes: `docs/guides/sdrl-ingest-pipeline.md`. Plan de adapters por plataforma: `docs/research/sdrl-bytes-source-adapters.md`. Motor previo (procedencia + manifiesto + conversión): `docs/guides/rom-acquisition.md`.
Este documento describe **cómo se opera** el tercer adapter de bytes de juego. No provee ni transporta obras ni firmware: los bytes son DVDs del operador, y el adapter no descarga nada.

## 1. Qué es, en una línea

**`sdrl_ps2_dvd` (`PS2DvdDriver`) toma imágenes `.iso` de 2048 bytes por sector que ya están en el disco del operador, las identifica contra un DAT estilo Redump de PS2 por tamaño + CRC32 y, sólo si coinciden, devuelve el artefacto como promovible; el `.chd` se produce después con `createdvd`.**

Es el adapter de la fuente `ps2-own-media` (`source_type=own_media`, grantor nombrado) y el tercero de la serie, después de `sdrl_ps1_disc` y `sdrl_n64_cart`. Su problema central no es el byte-order ni la secuencia de discos, sino **la geometría del volcado**: un DVD volcado como `.bin` crudo de 2352 bytes por sector se parece a un ISO y no lo es, y aceptarlo rompe la identidad sin que nadie vea un error.

Las cinco cosas que **no** hace:

| No hace | Por qué |
|---|---|
| **no descarga ROMs** | el adapter lee directorios locales; no hay cliente HTTP en el camino (S4) |
| **no descarga ni genera BIOS** | la BIOS de PS2 se vuelca de la consola propia y vive en el config de PCSX2; el adapter no la produce ni la transporta (S7, `docs/guides/sdrl-ingest-pipeline.md` §6) |
| **no acepta `.bin`/2352** | una pista cruda o una imagen re-sectorizada no puede matchear el DAT del ISO dominado: se rechaza en vez de convertirse (S5, §3) |
| **no convierte antes de verificar** | `createdvd` destruye la identidad 1:1 del volcado: el DAT se mide sobre el `.iso`, nunca sobre el `.chd` (S5, §6) |
| **no escribe en `media/games`** | el único writer de la biblioteca es el gestor DAT (`docs/adr/129-arr-stack-games-leg.md` §2) |

## 2. Contrato de entorno

Dos variables, nada más. Ambas son **entradas del operador**: el adapter no las busca, no las completa y no las cachea.

| Variable | Forma | Qué significa |
|---|---|---|
| `SDRL_PS2_SOURCE_DIRS` | directorios separados por `:` | directorios con imágenes `.iso` de discos propios; uno o varios discos por directorio |
| `SDRL_PS2_DAT` | ruta a un archivo | DAT estilo Redump de PS2 en XML con **tamaño y CRC32** por entrada (y MD5/SHA1 cuando el DAT los trae) |

Reglas del contrato de entorno, cada una con consecuencia medible:

- **El orden declarado se preserva.** `.../gt4-disc1:.../gt4-disc2` produce esos dos discos en ese orden: el orden entre directorios es el que el operador escribió y no se reordena alfabéticamente. Dentro de un directorio el orden es natural por nombre de archivo (`Disc 2` antes que `Disc 10`).
- **Ese orden es el orden de discos del `.m3u`** (§7). Invertirlo produce una partida que arranca en el disco equivocado.
- **Un directorio puede contener varios discos.** Cada `.iso` es una entrada del DAT; el set no cambia la identidad de ninguno. Dos archivos con el mismo nombre en directorios distintos se desambiguan con prefijo `dN-`.
- **Sin `SDRL_PS2_DAT` no hay verificación, y sin verificación no hay promoción.** El DAT se aporta; no está versionado en el repo y el adapter no lo descarga. Un `params.dat_path` en el registry sirve de default cuando el entorno no lo declara.
- **El DAT describe el volcado, no el contenedor.** Un DAT de PS2 está hecho sobre la imagen ISO; verificar contra él un `.chd` ya convertido no matchea nunca (§6).
- **La raíz del corpus sigue siendo la del engine:** `--library DIR` > `SDRL_ROMS_ROOT` > `~/roms`.

## 3. Sólo `.iso` de 2048 bytes por sector (S5)

Un DVD tiene **2048 bytes de datos de usuario por sector**. Un CD volcado en crudo tiene **2352** (2048 de datos + 16 de cabecera + 288 de ECC). Son dos formatos distintos del mismo contenido, y sólo uno es el que el DAT de PS2 describe. La geometría la deciden la extensión y el tamaño, no una heurística.

| Entrada | Veredicto del adapter | Por qué |
|---|---|---|
| `.iso` con tamaño múltiplo de 2048 | **aceptada** | es la forma que el DAT mide; `createdvd` la consume tal cual |
| `.iso` con tamaño que **no** es múltiplo de 2048 | **rechazada** (exit 3) | el archivo no está alineado a sectores de datos: es una imagen de 2352 con extensión `.iso` |
| `.bin` | **rechazada** (exit 3) | pista cruda de 2352 bytes por sector |
| `.cue` | **rechazada** (exit 3) | cue sheet de pistas de 2352: el volcado de un DVD no es un CD |
| `.img`, `.mdf` | **rechazada** (exit 3) | imagen cruda, presumiblemente 2352 |
| cualquier otro sufijo (`.chd`, `.nrg`, …) | **ignorada** | no es `.iso`; si en los directorios no queda ningún `.iso`, la corrida falla con exit 3 |

Por qué el `.bin`/2352 se rechaza en vez de convertirse, que es la decisión que este adapter toma y conviene entender entera:

- **Re-sectorizar es recomponer, no leer.** Para pasar de 2352 a 2048 hay que descartar sync/cabecera/ECC y reescribir cada sector como datos puros. El archivo resultante tiene otro tamaño y otro CRC32 que el ISO que el DAT describe, aunque el disco sea el mismo: el mismatch es la regla, no la excepción.
- **El sector crudo tampoco prueba que el volcado esté bien.** Un dump de 2352 con el pregap o el offset corrido sigue siendo un `.bin` válido del tamaño correcto; convertirlo a 2048 lava la evidencia y deja un ISO que no matchea nada.
- **Dual-layer no se recupera.** En un DVD9 el corte de capa está fijado por el disco; un `.bin` crudo partido, re-sectorizado o reensamblado desde partes pierde ese punto, y el CRC32 cambia **en silencio** (`docs/research/sdrl-bytes-source-adapters.md` fila 2).
- **Rechazar es reversible; convertir no.** El operador re-volca el disco como ISO y la corrida es idéntica. Un ISO mal derivado, en cambio, se promueve o se rechaza sin que nadie sepa por qué.
- **Un solo camino, no dos.** El adapter no tiene modo "arreglar geometría": los formatos crudos son un rechazo explícito con su motivo, no una rama de conversión que después hay que verificar de nuevo.

El chequeo del operador es una lectura, antes de exportar nada:

```bash
stat -c '%s %n' "<imagen>.iso"          # tamaño % 2048 == 0 en un ISO de datos
xxd -s 0x8001 -l 5 "<imagen>.iso"       # "CD001" en el volumen descriptor primario (sector 16)
```

Si el archivo arranca con `00 ff ff ff ff ff ff ff ff ff ff 00` en el offset `0x00`, está en crudo 2352: no es un `.iso` 2048 y el adapter lo rechaza.

## 4. Identidad: tamaño + CRC32 contra el DAT Redump

El veredicto se apoya en el par que el DAT de PS2 garantiza: **tamaño exacto en bytes + CRC32** de la imagen ISO. Cuando la entrada trae además MD5 o SHA1, se comparan también; cuando no los trae, no se inventan (`scripts/sdrl_dats.py` es el helper compartido que aplica esa regla, el mismo que usan los adapters PS1 y N64).

El DAT que se aporta tiene una sola forma: `datafile` → `game` → `rom`, con `size` y `crc` obligatorios en cada `<rom>`.

```xml
<datafile>
  <game name="Some Game (USA)">
    <rom name="Some Game (USA).iso"
         size="3654959104" crc="1a2b3c4d" md5="..." sha1="..."/>
  </game>
</datafile>
```

| Situación | Veredicto | Qué pasa después |
|---|---|---|
| todos los discos del set coinciden en tamaño y CRC32 con su entrada del DAT | `VERIFIED` | el artefacto es promovible |
| algún disco difiere en tamaño o CRC32 | `UNVERIFIED` | queda en cuarentena con los nombres que fallaron; `promote` lo rechaza |
| no hay `SDRL_PS2_DAT`, o el DAT es ilegible | `UNVERIFIED` | igual que arriba: no se promueve |
| un disco no está en el DAT | `UNVERIFIED` | ese disco queda en la lista de no verificados y arrastra al set |

**`VERIFIED` exige el set completo.** Con varios discos, el veredicto es `VERIFIED` sólo si hay DAT, hay al menos un disco verificado y **ninguno** quedó sin verificar; el `Artifact` publica las dos listas (`verified_discs`, `unverified_discs`) para que el motivo sea legible sin adivinar.

**Un hash prueba identidad, no procedencia.** Que el volcado matchee el DAT prueba que los bytes son los del disco; de dónde salieron y bajo qué concesión se registra aparte, en los campos opcionales `source_type` y `grantor` del manifiesto (`docs/guides/rom-acquisition.md` §4).

## 5. La secuencia completa

Tres pasos del engine, una conversión, y el cierre. El orden no es estilo: el registry decide antes de escribir bytes y la verificación corre antes de `createdvd`.

```bash
# el operador aporta las dos entradas
export SDRL_PS2_SOURCE_DIRS="/mnt/dumps/gt4-disc1:/mnt/dumps/gt4-disc2"
export SDRL_PS2_DAT="/mnt/dumps/redump-ps2.dat"

# 0. estado del registry: la fuente tiene que estar ON (los placeholders de otras
#    plataformas siguen OFF y no resuelven nada)
scripts/sdrl.py sources

# 1. resolve: qué ve el driver, sin mover un solo byte
scripts/sdrl.py resolve --source ps2-own-media

# 2. acquire: procedencia -> staging -> DAT -> alta como incoming/ (manifiesto de rom-acquire.py)
scripts/sdrl.py acquire --source ps2-own-media
```

`acquire` imprime el `Artifact` completo: `path` en `incoming/`, `sha256` y `size` medidos, `verification` con el método aplicado, y —en `extra`— `files`, `discs` (índice, nombre, origen, tamaño), `sector_size`, `m3u`, `dat`, `verified_discs` y `unverified_discs`. **Ese `verification` es lo que decide el cierre** — si dice `UNVERIFIED`, no hay promoción posible.

```bash
# 3. conversión: ps1-ingest.sh, con los .iso como entrada y en orden de discos
#    (los que declara Artifact.extra['files'] menos el .m3u; el script no acepta .m3u)
scripts/ps1-ingest.sh "<disco 1>.iso" "<disco 2>.iso" --out ~/roms/incoming

# 4. promoción: sólo acepta VERIFIED, y el archivo es el path que imprimió acquire
#    (el .m3u del set si hay varios discos, el .iso si hay uno solo)
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform ps2 --title "Some Game" \
    --source-type own_media --grantor "DVD PS2 propio del operador" \
    --verification VERIFIED
```

| Paso | Quién lo hace | Efecto observable |
|---|---|---|
| 0 `sources` | engine | `ON ps2-own-media … own_media / DVD PS2 propio del operador`; los placeholders OFF imprimen su `disabled_reason` |
| 1 `resolve` | driver | `Candidate[]` en JSON: directorios, DAT y cero bytes movidos |
| 2 `acquire` | engine + driver | `.iso` (y el `.m3u` del set) en `incoming/` + línea en `manifest.jsonl`, con el veredicto del DAT; acá se rechaza cualquier entrada que no sea `.iso` 2048 |
| 3 `ps1-ingest.sh` | `chdman` | `.chd` vía `createdvd` (el veredicto de `chdman verify` es el exit code) y `.m3u` de los `.chd` si hay más de un disco |
| 4 `promote` | engine | `verified/ps2/<archivo>` + línea en `enrichment/inbox.jsonl` |

El slug de plataforma es `ps2` (el del reader, no el nombre humano) — el path es una clave (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

Dos detalles del script que conviene saber y no son cosméticos:

- **La elección `createcd` vs `createdvd` la hace la extensión.** `scripts/ps1-ingest.sh` manda `.iso` por `createdvd` y `.cue`/`.bin`/`.gdi` por `createcd`, y cualquier otra extensión (`.m3u` incluida) la rechaza con exit 4. Usar el modo equivocado produce un CHD que el emulador no lee; que este adapter sólo admita `.iso` es, también por eso, la forma de garantizar el modo correcto.
- **El mensaje final del script nombra DuckStation.** Es el emulador de PS1: en la pata PS2 el consumidor es PCSX2 (`docs/guides/sdrl-ingest-pipeline.md` §6). El `.chd` y el `.m3u` son los mismos; el motor que los abre no.

Códigos de salida del engine (`scripts/sdrl.py`), que son el dialecto de `rom-acquire.py`:

| Código | Significado | Cuándo aparece en la secuencia PS2 |
|---|---|---|
| 0 | ok | — |
| 2 | uso inválido / fuente desconocida | `--source` mal escrito |
| 3 | archivo o adaptador ausente | `SDRL_PS2_SOURCE_DIRS` sin definir o sin ISOs; **`.bin`/`.cue`/`.img`/`.mdf`, o un `.iso` cuyo tamaño no es múltiplo de 2048** (§3) |
| 4 | (`ps1-ingest.sh`) extensión no soportada | se le pasó un `.m3u` o cualquier cosa que no sea `.cue`/`.bin`/`.gdi`/`.iso` |
| 7 | la fuente está deshabilitada por config (`enabled: false` en el registry) | placeholder OFF; la falta de `--grantor` no corta acá |
| 8 | manifiesto inconsistente | `rom-acquire add` no registró el archivo, o el hash cambió tras promover |
| 9 | verificación no `VERIFIED` / artefacto no promovible | DAT ausente o mismatch de tamaño/CRC32; `--verification UNVERIFIED` |

Los códigos 0-3 y 7-9 son del engine; el 4 pertenece a `scripts/ps1-ingest.sh`, que tiene su propio dialecto (1 falta `chdman`, 3 archivo inexistente, 5 `chdman verify` falló y el `.chd` se descarta). Se listan juntos porque la secuencia se corre junta.

## 6. Verificar antes de `createdvd` (S5)

La regla se enuncia corta: **el DAT se mide sobre el `.iso`, y el `.chd` se produce recién cuando el `.iso` ya está `VERIFIED`.** No hay excepción "para probar rápido", y las tres razones son observables:

- **`chdman verify` no prueba que el volcado sea el disco.** Verifica el CHD contra sí mismo (y para un CHD sin compresión directamente informa que no hay nada que verificar). El único veredicto sobre la identidad del disco es el del DAT, y sólo existe antes de convertir.
- **Convertir cambia tamaño y CRC32.** El `.chd` es un contenedor comprimido: los dos campos que el DAT compara dejan de existir como tales. Un ciclo que convierte primero y verifica después termina en `UNVERIFIED` para siempre, sin que nada esté roto en el disco.
- **La identidad del volcado es irrecuperable.** El `.iso` original del operador es la evidencia; si el flujo sólo conserva el `.chd`, la próxima corrida no tiene contra qué comparar y el artefacto promovido queda sin procedencia reproducible.

El orden correcto, con lo que cada paso prueba:

```text
resolve       → el driver ve ISOs 2048 y el DAT declarado      (cero bytes movidos)
acquire       → DAT: tamaño + CRC32 → VERIFIED | UNVERIFIED    (bytes en incoming/)
ps1-ingest.sh → createdvd + chdman verify                      (contenedor legible)
promote       → verified/ps2/ + inbox.jsonl                    (sólo con VERIFIED)
```

Si el paso 2 dice `UNVERIFIED`, no se sigue: no se convierte "para ver si igual anda".

## 7. Multi-disco: `.m3u` en orden de discos

Un juego de PS2 de varios DVDs no es un set: es una **secuencia**. PCSX2 abre `.m3u` igual que DuckStation (`docs/research/emulator-bios-and-media-prep.md` §4), y el orden de líneas es lo que decide qué disco pide primero.

- **El adapter escribe el `.m3u` de staging**, con un `.iso` por línea y en el orden de `SDRL_PS2_SOURCE_DIRS` (orden natural dentro de cada directorio). Con más de un disco, el `Artifact` apunta a ese `.m3u`; con un solo disco apunta al `.iso`.
- **El `.m3u` es el artefacto que abre el emulador**, no un índice decorativo: los save-states quedan asociados al `.m3u`, así que la secuencia tiene que ser la definitiva antes de jugar.
- **`ps1-ingest.sh` recibe los `.iso`, no el `.m3u`** (`.m3u` ⇒ exit 4), y escribe a su vez el `.m3u` de los `.chd` en el orden en que los recibió. Si el orden de los argumentos está mal, la secuencia de los `.chd` queda mal aunque el `.m3u` del adapter fuera correcto.
- **La identidad sigue siendo por disco.** Cada `.iso` se verifica contra su propia entrada del DAT; un `.m3u` no tiene CRC32 y no se verifica.
- **Se promueve el artefacto, no el índice por separado.** `promote` recibe el path que `acquire` registró en `manifest.jsonl`; el `.m3u` acompaña al set, no lo reemplaza.

Caso que este documento fija como referencia: **dos DVDs, dos directorios, dos entradas de DAT, un `.m3u` con dos líneas en orden**.

## 8. `UNVERIFIED` nunca se promueve

La compuerta de la promoción es explícita y no tiene excepción "para probar rápido":

```bash
# rechazo observable, sin tocar verified/ ni el inbox
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform ps2 --title "Some Game" \
    --source-type own_media --grantor "DVD PS2 propio del operador" \
    --verification UNVERIFIED
# ERROR: no se promueve sin verificación VERIFIED (verificación observada: UNVERIFIED)
# exit 9
```

- **El engine re-mide al promover.** `promote` calcula el `sha256` del archivo destino y lo compara con el del origen: si difieren, exit 8 y el artefacto no queda publicado con nombre definitivo (la escritura es un `.sdrl-tmp` + `os.replace`).
- **`UNVERIFIED` no llega al inbox de Enrichment.** La entrada de `inbox.jsonl` la emite `promote`, así que un artefacto no verificado no puede producir metadata enriquecida de algo que nadie probó.
- **Un rechazo no deja basura.** El archivo se queda en `incoming/` con su motivo y el contador de `manifest.jsonl` no se mueve.

## 9. Frontera: hardware pendiente, y la BIOS fuera del corpus (S7)

La clase de origen es **`own_media`** y el grantor es el del registry, **`DVD PS2 propio del operador`**; es el mismo string que declara el driver y el que queda en el manifiesto. Los dos campos son procedencia registrada, no un requisito de admisión: lo que admite una fuente es su `enabled: true` en el registry. Nada de esta cadena requiere una fuente comercial habilitada, y ninguna lo está: `ps2-game-bytes` sigue `enabled: false` en `config/arr-stack/sdrl/sources.json` y sólo `ps2-own-media` está ON.

**No hay descarga de ROM ni de BIOS, en ninguna forma.** Lo que falta es hardware, no código:

1. **una lectora de DVD** — para DVD la lista de compatibilidad de Redump es más permisiva que para CD, pero un DVD9 (dual-layer) exige que la unidad lea las dos capas sin reensamblar a mano;
2. **DiscImageCreator o MPF** para producir el ISO (la guía de volcado óptico de Redump es la referencia, `docs/research/sdrl-bytes-source-adapters.md` §Fuentes);
3. **los discos propios** — el grantor de la corrida es el disco que el operador tiene en la mano.

El host no tiene unidad óptica (`docs/guides/hardware-inventory.md` §Node). Hasta entonces el adapter se ejercita con fixtures sintéticos: ISOs generados en `tests/scripts/`, sin contenido con copyright y sin red. El pipeline completo (registry → DAT → conversión → promoción → inbox) corre igual; lo único que no existe es el disco.

**La BIOS de PS2 no se produce acá y no entra al corpus.** Es firmware derivado de consola y se vuelca de la consola propia; su lugar es el config de PCSX2 (`~/.config/PCSX2/bios/`), no `verified/` ni el inbox (`docs/guides/sdrl-ingest-pipeline.md` §6). El engine hace esa frontera ejecutable: `sdrl.py firmware` rechaza cualquier destino dentro de la raíz del corpus, así que ni siquiera existe un camino por el que una BIOS termine promovida como si fuera un juego. Este adapter no la lee, no la verifica y no la nombra como artefacto: el mensaje de "no hay ningún `.iso`" lo dice explícitamente — no descarga nada ni genera BIOS.

## 10. Verificación por efecto

| Chequeo | Comando | Resultado que prueba |
|---|---|---|
| Suite sintética del adapter y del engine | `python3 -m unittest discover -s tests/scripts -v` | verde, sin red y sin escribir en `~/roms` |
| La fuente está habilitada con la clase correcta | `scripts/sdrl.py sources` | `ON ps2-own-media … own_media / DVD PS2 propio del operador` |
| La entrada es un ISO de 2048 | `stat -c '%s' <img>.iso` y `xxd -s 0x8001 -l 5 <img>.iso` | tamaño múltiplo de 2048 y `CD001` en el volumen descriptor primario |
| Una imagen cruda se rechaza, no se convierte | ciclo con un `.bin` 2352 en `SDRL_PS2_SOURCE_DIRS` | exit 3, el mensaje nombra la geometría observada y `~/roms/incoming` no cambia |
| Nada se movió antes de `resolve` | `ls -A ~/roms/incoming` antes y después | igual: `resolve` no transporta bytes |
| Sin DAT no hay veredicto | ciclo con `SDRL_PS2_DAT` sin definir | `verification: UNVERIFIED` y `promote` con exit 9 |
| Se verificó antes de convertir | línea del `manifest.jsonl` del set y `chdman info -i <juego>.chd` | el manifiesto ya tenía el veredicto del DAT sobre el `.iso` cuando el `.chd` se produjo después |
| Multi-disco en orden | `cat ~/roms/incoming/<Juego>.m3u` | una línea por disco, en el orden de `SDRL_PS2_SOURCE_DIRS` |
| Promoción atómica | `sha256sum <origen> ~/roms/verified/ps2/<archivo>` | hash idéntico; el nombre definitivo aparece sólo tras `os.replace` |
| Handoff idempotente | correr `promote` dos veces y `wc -l ~/roms/enrichment/inbox.jsonl` | mismo número de líneas |

## 11. Huecos declarados

- **El primer volcado real no existe**: no hay lectora de DVD ni discos propios en el host (§9). Todo lo ejercitado son fixtures sintéticos; ningún byte con copyright entró ni salió.
- **Cobertura del DAT sobre el catálogo PS2**: no medida acá. Que Redump publique el set de PS2 es un hecho del proyecto; cuántos discos del operador tienen entrada es otra pregunta, y este documento no la responde.
- **Un archivo por corrida en `acquire`** (límite del engine, el mismo que en PS1 y N64). En un set multi-disco el artefacto apunta al `.m3u` y el set completo viaja en `Artifact.extra`; admitir varios archivos a la vez es trabajo del motor, no de este adapter.
- **DVD9 dual-layer** se documenta como riesgo de volcado, no como camino probado: sin unidad en el host no hay medición de que una copia de dos capas produzca el CRC32 del DAT.
- **El mensaje final de `scripts/ps1-ingest.sh` nombra DuckStation** (§5). Es una línea de PS1 dentro de un script compartido: se documenta en vez de prometerse cambiada.

## 12. Referencias

- `docs/conventions/acquisition-sdrl.md` — contrato `resolve`/`fetch` y las siete sub-funciones que el adapter no re-implementa.
- `docs/guides/sdrl-ingest-pipeline.md` — topología `incoming/` → `verified/` → `media/games`, writer único, handoff a Enrichment, perfiles de firmware (PS2: BIOS de consola, fuera del corpus).
- `docs/guides/rom-acquisition.md` — procedencia `source_type` + `grantor` (opcional), `manifest.jsonl`, códigos de salida.
- `docs/research/sdrl-bytes-source-adapters.md` — el plan de adapters por plataforma y el modo de fallo de PS2 (re-sectorizar 2352→2048 cambia el CRC32 en silencio).
- `docs/research/emulator-bios-and-media-prep.md` §3-§4 — `createdvd` vs `createcd`, `chdman verify`, `.m3u` multi-disco.
- `docs/guides/hardware-inventory.md` §Node — el host no tiene unidad óptica.
- `scripts/sdrl_ps2_dvd.py` — el adapter: rechazo por geometría, orden de discos, `.m3u` y verificación contra el DAT.
- `scripts/ps1-ingest.sh` — conversión y verificación de medios, explícitamente sin BIOS; `.iso` va por `createdvd`.
- `docs/guides/sdrl-ps1-adapter.md` · `docs/guides/sdrl-n64-adapter.md` — los adapters hermanos; mismo helper de DAT y misma compuerta de promoción.
