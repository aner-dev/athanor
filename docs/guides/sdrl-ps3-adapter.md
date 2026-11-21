# Adapter PS3 — ISO ya descifrado y clave como artefacto separado

Status: Active (`feat/sdrl-ps3-disc-adapter`, base `forgejo/main@19bbffab`, post-PR #685). Spec: `odd/tasks/sdrl-ps3-disc-adapter.md` S2, S4, S5, S7.
Contrato del driver: `docs/conventions/acquisition-sdrl.md`. Topología de bytes: `docs/guides/sdrl-ingest-pipeline.md`. Plan de adapters por plataforma: `docs/research/sdrl-bytes-source-adapters.md`. Motor previo (procedencia + manifiesto): `docs/guides/rom-acquisition.md`.
Este documento describe **cómo se opera** el quinto adapter de bytes de juego. No provee ni transporta obras, firmware ni claves: los bytes son discos del operador, el ISO tiene que llegar **ya descifrado**, y el adapter no descarga ni descifra nada.

## 1. Qué es, en una línea

**`sdrl_ps3_disc` (`PS3DiscDriver`) toma ISOs de PS3 que ya están descifrados en el disco del operador, exige la firma ISO9660 `CD001` en `0x8000` como prueba de que el volcado está en claro, los identifica contra un DAT estilo Redump de PS3 por tamaño + CRC32 y, sólo si coinciden, devuelve el artefacto como promovible.**

Es el adapter de la fuente `ps3-own-media` (`source_type=own_media`, grantor nombrado) y el quinto de la serie, después de `sdrl_ps1_disc`, `sdrl_n64_cart`, `sdrl_ps2_dvd` y `sdrl_gc_disc`. Su problema central no es el byte-order ni la geometría de sector ni el orden de dos operaciones: es **que la identidad del disco y el material que lo abre son dos artefactos distintos**. El DAT describe el ISO; la clave no está en el ISO, no la produce el adapter y no entra al corpus. Un volcado puede verificar contra el DAT y aun así no arrancar, y eso no es un defecto del adapter: es la forma de la plataforma.

Las seis cosas que **no** hace:

| No hace | Por qué |
|---|---|
| **no descarga ROMs** | el adapter lee directorios locales; no hay cliente HTTP en el camino (S4) |
| **no descarga ni genera firmware** | el `PS3UPDAT.PUP` lo publica el vendor y se instala sin consola; su lugar es el config de RPCS3, no el corpus (S7, `docs/guides/sdrl-ingest-pipeline.md` §6) |
| **no descarga ni transporta claves** | los identificadores de clave son del operador y viajan como **nombre**, nunca como bytes (`SDRL_PS3_KEY_IDS`, §6) |
| **no descifra, ni documenta cómo descifrar** | el ISO tiene que entrar ya descifrado; sin `CD001` en `0x8000` la entrada se rechaza en vez de trabajarse (S5, §3) |
| **no acepta carpetas JB ni `.pkg`** | el DAT mide tamaño + CRC32 de un archivo: una carpeta no tiene ni lo uno ni lo otro, y un `.pkg` de PSN no es un disco propio (§3) |
| **no escribe en `media/games`** | el único writer de la biblioteca es el gestor DAT (`docs/adr/129-arr-stack-games-leg.md` §2) |

## 2. Contrato de entorno

Tres variables, todas **entradas del operador**: el adapter no las busca, no las completa y no las cachea.

| Variable | Forma | Qué significa |
|---|---|---|
| `SDRL_PS3_SOURCE_DIRS` | directorios separados por `:` | directorios con ISOs **ya descifrados** de discos propios; uno o varios discos por directorio |
| `SDRL_PS3_DAT` | ruta a un archivo | DAT estilo Redump de PS3 en XML con **tamaño y CRC32** por entrada (y MD5/SHA1 cuando el DAT los trae) |
| `SDRL_PS3_KEY_IDS` | identificadores separados por `:` | **nombres** de las claves que el operador ya tiene para esos discos; nunca bytes, nunca material, nunca una ruta que el adapter abra (§6) |

Reglas del contrato de entorno, cada una con consecuencia medible:

- **El orden declarado se preserva.** `.../juego-disc1:.../juego-disc2` produce esos dos discos en ese orden: el orden entre directorios es el que el operador escribió y no se reordena alfabéticamente. Dentro de un directorio el orden es natural por nombre de archivo (`Disc 2` antes que `Disc 10`).
- **Ese orden es el orden de discos del `.m3u`** (§7). Invertirlo produce una partida que arranca en el disco equivocado.
- **Un directorio puede contener varios discos.** Cada `.iso` es una entrada del DAT; el set no cambia la identidad de ninguno. Dos archivos con el mismo nombre en directorios distintos se desambiguan con prefijo `dN-`.
- **Sin `SDRL_PS3_DAT` no hay verificación, y sin verificación no hay promoción.** El DAT se aporta; no está versionado en el repo y el adapter no lo descarga. Un `params.dat_path` en el registry sirve de default cuando el entorno no lo declara.
- **`SDRL_PS3_KEY_IDS` no participa de la verificación.** La identidad la decide el DAT sobre el ISO; la clave se **nombra** para que la procedencia quede completa y para que la ausencia del artefacto separado sea visible antes de jugar, no después (§6). Un identificador de más no cambia el veredicto; su ausencia no lo invalida.
- **La raíz del corpus sigue siendo la del engine:** `--library DIR` > `SDRL_ROMS_ROOT` > `~/roms`.

## 3. Sólo ISO ya descifrado: `CD001` en `0x8000` (S5)

Un disco de PS3 es un **Blu-ray de datos**: 2048 bytes de datos de usuario por sector, con un volumen ISO9660 en los primeros sectores. Cuando el volcado está descifrado, el descriptor de volumen primario —sector 16, offset `0x8000`— arranca con la firma **`CD001`**. Cuando el volcado es el de un disco cifrado, esos sectores son cifrado: no hay descriptor legible y la firma no está. La firma decide, no el nombre del archivo.

| Entrada | Veredicto del adapter | Por qué |
|---|---|---|
| `.iso` descifrado con `CD001` en `0x8000` | **aceptada** | es la forma que el DAT mide y la que RPCS3 abre sin paso intermedio |
| `.iso` sin `CD001` en `0x8000` | **rechazada** (exit 3), con el **motivo de clave separada** | el volcado sigue cifrado o está truncado en la cabecera: falta el artefacto de clave, no un flag del adapter |
| `.bin`, `.cue`, `.mdf`, `.img`, `.nrg` | **rechazada** (exit 3) | volcado de CD en crudo (2352 bytes por sector) o contenedor crudo, no un BD de datos |
| `.3k3y` | **rechazada** (exit 3) | contenedor cifrado de PS3: no es el ISO descifrado que el DAT describe |
| carpeta JB (`/PS3_GAME` con `PS3_DISC.SFB`) o `.pkg` de PSN | **ignorada** | no es un archivo `.iso`: el DAT mide tamaño + CRC32 de un archivo, y una compra digital además es otra clase de origen. Si no queda ningún `.iso`, la corrida falla con exit 3 |
| `.m3u` | **ignorada** | es el índice que el adapter escribe (§7), no una entrada |
| cualquier otro sufijo (`.chd`, `.rvz`, `.7z`, …) | **ignorada** | no es `.iso`; si en los directorios no queda ningún `.iso`, la corrida falla con exit 3 |

Por qué la firma se exige en vez de intentar "arreglar" el archivo, que es la decisión central de este adapter:

- **Descifrar no es volcar, y no es trabajo del adapter.** El adapter no tiene cliente de red, no tiene material de clave y no tiene un camino de descifrado; admitir un ISO cifrado convertiría el carril de ingestión en una herramienta de circumvention (S3). El ISO que entra es el que el operador ya produjo sobre su propio disco.
- **Sin la firma no hay identidad que medir.** El DAT de PS3 describe el volumen en claro: tamaño y CRC32 de ese archivo. Un ISO cifrado es otro archivo con otro tamaño —y su CRC32 cambia por completo— así que medirlo contra el DAT sólo puede dar `UNVERIFIED`, y el motivo real —"falta la clave, no el DAT"— quedaría escondido detrás de un mismatch de hash.
- **El rechazo nombra la causa.** El mensaje dice que no hay firma ISO9660 en `0x8000` y que la clave es un artefacto separado; no dice "hash inválido". La diferencia importa porque manda al operador al paso correcto (producir el ISO descifrado) en vez de a re-volcar un disco que probablemente esté bien.
- **Una carpeta JB no es un caso especial, es una entrada sin identidad.** RPCS3 abre carpetas, pero el DAT no las describe: aceptarlas obligaría a inventar una regla de hash que nadie verifica. Si el volcado está en carpeta, el paso que falta es empaquetarlo a ISO, y el mensaje lo dice.
- **Rechazar es reversible.** El operador re-produce el ISO y la corrida es idéntica. Un ISO cifrado promovido, en cambio, entra a `verified/` con la etiqueta equivocada y falla recién al abrirlo.

El chequeo del operador es una lectura, antes de exportar nada:

```bash
stat -c '%s %n' "<juego>.iso"        # tamaño en bytes, múltiplo de 2048 en un BD de datos
xxd -s 0x8000 -l 5 "<juego>.iso"     # 'CD001' en el descriptor de volumen primario (sector 16)
```

Si `xxd` no devuelve `CD001`, el archivo no está en claro: no es el ISO que este carril acepta.

## 4. Identidad: tamaño + CRC32 contra el DAT Redump

El veredicto se apoya en el par que el DAT de PS3 garantiza: **tamaño exacto en bytes + CRC32** de la imagen ISO. Cuando la entrada trae además MD5 o SHA1, se comparan también; cuando no los trae, no se inventan (`scripts/sdrl_dats.py` es el helper compartido que aplica esa regla, el mismo que usan los adapters PS1, PS2, N64 y GC).

El DAT que se aporta tiene una sola forma: `datafile` → `game` → `rom`, con `size` y `crc` obligatorios en cada `<rom>`.

```xml
<datafile>
  <game name="Some Game (Europe) (Disc 1)">
    <rom name="Some Game (Europe) (Disc 1).iso"
         size="26368000000" crc="1a2b3c4d" md5="..." sha1="..."/>
  </game>
</datafile>
```

| Situación | Veredicto | Qué pasa después |
|---|---|---|
| todos los discos del set coinciden en tamaño y CRC32 con su entrada del DAT | `VERIFIED` | el artefacto es promovible |
| algún disco difiere en tamaño o CRC32 | `UNVERIFIED` | queda en cuarentena con los nombres que fallaron; `promote` lo rechaza |
| no hay `SDRL_PS3_DAT`, o el DAT es ilegible | `UNVERIFIED` | igual que arriba: no se promueve |
| un disco no está en el DAT | `UNVERIFIED` | ese disco queda en la lista de no verificados y arrastra al set |

**`VERIFIED` exige el set completo.** Con varios discos, el veredicto es `VERIFIED` sólo si hay DAT, hay al menos un disco verificado y **ninguno** quedó sin verificar; el `Artifact` publica las dos listas (`verified_discs`, `unverified_discs`) para que el motivo sea legible sin adivinar.

**La clave no entra en la identidad.** No se hashea, no se compara contra el DAT, no se cuenta como disco y no mueve el veredicto (§6). El DAT describe bytes de la obra; el material que la abre es de otra naturaleza y de otro dueño.

**Un hash prueba identidad, no procedencia.** Que el volcado matchee el DAT prueba que los bytes son los del disco; de dónde salieron y bajo qué concesión se registra aparte, en los campos opcionales `source_type` y `grantor` del manifiesto (`docs/guides/rom-acquisition.md` §4).

## 5. La secuencia completa

Tres pasos del engine y el cierre. El orden no es estilo: el registry decide antes de escribir bytes y la firma ISO9660 corre antes del DAT. **No hay paso de conversión**: a diferencia de PS1/PS2 (CHD) y GameCube (RVZ), el ISO descifrado es el formato que el emulador abre, así que `scripts/ps1-ingest.sh` no aparece en esta secuencia.

```bash
# el operador aporta las tres entradas
export SDRL_PS3_SOURCE_DIRS="/mnt/dumps/juego-disc1:/mnt/dumps/juego-disc2"
export SDRL_PS3_DAT="/mnt/dumps/redump-ps3.dat"
export SDRL_PS3_KEY_IDS="<id-de-clave-disc1>:<id-de-clave-disc2>"

# 0. estado del registry: la fuente tiene que estar ON (el placeholder de bytes
#    comerciales sigue OFF y no resuelve nada)
scripts/sdrl.py sources

# 1. resolve: qué ve el driver, sin mover un solo byte
scripts/sdrl.py resolve --source ps3-own-media

# 2. acquire: procedencia -> staging -> firma ISO9660 -> DAT -> alta como incoming/
#    (manifiesto de rom-acquire.py)
scripts/sdrl.py acquire --source ps3-own-media

# 3. promoción: sólo acepta VERIFIED, y el archivo es el path que imprimió acquire
#    (el .m3u del set si hay varios discos, el .iso si hay uno solo)
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform ps3 --title "Some Game" \
    --source-type own_media --grantor "disco PS3 propio del operador" \
    --verification VERIFIED
```

`acquire` imprime el `Artifact` completo: `path` en `incoming/`, `sha256` y `size` medidos, `verification` con el método aplicado, y —en `extra`— `files` (ISOs y el `.m3u` del set), `discs` (índice, nombre, origen, tamaño), `m3u`, `source_dirs`, `dat`/`dat_error`, `verified_discs`, `unverified_discs`, `key_ids` (los identificadores declarados, nunca material) y dos campos que fijan la frontera por escrito: `key_material` («nunca: identificadores solamente») e `iso9660` (dónde se comprobó `CD001`). **Ese `verification` es lo que decide el cierre** — si dice `UNVERIFIED`, no hay promoción posible.

| Paso | Quién lo hace | Efecto observable |
|---|---|---|
| 0 `sources` | engine | `ON ps3-own-media … own_media / disco PS3 propio del operador`; `ps3-game-bytes` OFF con su `disabled_reason` |
| 1 `resolve` | driver | `Candidate[]` en JSON: directorios, DAT e identificadores de clave declarados; cero bytes movidos |
| 2 `acquire` | engine + driver | `.iso` (y el `.m3u` del set) en `incoming/` + línea en `manifest.jsonl`, con la firma ISO9660 comprobada y el veredicto del DAT; acá se rechaza cualquier entrada sin `CD001` en `0x8000` |
| 3 `promote` | engine | `verified/ps3/<archivo>` + línea en `enrichment/inbox.jsonl` |

El slug de plataforma es `ps3` (el del reader, no el nombre humano) — el path es una clave (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

Dos detalles que conviene saber y no son cosméticos:

- **No hay contenedor que producir.** RPCS3 abre el ISO descifrado y el `.m3u` del set directamente; un `.chd` no es un formato suyo. Por eso la secuencia termina en `promote` y no hay un paso 3 de conversión como en PS2 (`chdman createdvd`) o GameCube (`dolphin-tool convert`).
- **`scripts/ps1-ingest.sh` no sirve para este paso.** Manda `.iso` por `chdman createdvd`, que produce el contenedor de PS2. Un `.chd` de un BD de PS3 no es lo que RPCS3 abre, y además rompería la identidad del DAT (§4). Este carril no usa `chdman` en ningún punto.

Códigos de salida del engine (`scripts/sdrl.py`), que son el dialecto de `rom-acquire.py`:

| Código | Significado | Cuándo aparece en la secuencia PS3 |
|---|---|---|
| 0 | ok | — |
| 2 | uso inválido / fuente desconocida | `--source` mal escrito |
| 3 | archivo o adaptador ausente | `SDRL_PS3_SOURCE_DIRS` sin definir o sin ningún `.iso`; un directorio inexistente; **un `.iso` sin `CD001` en `0x8000`, un volcado de CD en crudo o un contenedor cifrado**; y los casos en que no queda ningún `.iso` porque sólo había carpetas JB o `.pkg` (§3) |
| 7 | la fuente está deshabilitada por config (`enabled: false` en el registry) | fuente OFF; la falta de `--grantor` no corta acá |
| 8 | manifiesto inconsistente | `rom-acquire add` no registró el archivo, o el hash cambió tras promover |
| 9 | verificación no `VERIFIED` / artefacto no promovible | DAT ausente, o mismatch de tamaño/CRC32; `--verification UNVERIFIED` |

Los códigos 0-3 y 7-9 son los del engine, iguales en los cinco adapters. El rechazo por falta de firma es **exit 3** —la entrada no es la clase de archivo que el adapter admite— y su mensaje nombra la clave separada; el mismatch de hash es **exit 9** en `promote`, porque el archivo sí era un ISO y lo que falló fue la identidad.

## 6. La clave es un artefacto separado (`SDRL_PS3_KEY_IDS`, S4)

Es la frontera que hace distinto a este adapter, y conviene enunciarla dos veces porque se confunde seguido: **el ISO y la clave no viajan juntos, no se verifican juntos y no se promueven juntos.**

| Qué es | Dónde vive | Qué hace el adapter |
|---|---|---|
| el **ISO descifrado** | en los directorios de `SDRL_PS3_SOURCE_DIRS` | lo mide, lo verifica contra el DAT y lo pone en `incoming/` |
| los **identificadores de clave** | en `SDRL_PS3_KEY_IDS`, como nombres | los registra en `Artifact.extra['key_ids']` como procedencia: no los abre, no los resuelve, no los compara |
| el **material de clave** | fuera del repo y fuera del corpus (`verified/`, `inbox.jsonl`, `media/games`) | no lo lee, no lo transporta y no lo nombra |

Reglas de la frontera, cada una con su consecuencia:

- **Sólo nombres, nunca bytes.** `SDRL_PS3_KEY_IDS` acepta identificadores de **forma** acotada (`1-64` caracteres de `[A-Za-z0-9._/-]`): alcanza para un serial o un alias y deja afuera cualquier bloque de clave. Un valor que no tenga esa forma se rechaza (exit 3) y el mensaje **nunca repite el valor**, porque podría ser material. La forma del contrato es lo que impide que una credencial entre al manifiesto, al inbox o al historial de la shell por accidente.
- **La clave no se verifica contra nada acá.** No hay comprobación de que la clave corresponda al disco, ni de que exista: eso ocurre en la consola o en el emulador, no en el carril de bytes. Verificar la clave sería, además, la única forma de introducir material en el camino.
- **`VERIFIED` no promete que arranque.** Un ISO puede matchear el DAT y aun así no bootear sin el artefacto separado: el DAT describe el disco, no el derecho ni la capacidad de abrirlo. La consecuencia práctica es que la ausencia de clave se diagnostica como "no arranca en RPCS3", no como un error del pipeline —y por eso los identificadores se registran, para que esa causa esté escrita antes de jugar.
- **El modo de fallo clásico de la plataforma es exactamente ése**: el volcado termina bien, el DAT lo confirma, y el juego no bootea porque la clave es de otro disco o no está. El adapter no puede prevenirlo —no la tiene— pero sí puede impedir que se disfrace de error de verificación (S5, §3).
- **El engine hace ejecutable la frontera del corpus.** `sdrl.py firmware` rechaza cualquier destino dentro de la raíz del corpus, así que ni el firmware ni la clave tienen un camino por el que terminen promovidos como si fueran un juego.

## 7. Multi-disco: `.m3u` en orden de discos

Un juego de PS3 de varios BDs no es un set: es una **secuencia**. RPCS3 abre `.m3u` y el orden de líneas es lo que decide qué disco pide primero.

- **El adapter escribe el `.m3u` de staging**, con un `.iso` por línea y en el orden de `SDRL_PS3_SOURCE_DIRS` (orden natural dentro de cada directorio). Con más de un disco, el `Artifact` apunta a ese `.m3u`; con un solo disco apunta al `.iso`.
- **El `.m3u` es el artefacto que abre el emulador**, no un índice decorativo: los save-states quedan asociados al `.m3u`, así que la secuencia tiene que ser la definitiva antes de jugar. Su nombre es el título saneado (`<Título>.m3u`) y cada línea es el nombre del `.iso` correspondiente.
- **No hay `.m3u` de contenedores derivados que reescribir.** Como no hay conversión, el `.m3u` que escribe el adapter es el que se promueve; en PS2 y GameCube hay un segundo `.m3u` aguas abajo (`chdman`, `dolphin-tool`) que puede volver a ordenar mal.
- **La identidad sigue siendo por disco.** Cada `.iso` se verifica contra su propia entrada del DAT; un `.m3u` no tiene CRC32 y no se verifica.
- **La clave acompaña al disco, no al set, y nunca aparece en el `.m3u`.** El `.m3u` lista ISOs, uno por línea: un identificador ahí sería una línea que RPCS3 no puede abrir.

Caso que este documento fija como referencia: **dos BDs, dos directorios, dos entradas de DAT, dos identificadores de clave, un `.m3u` con dos líneas en orden**.

## 8. `UNVERIFIED` nunca se promueve

La compuerta de la promoción es explícita y no tiene excepción "para probar rápido":

```bash
# rechazo observable, sin tocar verified/ ni el inbox
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform ps3 --title "Some Game" \
    --source-type own_media --grantor "disco PS3 propio del operador" \
    --verification UNVERIFIED
# ERROR: no se promueve sin verificación VERIFIED (verificación observada: UNVERIFIED)
# exit 9
```

- **El engine re-mide al promover.** `promote` calcula el `sha256` del archivo destino y lo compara con el del origen: si difieren, exit 8 y el artefacto no queda publicado con nombre definitivo (la escritura es un `.sdrl-tmp` + `os.replace`).
- **`UNVERIFIED` no llega al inbox de Enrichment.** La entrada de `inbox.jsonl` la emite `promote`, así que un artefacto no verificado no puede producir metadata enriquecida de algo que nadie probó.
- **Un rechazo no deja basura.** El archivo se queda en `incoming/` con su motivo y el contador de `manifest.jsonl` no se mueve.
- **La clave no es un atajo.** No existe una `--verification VERIFIED` que se apoye en "tengo la clave": el veredicto sale del DAT sobre los bytes, y nada más.

## 9. Frontera: hardware pendiente, nada descargado, y sólo el residual Clase B (S7)

La clase de origen es **`own_media`** y el grantor es el del registry, **«disco PS3 propio del operador»** —el mismo patrón que PS1, PS2 y GC—; es el mismo string que declara el driver y el que queda en el manifiesto. Los dos campos son procedencia registrada, no un requisito de admisión: lo que admite una fuente es su `enabled: true` en el registry. La forma verificable del paso 0 es `scripts/sdrl.py sources`. Nada de esta cadena requiere una fuente comercial habilitada, y ninguna lo está: `ps3-game-bytes` sigue `enabled: false` en `config/arr-stack/sdrl/sources.json` y sólo `ps3-own-media` está ON.

**No hay descarga de ROM, de firmware ni de clave, en ninguna forma; y no hay descifrado implementado.** Lo que falta es hardware y medios propios, no código:

1. **una PS3 con CFW** — el camino que produce el volcado desde la consola, con sus propias claves; o
2. **una lectora de BD de la lista de compatibilidad de Redump** para PS3/PS4 — la clave no la extrae un drive de PC, y por eso el volcado de PC y el material de clave son dos operaciones distintas (`docs/research/sdrl-bytes-source-adapters.md` §Fuentes);
3. **los discos propios** — el grantor de la corrida es el disco que el operador tiene en la mano;
4. **el firmware de RPCS3** — el `PS3UPDAT.PUP` lo publica el vendor y se instala sin consola; vive en `~/.config/rpcs3/dev_flash`, no en `verified/` ni en el inbox (`docs/guides/sdrl-ingest-pipeline.md` §6).

El host no tiene unidad óptica ni PS3 (`docs/guides/hardware-inventory.md` §Node). Hasta entonces el adapter se ejercita con fixtures sintéticos: ISOs generados en `tests/scripts/`, sin contenido con copyright, sin red y sin una sola clave. El pipeline completo (registry → firma ISO9660 → DAT → promoción → inbox) corre igual; lo único que no existe es el disco.

**El scope de esta lane es el residual Clase B, y la regla es dura.** Un título de PS3 **con versión de PC es Clase A**: entra por storefront y corre por **Proton**, que es capa de compatibilidad y no emulador, así que no hay nada que emular y **no necesita set DAT** — por lo tanto no entra a este carril ni al presupuesto del corpus. La cifra está medida, no estimada: **57,4 % de los títulos notables de PS3 (1.045/1.819) tienen release de PC** (`docs/guides/arr-stack-acquisition-classes.md:14-19`), así que el catálogo que este adapter puede tocar es el **42,6 % restante**, que se concentra en la primera party de la era —Uncharted, inFamous, Killzone, Resistance, God of War III/Ascension, Gran Turismo, MotorStorm, LittleBigPlanet— y es justo la clase que más exige al SPU del Cell. Las dos consecuencias:

- **Un driver PS3 apunta al residual, no al catálogo uniforme.** Cablear PS3 "porque hay adapter" sobre títulos que corren mejores en Proton es trabajo perdido: bytes grandes, verificación lenta y una experiencia peor.
- **Y el residual tampoco corre en este host.** RPCS3 no pide consola, pero el techo acá es la GPU: el tier recomendado arranca en RX 5600 XT / RTX 2060 y una Vega de 7 CU está varios escalones abajo — menús y títulos 2D sí, el catálogo pesado no (`docs/research/videogames-lane.md:71`, `docs/research/games-hardware-viability.md` §2). Verificar bytes y poder jugarlos son dos preguntas distintas, y este documento no confunde una con la otra.

## 10. Verificación por efecto

| Chequeo | Comando | Resultado que prueba |
|---|---|---|
| Suite sintética del adapter y del engine | `python3 -m unittest discover -s tests/scripts -v` | verde, sin red, sin claves y sin escribir en `~/roms` |
| La fuente está habilitada con la clase correcta | `scripts/sdrl.py sources` | `ON ps3-own-media … own_media / disco PS3 propio del operador` y `ps3-game-bytes` OFF con su `disabled_reason` |
| El volcado está en claro | `xxd -s 0x8000 -l 5 <juego>.iso` | `CD001`: es ISO9660 legible, o sea está descifrado |
| Un ISO cifrado se rechaza con el motivo correcto | ciclo con un `.iso` sin `CD001` en `SDRL_PS3_SOURCE_DIRS` | exit 3, el mensaje nombra la firma ausente y la clave separada, y `~/roms/incoming` no cambia |
| Una carpeta JB o un `.pkg` no son entrada | ciclo con `/PS3_GAME` o un `.pkg` en los directorios, sin ningún `.iso` | exit 3: no hay `.iso` que medir, y el mensaje dice que sólo lee volcados ya descifrados |
| Nada se movió antes de `resolve` | `ls -A ~/roms/incoming` antes y después | igual: `resolve` no transporta bytes |
| Sin DAT no hay veredicto | ciclo con `SDRL_PS3_DAT` sin definir | `verification: UNVERIFIED` y `promote` con exit 9 |
| La clave no entra a la identidad ni al corpus | `acquire` con y sin `SDRL_PS3_KEY_IDS`, y `rg -c <id-de-clave> ~/roms` | mismo `size`, mismo CRC32, mismo veredicto; el identificador no aparece en `manifest.jsonl` ni en `inbox.jsonl` |
| Un valor que no es un nombre se rechaza sin repetirse | ciclo con una cadena larga en `SDRL_PS3_KEY_IDS` | exit 3, el mensaje da la forma esperada y **no** imprime el valor |
| Multi-disco en orden | `cat ~/roms/incoming/<Juego>.m3u` | una línea por disco, en el orden de `SDRL_PS3_SOURCE_DIRS` |
| Promoción atómica | `sha256sum <origen> ~/roms/verified/ps3/<archivo>` | hash idéntico; el nombre definitivo aparece sólo tras `os.replace` |
| Handoff idempotente | correr `promote` dos veces y `wc -l ~/roms/enrichment/inbox.jsonl` | mismo número de líneas |

## 11. Huecos declarados

- **El primer volcado real no existe**: no hay PS3 con CFW, ni unidad de BD, ni discos propios en el host (§9). Todo lo ejercitado son fixtures sintéticos; ningún byte con copyright, ningún firmware y ninguna clave entró ni salió.
- **Ningún ISO real se descifró acá, y este documento no enseña cómo.** El adapter recibe el ISO ya descifrado y lo único que sabe del cifrado es que su ausencia de firma es un rechazo.
- **Correspondencia entre el DAT y el volcado descifrado**: no medida. Que Redump publique el set de PS3 es un hecho del proyecto; cuál de sus entradas corresponde al ISO en claro de un título concreto es una pregunta que responde el primer disco real, no este documento. Un DAT de otro tipo de volcado no matchea, y eso se verá como `UNVERIFIED`, no como un error del adapter.
- **RPCS3 no se ejercitó**: no hay firmware instalado y no se buscó (`docs/guides/sdrl-ingest-pipeline.md` §9). La afirmación "el ISO descifrado y el `.m3u` son lo que RPCS3 abre" viene de la auditoría de requisitos, no de una corrida en este host.
- **El peso del catálogo PS3 no está presupuestado acá.** Un BD de una capa son decenas de GB: el adapter verifica bytes, no decide almacenamiento (`docs/research/videogames-storage-budget.md` mide sets, no este residual).
- **Un archivo por corrida en `acquire`** (límite del engine, el mismo que en PS1, PS2, N64 y GC). En un set multi-disco el artefacto apunta al `.m3u` y el set completo viaja en `Artifact.extra`; admitir varios archivos a la vez es trabajo del motor, no de este adapter.
- **La clave no tiene verificación de ningún tipo.** El adapter registra identificadores y no comprueba correspondencia: una clave equivocada produce un artefacto `VERIFIED` que no bootea, y ese es el estado honesto de la plataforma (§6).

## 12. Referencias

- `docs/conventions/acquisition-sdrl.md` — contrato `resolve`/`fetch` y las siete sub-funciones que el adapter no re-implementa.
- `docs/guides/sdrl-ingest-pipeline.md` — topología `incoming/` → `verified/` → `media/games`, writer único, handoff a Enrichment, perfiles de firmware (PS3: PUP de vendor, fuera del corpus).
- `docs/guides/rom-acquisition.md` — procedencia `source_type` + `grantor` (opcional), `manifest.jsonl`, códigos de salida.
- `docs/research/sdrl-bytes-source-adapters.md` — el plan de adapters por plataforma, la fila 5 ya implementada y el modo de fallo de PS3 (la clave es un artefacto separado: sin ella no matchea ni bootea).
- `docs/guides/arr-stack-acquisition-classes.md` — Clase A vs Clase B y la cifra medida de 57,4 % de notables de PS3 con release de PC.
- `docs/research/emulator-requirements-audit.md` §2-§3 — RPCS3 pide firmware de vendor, no de consola.
- `docs/research/videogames-lane.md` §4 — el techo de GPU que hoy deja a PS3 en menús y títulos 2D.
- `docs/guides/hardware-inventory.md` §Node — el host no tiene unidad óptica ni consola.
- `scripts/sdrl.py` · `scripts/sdrl_dats.py` — engine (admisión por config, manifiesto, promoción) y helper de DAT compartido por los cinco adapters.
- `docs/guides/sdrl-ps1-adapter.md` · `docs/guides/sdrl-n64-adapter.md` · `docs/guides/sdrl-ps2-adapter.md` · `docs/guides/sdrl-gc-adapter.md` — los adapters hermanos; mismo helper de DAT y misma compuerta de promoción.
