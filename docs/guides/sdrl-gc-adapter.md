# Adapter GameCube — ISO de CleanRip verificado antes de RVZ

Status: Active (`feat/sdrl-gc-disc-adapter`, base `forgejo/main@a2b7ac1b`, post-PR #684). Spec: `odd/tasks/sdrl-gc-disc-adapter.md` S2, S4, S5, S7.
Contrato del driver: `docs/conventions/acquisition-sdrl.md`. Topología de bytes: `docs/guides/sdrl-ingest-pipeline.md`. Plan de adapters por plataforma: `docs/research/sdrl-bytes-source-adapters.md`. Motor previo (procedencia + manifiesto + conversión): `docs/guides/rom-acquisition.md`.
Este documento describe **cómo se opera** el cuarto adapter de bytes de juego. No provee ni transporta obras ni firmware: los bytes son discos del operador, y el adapter no descarga nada.

## 1. Qué es, en una línea

**`sdrl_gc_disc` (`GameCubeDiscDriver`) toma ISOs 1:1 de CleanRip que ya están en el disco del operador, las identifica contra un DAT estilo Redump de GameCube por tamaño + CRC32 y, sólo si coinciden, devuelve el artefacto como promovible; el `.rvz` se produce después con `dolphin-tool`.**

Es el adapter de la fuente `gc-own-media` (`source_type=own_media`, grantor nombrado) y el cuarto de la serie, después de `sdrl_ps1_disc`, `sdrl_n64_cart` y `sdrl_ps2_dvd`. Su problema central no es el byte-order ni la geometría de sector, sino **el orden de dos operaciones que parecen intercambiables y no lo son**: el DAT se mide sobre el ISO de CleanRip, y el RVZ se produce recién cuando ese ISO ya está `VERIFIED`. Convertir primero destruye la identidad 1:1 para siempre.

Las cinco cosas que **no** hace:

| No hace | Por qué |
|---|---|
| **no descarga ROMs** | el adapter lee directorios locales; no hay cliente HTTP en el camino (S4) |
| **no descarga ni genera BIOS** | GameCube no pide archivo de arranque: Dolphin trae la *common key* en el árbol y `IPL.bin` sólo habilita el boot menu. No hay BIOS que producir (S7, `docs/guides/sdrl-ingest-pipeline.md` §6) |
| **no acepta contenedores ya comprimidos** | un `.rvz`/`.gcz`/`.wia`/`.ciso` es un derivado: su tamaño y CRC32 ya no son los del ISO y el DAT no lo mide (S5, §3) |
| **no convierte antes de verificar** | `dolphin-tool convert` cambia tamaño y CRC32: el DAT se mide sobre el ISO de CleanRip, nunca sobre el `.rvz` (S5, §6) |
| **no escribe en `media/games`** | el único writer de la biblioteca es el gestor DAT (`docs/adr/129-arr-stack-games-leg.md` §2) |

## 2. Contrato de entorno

Dos variables, nada más. Ambas son **entradas del operador**: el adapter no las busca, no las completa y no las cachea.

| Variable | Forma | Qué significa |
|---|---|---|
| `SDRL_GC_SOURCE_DIRS` | directorios separados por `:` | directorios con volcados de discos propios (`.iso` de CleanRip y, opcionalmente, su `.bca`); uno o varios discos por directorio |
| `SDRL_GC_DAT` | ruta a un archivo | DAT estilo Redump de GameCube en XML con **tamaño y CRC32** por entrada (y MD5/SHA1 cuando el DAT los trae) |

Reglas del contrato de entorno, cada una con consecuencia medible:

- **El orden declarado se preserva.** `.../juego-disc1:.../juego-disc2` produce esos dos discos en ese orden: el orden entre directorios es el que el operador escribió y no se reordena alfabéticamente. Dentro de un directorio el orden es natural por nombre de archivo (`Disc 2` antes que `Disc 10`).
- **Ese orden es el orden de discos del `.m3u`** (§7). Invertirlo produce una partida que arranca en el disco equivocado.
- **Un directorio puede contener varios discos.** Cada `.iso` es una entrada del DAT; el set no cambia la identidad de ninguno. Dos archivos con el mismo nombre en directorios distintos se desambiguan con prefijo `dN-`.
- **Sin `SDRL_GC_DAT` no hay verificación, y sin verificación no hay promoción.** El DAT se aporta; no está versionado en el repo y el adapter no lo descarga. Un `params.dat_path` en el registry sirve de default cuando el entorno no lo declara.
- **El DAT describe el volcado, no el contenedor.** El datfile de GameCube está hecho sobre el `.iso` de 1,35 GiB; verificar contra él un `.rvz` ya convertido no matchea nunca (§6).
- **La raíz del corpus sigue siendo la del engine:** `--library DIR` > `SDRL_ROMS_ROOT` > `~/roms`.

## 3. Sólo ISO 1:1 de CleanRip, y el `.bca` opcional (S5)

CleanRip escribe por disco un **`.iso` de 1,35 GiB** (1.459.978.240 bytes en un disco de una capa completo) y, cuando la unidad puede leer el *burst cutting area*, un **`.bca`** al lado. La extensión y el contenido deciden, no el nombre del archivo.

| Entrada | Veredicto del adapter | Por qué |
|---|---|---|
| `.iso` de CleanRip | **aceptada** | es la forma que el DAT mide y la que `dolphin-tool` consume sin recomponer |
| `.bca` | **conservada, fuera de la identidad** | es el código de barras del disco, no datos de la obra: viaja con el artefacto como *sidecar* y no entra al DAT, no cuenta como disco y no altera tamaño ni CRC32 (§4) |
| `.rvz`, `.gcz`, `.wia`, `.ciso` | **rechazada** (exit 3), con el motivo nombrado | contenedor derivado: recomprimir o descomprimir no reproduce el ISO que el DAT describe. Un `.iso` válido en el mismo directorio no rescata la corrida — el rechazo es de la entrada, antes de mirar qué más hay |
| `.iso` truncado o *scrubbed* | **aceptada pero `UNVERIFIED`** | el archivo es un ISO legítimo pero no mide lo que el disco: el tamaño no coincide con la entrada del DAT, y `promote` lo rechaza con exit 9 |
| cualquier otro sufijo (`.gcm`, `.tar`, …) | **ignorada** | no es `.iso`; si en los directorios no queda ningún `.iso`, la corrida falla con exit 3 |

Por qué el contenedor derivado se rechaza en vez de descomprimirse, que es la decisión que este adapter toma y conviene entender entera:

- **Descomprimir no es volcar.** Un `.rvz` se produce desde un ISO; expandirlo devuelve *un* ISO, no necesariamente el original. RVZ es *lossless* por diseño, pero el camino inverso no es la evidencia: la evidencia es el volcado de CleanRip, y ese archivo tiene que existir.
- **Un GCZ, un CISO o un WBFS puede haber sido scrubbed.** El recorte de relleno quita bytes que el DAT cuenta, y el archivo resultante no se distingue a simple vista de un volcado completo (§6, `-s/--scrub`). Un RVZ puede haber salido de ese mismo disco recortado: el contenedor no dice de dónde vino.
- **Aceptar derivados obliga a confiar en el derivador.** El adapter verifica bytes, no historia: si el único archivo es un contenedor, lo que falta es el volcado, y el mensaje lo dice.
- **El rechazo es explícito, no un silencio.** Un `.rvz` en el directorio no se ignora: la corrida termina en exit 3 nombrando el formato observado y por qué no es el que verifica el DAT. Ignorarlo dejaría al operador con «no hay ningún `.iso`» cuando el archivo que tiene delante sí existe.

El chequeo del operador es una lectura, antes de exportar nada:

```bash
stat -c '%s %n' "<disco>.iso"                          # 1459978240 en un disco de una capa completo
ls -l "<disco>.iso" "<disco>.bca" 2>/dev/null          # el .bca es opcional; su ausencia no es un fallo
```

Un tamaño menor que el del DAT es la firma del *scrubbing*: el disco no se re-volcó, se recortó.

## 4. Identidad: tamaño + CRC32 contra el DAT Redump, y el `.bca` fuera de ella

El veredicto se apoya en el par que el DAT de GameCube garantiza: **tamaño exacto en bytes + CRC32** de la imagen ISO. Cuando la entrada trae además MD5 o SHA1, se comparan también; cuando no los trae, no se inventan (`scripts/sdrl_dats.py` es el helper compartido que aplica esa regla, el mismo que usan los adapters PS1, PS2 y N64).

El DAT que se aporta tiene una sola forma: `datafile` → `game` → `rom`, con `size` y `crc` obligatorios en cada `<rom>`.

```xml
<datafile>
  <game name="Some Game (USA)">
    <rom name="Some Game (USA).iso"
         size="1459978240" crc="1a2b3c4d" md5="..." sha1="..."/>
  </game>
</datafile>
```

| Situación | Veredicto | Qué pasa después |
|---|---|---|
| todos los discos del set coinciden en tamaño y CRC32 con su entrada del DAT | `VERIFIED` | el artefacto es promovible |
| algún disco difiere en tamaño o CRC32 | `UNVERIFIED` | queda en cuarentena con los nombres que fallaron; `promote` lo rechaza |
| no hay `SDRL_GC_DAT`, o el DAT es ilegible | `UNVERIFIED` | igual que arriba: no se promueve |
| un disco no está en el DAT | `UNVERIFIED` | ese disco queda en la lista de no verificados y arrastra al set |
| el disco tiene `.bca` y el DAT no lo menciona | **no cambia nada** | el `.bca` no es una entrada: la ausencia o presencia no mueve el veredicto |

**`VERIFIED` exige el set completo.** Con varios discos, el veredicto es `VERIFIED` sólo si hay DAT, hay al menos un disco verificado y **ninguno** quedó sin verificar; el `Artifact` publica las dos listas (`verified_discs`, `unverified_discs`) para que el motivo sea legible sin adivinar.

**El `.bca` se conserva y no se hashea como identidad.** Es un *sidecar* del disco —el código de barras grabado en el BCA—, no datos de la obra: el adapter no lo cuenta como disco, no lo exige, no lo compara contra el DAT y no lo usa para decidir; lo deja junto al ISO para que la procedencia del volcado quede completa. El emparejamiento es por nombre: `Juego.iso` → `Juego.bca` en el mismo directorio (con el prefijo `dN-` cuando dos volcados comparten nombre). Un set con `.bca` y otro sin él, del mismo disco, verifican igual —y así tiene que ser, porque el DAT no lo describe.

**Un hash prueba identidad, no procedencia.** Que el volcado matchee el DAT prueba que los bytes son los del disco; de dónde salieron y bajo qué concesión se registra aparte, en los campos opcionales `source_type` y `grantor` del manifiesto (`docs/guides/rom-acquisition.md` §4).

## 5. La secuencia completa

Tres pasos del engine, una conversión, una verificación de contenedor y el cierre. El orden no es estilo: el registry decide antes de escribir bytes y el DAT corre antes de `dolphin-tool convert`.

```bash
# el operador aporta las dos entradas
export SDRL_GC_SOURCE_DIRS="/mnt/dumps/re4-disc1:/mnt/dumps/re4-disc2"
export SDRL_GC_DAT="/mnt/dumps/redump-gc.dat"

# 0. estado del registry: la fuente tiene que estar ON (los placeholders de otras
#    plataformas siguen OFF y no resuelven nada)
scripts/sdrl.py sources

# 1. resolve: qué ve el driver, sin mover un solo byte
scripts/sdrl.py resolve --source gc-own-media

# 2. acquire: procedencia -> staging -> DAT -> alta como incoming/ (manifiesto de rom-acquire.py)
scripts/sdrl.py acquire --source gc-own-media
```

`acquire` imprime el `Artifact` completo: `path` en `incoming/`, `sha256` y `size` medidos, `verification` con el método aplicado, y —en `extra`— `files` (ISOs, `.bca` y `.m3u` del set), `discs` (índice, nombre, origen, tamaño y el `.bca` de cada disco), `bca_sidecars`, `m3u`, `source_dirs`, `dat`/`dat_error`, `verified_discs`, `unverified_discs` y `rvz_conversion` (que declara, literalmente, que la conversión queda aguas abajo). **Ese `verification` es lo que decide el cierre** — si dice `UNVERIFIED`, no hay promoción posible y no se convierte "para ver si igual anda".

```bash
# 3. conversión: dolphin-tool, ISO -> RVZ, sin scrubbing
#    (-b, -c y -l son obligatorios; -s/--scrub NUNCA)
dolphin-tool convert -i "<disco 1>.iso" -o "<disco 1>.rvz" -f rvz -b 131072 -c zstd -l 5

# 4. verificación del contenedor: el RVZ se lee y se descomprime entero
dolphin-tool verify -i "<disco 1>.rvz"

# 5. promoción: sólo acepta VERIFIED, y el archivo es el path que imprimió acquire
#    (el .m3u del set si hay varios discos, el .iso si hay uno solo)
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform gc --title "Some Game" \
    --source-type own_media --grantor "disco GameCube propio del operador" \
    --verification VERIFIED
```

| Paso | Quién lo hace | Efecto observable |
|---|---|---|
| 0 `sources` | engine | `ON gc-own-media … own_media / disco GameCube propio del operador`; los placeholders OFF imprimen su `disabled_reason` |
| 1 `resolve` | driver | un `Candidate` por corrida: directorios y DAT declarados en el payload, cero bytes movidos y ningún barrido todavía |
| 2 `acquire` | engine + driver | el barrido de directorios y el emparejamiento del `.bca` ocurren acá: `.iso` (con su `.bca` y el `.m3u` del set) en `incoming/` + línea en `manifest.jsonl`, con el veredicto del DAT; es el paso que falla en exit 3 si no hay `.iso` o si aparece un contenedor derivado |
| 3 `dolphin-tool convert` | `dolphin-tool` | `.rvz` en `incoming/`, derivado de un ISO que ya tenía veredicto |
| 4 `dolphin-tool verify` | `dolphin-tool` | el contenedor se lee completo; un RVZ ilegible se descarta y se re-convierte |
| 5 `promote` | engine | `verified/gc/<archivo>` + línea en `enrichment/inbox.jsonl` |

El slug de plataforma es `gc` (el del reader, no el nombre humano) — el path es una clave (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

Dos detalles que conviene saber y no son cosméticos:

- **`scripts/ps1-ingest.sh` no sirve para este paso.** Manda `.iso` por `chdman createdvd`: eso produce un CHD, que es el contenedor de PS2, no el de Dolphin. El flujo de GameCube no usa `chdman` en ningún punto; el `.rvz` se produce con `dolphin-tool` y se verifica con `dolphin-tool verify`.
- **`dolphin-tool` no está instalado en este host.** Viene en el paquete aparte `world/dolphin-emu-tool`, y hoy no está (`docs/guides/ps1-dry-run.md:22`). Los pasos 3 y 4 son por eso los únicos de la secuencia que no se ejercitan acá; el resto corre igual (§9, §11).

Códigos de salida del engine (`scripts/sdrl.py`), que son el dialecto de `rom-acquire.py`:

| Código | Significado | Cuándo aparece en la secuencia GC |
|---|---|---|
| 0 | ok | — |
| 2 | uso inválido / fuente desconocida | `--source` mal escrito |
| 3 | archivo o adaptador ausente | `SDRL_GC_SOURCE_DIRS` sin definir o sin ningún `.iso`; un directorio inexistente; **un `.rvz`/`.gcz`/`.wia`/`.ciso` en los directorios** (§3). Se detecta en `acquire`, porque el barrido es parte del `fetch` |
| 7 | la fuente está deshabilitada por config (`enabled: false` en el registry) | fuente OFF; la falta de `--grantor` no corta acá |
| 8 | manifiesto inconsistente | `rom-acquire add` no registró el archivo, o el hash cambió tras promover |
| 9 | verificación no `VERIFIED` / artefacto no promovible | DAT ausente, o mismatch de tamaño/CRC32; `--verification UNVERIFIED` |

Los códigos 0-3 y 7-9 son del engine. **El paso 3 y el paso 4 no comparten ese dialecto**: el código de salida es el de `dolphin-tool`, que sólo dice si esa operación puntual funcionó, y por eso el veredicto que decide la promoción sigue siendo el del DAT.

## 6. Verificar antes de convertir a RVZ (S5)

La regla se enuncia corta: **el DAT se mide sobre el ISO de CleanRip, y el `.rvz` se produce recién cuando el ISO ya está `VERIFIED`.** No hay excepción "para probar rápido", y las tres razones son observables:

- **`dolphin-tool verify` no prueba que el volcado sea el disco.** Verifica el RVZ contra sí mismo —se lee y se descomprime entero— y no establece bit-identidad con el ISO de origen; es un hueco declarado del propio formato (`docs/research/emulator-bios-and-media-prep.md:92`). El único veredicto sobre la identidad del disco es el del DAT, y sólo existe antes de convertir.
- **Convertir cambia tamaño y CRC32.** El RVZ es un contenedor comprimido e indexado: los dos campos que el DAT compara dejan de existir como tales. Un ciclo que convierte primero y verifica después termina en `UNVERIFIED` para siempre, sin que nada esté roto en el disco.
- **La identidad del volcado es irrecuperable.** El ISO de CleanRip es la evidencia; si el flujo sólo conserva el `.rvz`, la próxima corrida no tiene contra qué comparar y el artefacto promovido queda sin procedencia reproducible.

Walks de conversión que hay que evitar, todos con el mismo resultado:

- **`-s`/`--scrub`.** Quita relleno y cambia el tamaño: es exactamente lo que el DAT cuenta. Aunque el flag exista en `dolphin-tool`, en este flujo no se usa nunca.
- **`-f iso` o `-f gcz` como pivote.** Convertir a otro formato y de ahí a RVZ agrega una generación de derivación que nadie verifica.
- **Convertir "para chequear que abre".** Que Dolphin abra el RVZ prueba que el RVZ es legible, no que el disco sea el que el DAT describe.

El orden correcto, con lo que cada paso prueba:

```text
resolve           → un candidato con los directorios y el DAT declarados  (cero bytes movidos)
acquire           → DAT: tamaño + CRC32 → VERIFIED | UNVERIFIED          (bytes en incoming/)
dolphin-tool      → convert -f rvz -c zstd + verify                      (contenedor legible)
promote           → verified/gc/ + inbox.jsonl                           (sólo con VERIFIED)
```

Si el paso 2 dice `UNVERIFIED`, no se sigue: no se convierte, no se promueve y el archivo se queda en `incoming/` con su motivo.

## 7. Multi-disco: `.m3u` en orden de discos

Un juego de GameCube de varios discos no es un set: es una **secuencia**. Dolphin abre `.m3u` y el orden de líneas es lo que decide qué disco pide primero.

- **El adapter escribe el `.m3u` de staging**, con un `.iso` por línea y en el orden de `SDRL_GC_SOURCE_DIRS` (orden natural dentro de cada directorio). Con más de un disco, el `Artifact` apunta a ese `.m3u`; con un solo disco apunta al `.iso`.
- **El `.m3u` es el artefacto que abre el emulador**, no un índice decorativo: los save-states quedan asociados al `.m3u`, así que la secuencia tiene que ser la definitiva antes de jugar. Su nombre es el título saneado (`<Título>.m3u`) y cada línea es el nombre del `.iso` correspondiente.
- **La conversión es por disco, y el `.m3u` no se convierte.** `dolphin-tool convert` recibe cada `.iso` y produce cada `.rvz`; el `.m3u` de los RVZ se escribe después con el mismo orden, porque un `.m3u` no tiene bytes que comprimir.
- **La identidad sigue siendo por disco.** Cada `.iso` se verifica contra su propia entrada del DAT; un `.m3u` no tiene CRC32 y no se verifica.
- **El `.bca` acompaña al disco, no al set, y nunca aparece en el `.m3u`.** El `.m3u` lista ISOs, uno por línea: un *sidecar* ahí sería una línea que Dolphin no puede abrir. Si dos discos del set traen `.bca`, son dos *sidecars* distintos, con el nombre de su disco.

Caso que este documento fija como referencia: **dos discos, dos directorios, dos entradas de DAT, un `.m3u` con dos líneas en orden**.

## 8. `UNVERIFIED` nunca se promueve

La compuerta de la promoción es explícita y no tiene excepción "para probar rápido":

```bash
# rechazo observable, sin tocar verified/ ni el inbox
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform gc --title "Some Game" \
    --source-type own_media --grantor "disco GameCube propio del operador" \
    --verification UNVERIFIED
# ERROR: no se promueve sin verificación VERIFIED (verificación observada: UNVERIFIED)
# exit 9
```

- **El engine re-mide al promover.** `promote` calcula el `sha256` del archivo destino y lo compara con el del origen: si difieren, exit 8 y el artefacto no queda publicado con nombre definitivo (la escritura es un `.sdrl-tmp` + `os.replace`).
- **`UNVERIFIED` no llega al inbox de Enrichment.** La entrada de `inbox.jsonl` la emite `promote`, así que un artefacto no verificado no puede producir metadata enriquecida de algo que nadie probó.
- **Un rechazo no deja basura.** El archivo se queda en `incoming/` con su motivo y el contador de `manifest.jsonl` no se mueve.

## 9. Frontera: hardware pendiente, y GameCube no pide BIOS (S7)

La clase de origen es **`own_media`** y el grantor es el del registry, **«disco GameCube propio del operador»**; es el mismo string que declara el driver y el que queda en el manifiesto. Los dos campos son procedencia registrada, no un requisito de admisión: lo que admite una fuente es su `enabled: true` en el registry. La forma verificable del paso 0 es `scripts/sdrl.py sources`. Nada de esta cadena requiere una fuente comercial habilitada, y ninguna lo está: `gc-game-bytes` sigue `enabled: false` y sólo `gc-own-media` está ON.

**No hay descarga de ROM ni de BIOS, en ninguna forma.** Lo que falta es hardware, no código:

1. **una Wii con Homebrew Channel y CleanRip** — es el camino que produce un ISO 1:1 por red o por SD, sin unidad de PC;
2. **o una lectora de la lista de compatibilidad de Redump**, si se prefiere volcar desde PC con la guía de volcado óptico de Redump como referencia (`docs/research/sdrl-bytes-source-adapters.md` §Fuentes);
3. **los discos propios** — el grantor de la corrida es el disco que el operador tiene en la mano.

El host no tiene unidad óptica ni Wii (`docs/guides/hardware-inventory.md` §Node). Hasta entonces el adapter se ejercita con fixtures sintéticos: ISOs generados en `tests/scripts/`, sin contenido con copyright y sin red. El pipeline completo (registry → DAT → conversión → promoción → inbox) corre igual; lo único que no existe es el disco.

**GameCube no pide BIOS, y el adapter no genera ninguna.** Dolphin trae la *common key* compilada en el árbol y `IPL.bin` sólo habilita el boot menu —no es un requisito de arranque— así que no hay archivo de consola que aportar (`docs/guides/sdrl-ingest-pipeline.md` §6). El adapter no lo lee, no lo verifica y no lo nombra como artefacto: el mensaje de "no hay ningún `.iso`" lo dice explícitamente — no descarga nada ni genera BIOS. Es la diferencia con el carril PS2, donde la BIOS existe y vive fuera del corpus: acá no hay nada que mantener afuera.

## 10. Verificación por efecto

| Chequeo | Comando | Resultado que prueba |
|---|---|---|
| Suite sintética del adapter y del engine | `python3 -m unittest discover -s tests/scripts -v` | verde, sin red y sin escribir en `~/roms` |
| La fuente está habilitada con la clase correcta | `scripts/sdrl.py sources` | `ON gc-own-media … own_media / disco GameCube propio del operador` y `gc-game-bytes` OFF con su `disabled_reason` |
| El volcado es un ISO completo | `stat -c '%s' <disco>.iso` | igual al `size` de su entrada del DAT (1.459.978.240 en un disco de una capa completo) |
| Un contenedor derivado no es entrada | ciclo con un `.rvz` en `SDRL_GC_SOURCE_DIRS` | exit 3, el mensaje nombra el formato observado y por qué no es el ISO, y `~/roms/incoming` no cambia |
| Nada se movió antes de `resolve` | `ls -A ~/roms/incoming` antes y después | igual: `resolve` no transporta bytes |
| Sin DAT no hay veredicto | ciclo con `SDRL_GC_DAT` sin definir | `verification: UNVERIFIED` y `promote` con exit 9 |
| El `.bca` no altera la identidad | correr `acquire` con y sin `<disco>.bca` al lado del `.iso` | mismo `size`, mismo CRC32, mismo veredicto; el `.bca` aparece en `Artifact.extra['bca_sidecars']` y no en el `.m3u` |
| Se verificó antes de convertir | línea del `manifest.jsonl` del set y `dolphin-tool verify -i <juego>.rvz` | el manifiesto ya tenía el veredicto del DAT sobre el `.iso` cuando el `.rvz` se produjo después |
| Multi-disco en orden | `cat ~/roms/incoming/<Juego>.m3u` | una línea por disco, en el orden de `SDRL_GC_SOURCE_DIRS` |
| Promoción atómica | `sha256sum <origen> ~/roms/verified/gc/<archivo>` | hash idéntico; el nombre definitivo aparece sólo tras `os.replace` |
| Handoff idempotente | correr `promote` dos veces y `wc -l ~/roms/enrichment/inbox.jsonl` | mismo número de líneas |

## 11. Huecos declarados

- **El primer volcado real no existe**: no hay Wii con CleanRip ni unidad óptica en el host (§9). Todo lo ejercitado son fixtures sintéticos; ningún byte con copyright entró ni salió.
- **`dolphin-tool` no está instalado** (`docs/guides/ps1-dry-run.md:22`): los pasos 3 y 4 de §5 están documentados desde la documentación del proyecto y la auditoría de formatos (`docs/research/emulator-bios-and-media-prep.md` §3), no desde una corrida en este host.
- **Cobertura del DAT sobre el catálogo GameCube**: no medida acá. Que Redump publique el set de GameCube es un hecho del proyecto; cuántos discos del operador tienen entrada es otra pregunta, y este documento no la responde.
- **Un archivo por corrida en `acquire`** (límite del engine, el mismo que en PS1, PS2 y N64). En un set multi-disco el artefacto apunta al `.m3u` y el set completo viaja en `Artifact.extra`; admitir varios archivos a la vez es trabajo del motor, no de este adapter.
- **El `.rvz` no reemplaza al ISO en el manifiesto.** `promote` cierra con el path que `acquire` registró (el `.iso`, o el `.m3u` del set); el `.rvz` es el contenedor que abre Dolphin y vive aguas abajo del veredicto. Cambiar qué archivo registra el manifiesto es una decisión del engine, no de este adapter.
- **El `.bca` no se verifica contra nada.** Se conserva por procedencia; no hay DAT que lo describa y este documento no inventa una regla de identidad para él.

## 12. Referencias

- `docs/conventions/acquisition-sdrl.md` — contrato `resolve`/`fetch` y las siete sub-funciones que el adapter no re-implementa.
- `docs/guides/sdrl-ingest-pipeline.md` — topología `incoming/` → `verified/` → `media/games`, writer único, handoff a Enrichment, perfiles de firmware (GameCube: ninguno).
- `docs/guides/rom-acquisition.md` — procedencia `source_type` + `grantor` (opcional), `manifest.jsonl`, códigos de salida.
- `docs/research/sdrl-bytes-source-adapters.md` — el plan de adapters por plataforma y el modo de fallo de GameCube (convertir antes de verificar destruye la identidad 1:1 para siempre).
- `docs/research/emulator-bios-and-media-prep.md` §3 — `dolphin-tool convert`/`verify`, flags obligatorios y el hueco de bit-identidad del RVZ.
- `docs/guides/hardware-inventory.md` §Node — el host no tiene unidad óptica ni consola.
- `docs/guides/sdrl-ps1-adapter.md` · `docs/guides/sdrl-n64-adapter.md` · `docs/guides/sdrl-ps2-adapter.md` — los adapters hermanos; mismo helper de DAT y misma compuerta de promoción.
- El adapter `sdrl_gc_disc` (`GameCubeDiscDriver`) — rechazo de contenedores derivados, `.bca` fuera de la identidad, orden de discos y verificación contra el DAT.
