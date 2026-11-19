# Pipeline de ingest SDRL — de la cuarentena al emulador

Status: Active (`feat/sdrl-openbios-ingest`, base `forgejo/main@1d1e3195f`). Spec: `odd/tasks/sdrl-openbios-ingest.md` S4-S7.
Contrato del engine: `docs/conventions/acquisition-sdrl.md`. Motor anterior (procedencia + manifiesto + conversión): `docs/guides/rom-acquisition.md`.
Este documento decide **dónde viven los bytes y quién los escribe**, hasta la puerta de la bytes source — y no la cruza. No provee ni transporta firmware propietario: nombra archivos, no los produce.

## 1. El corte, en una línea

**El pipeline se puede cerrar entero sin saber de dónde vienen los juegos; lo único que falta al final es que alguien llene `incoming/`.**

Todo lo demás — staging, verificación, promoción, publicación, handoff a Enrichment, config de emuladores — se ejercita hoy con dos clases de bytes que no requieren decisión de fuente:

1. **Firmware libre** (OpenBIOS MIT, `source_type=author_license`): legal, verificable por hash y **no** es media de juego (§6).
2. **Archivos sintéticos** en `tests/scripts/`: bytes generados, sin contenido con copyright.

Elegir el origen de los bytes de juego es la siguiente slice. Que el pipeline esté cerrado es justamente lo que permite planearla en paralelo (S1/S8): la topología no depende de la respuesta.

## 2. Topología de bytes

Cuatro zonas y una cola. La dirección es única; ninguna zona escribe hacia atrás.

```text
~/roms/
├── incoming/              ← cuarentena: escribe rom-acquire.py add, por cuenta del driver
│   └── manifest.jsonl     ← procedencia: sha256 + source_type + grantor
├── verified/<platform>/   ← artefacto admitido y verificado; escribe el engine (promote)
└── enrichment/
    └── inbox.jsonl        ← handoff post-verificación (lo lee el enriquecimiento)

/data/media/games/<platform>/   ← biblioteca publicada; RomM la lee readOnly
```

| Zona | Quién escribe | Condición de entrada | Condición de salida | Qué es imposible acá |
|---|---|---|---|---|
| `incoming/` | `rom-acquire.py add`, invocado por el engine | fuente `enabled` en el registry (config) | `verification=VERIFIED` | promoción sin verificar; escritura fuera de `rom-acquire.py add` |
| `verified/<platform>/` | engine (`promote`) | `sha256` medido == esperado (o DAT/`chdman verify` cuando aplica) | publicación a `media/games` por el writer único | archivo con hash divergente; nombre de archivo como prueba |
| `media/games/<platform>/` | **gestor DAT (writer único)** | corpus verificado | lectura por RomM | escritura por RomM, por un driver o por el engine |
| `enrichment/inbox.jsonl` | engine (`promote`) | `verification` OK **y** `manifest.jsonl` escrito | consumo por la etapa de enriquecimiento | línea para un artefacto no verificado |

Reglas de la topología, todas con consecuencia medible:

- **La promoción es atómica en el destino.** `incoming/` y `verified/` viven bajo la misma raíz (`~/roms`). El engine copia a un `.sdrl-tmp` y hace `os.replace`: el nombre definitivo aparece recién cuando el archivo ya está completo; la relectura de `sha256` ocurre antes de escribir el inbox.
- **Una fuente deshabilitada no deja basura.** Si la entrada del registry está `enabled: false`, no se llamó a `fetch`: `incoming/` queda vacío (exit 7). Si `verify` falla, el archivo se queda en `incoming/` con su motivo y el contador del manifiesto no se mueve. La procedencia declarada (`source_type`, `grantor`) se registra, no se exige: una entrada sin ella escribe la clase por defecto (`manual`) y grantor vacío, y sigue el camino normal.
- **El nombre del archivo no es identidad.** `verified/` y el inbox se indexan por `sha256`; el nombre se conserva porque el reader lo usa como clave de catálogo, no como prueba.
- **`verified/` es del host, `media/games` es del cluster.** El cruce de esa frontera no lo hace el engine: lo hace el writer único (§3). El engine deja el corpus verificable; publicarlo es un acto del gestor DAT.
- **La ruta `<platform>` es el slug del reader** (`psx`, `ps2`, `n64`, `gc`, `ps3`, `ps4`), no el nombre humano — el path es una clave (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

## 3. Un solo writer, y es el gestor DAT

La regla no nace acá: la decide `docs/adr/129-arr-stack-games-leg.md` §2 y la layoutea `docs/guides/arr-stack-topology.md` §Pata videojuegos. Este documento sólo la obedece.

- **El gestor DAT es el único writer de `media/games`.** Verifica por hash y por eso escribe: cuando dos herramientas quieren escribir el mismo subárbol, escribe la que puede *probar* el resultado.
- **RomM es consumer RO.** Monta `media/games` con `subPath` + `readOnly: true`; es dueño de P0+P1 como caché regenerable y de nada más. Su `/config` (DB, save-states, BIOS) es el único lugar irreemplazable de la pata, pero **no es media**.
- **SDRL tampoco es writer de la biblioteca.** El engine llega hasta `verified/`; el salto a `media/games` es del writer único. Un engine que publica sería el segundo escritor que la regla prohíbe, con el agravante de que lo haría sin DAT.
- **R stack heredado sin re-decidir:** un solo `/data` (`docs/adr/114-arr-stack-media-storage.md`), un `media` namespace, labels por Kustomization y nunca duplicados en el recurso (`docs/adr/045-SSOT-kustomization-labels.md`).
- **BIOS y firmware no son media.** Viven con el emulador, nunca en `games/`: no son obras, son infraestructura de emulación (§6).

La regla que este documento obedece es **ADR-129 §2**. El tracker `odd/tasks/sdrl-openbios-ingest.md` S6 fue corregido en esta misma lane para no citar ADR-128 (la decisión de la capa documentos) como dueño del writer de juegos.

## 4. Seeding: `hardlink`, fijo y no configurable

En los arr-stack el import degradado es una copia 2× que deja al torrent original huérfano: se bajó una vez, se copió, y la copia ya no está sembrando nada (`docs/guides/arr-stack-standards.md` L0). ROMarr expone el mismo par con `IMPORT_MODE` (`hardlink` frente a `move`), y la medición que vuelve obligatoria la regla es histórica: en Gamarr —el primer candidato evaluado y descartado— `move` era el default y **cortaba el seeding** (`docs/research/gamarr-evaluation.md` §6, colisión 5). Referencia vigente y su protocolo de medición: `docs/research/romarr-evaluation.md`.

SDRL toma el equivalente y **lo hardcodea**. Hay dos pasos distintos y la regla no es la misma para los dos:

**a) Promoción dentro de `~/roms` (`incoming/` → `verified/`): `copy2` + `os.replace`.** No hay seed que preservar todavía — el archivo es un candidato en staging — y el reemplazo atómico garantiza que nunca se vea un archivo a medio promover. La copia intermedia existe para poder recalcular y comparar `sha256` antes de publicar el nombre definitivo.

**b) Import de algo que sigue sembrando (subárbol de seed → `verified/`): `link(2)` obligatorio.** Es el caso de ROMarr con `IMPORT_MODE=hardlink` —la misma forma que Gamarr documentó, y por la que se lo usa a él como referencia—, y acá no hay opción. Esta es la regla para la próxima slice de bytes-source; el engine actual todavía no importa desde un seed:

- **No existe modo `move`, ni flag, ni variable de entorno, ni default que alguien pueda cambiar.** El modo de fallo del `move` es un seed huérfano que no produce error: produce silencio. Una convención tiene que volver ese defecto **imposible**, no improbable.
- **La elección es por origen, no por invocación.** Si el artefacto viene de una zona de seeding, el import es hardlink; si viene de la lane DAT (no hay torrent), no hay nada que sembrar y la promoción es rename. El operador no elige: lo determina de dónde salió el archivo.
- **La prueba es inodo + device, no un log.** `stat -c '%d %i' <original> <hardlink>` devuelve los mismos dos números: nadie reescribió ni duplicó. Un `sha256` igual **no** prueba nada acá, porque un hardlink y una copia tienen el mismo hash y sólo el inodo distingue una de otra.
- **El original nunca se borra para "limpiar".** Lo que la regla prohíbe es la copia que deja al seed huérfano; conservar el original es el punto.
- **Frontera declarada:** `link(2)` no cruza filesystems. Cuando el destino es otro filesystem (el salto host → `media/games`, que es un PVC del cluster), el paso degrada a **copia explícita y el original se conserva**; lo que nunca se hace es `move`. En esa frontera la evidencia es `sha256` idéntico + existencia de ambos paths, no el inodo.

## 5. Handoff a Enrichment: post-verificación, por archivo, append-only

El enriquecimiento es una etapa **posterior a la admisión y posterior a la verificación** (S4). No hay excepción para "probar rápido": enriquecer bytes sin identidad verificada produce metadata de un artefacto que nadie probó, y la metadata es caché, no autoridad (`docs/conventions/metadata-enrichment.md` R2).

**La interfaz es un archivo, no una llamada.**

```text
~/roms/enrichment/inbox.jsonl
```

Una línea JSON por artefacto verificado, con exactamente estos campos:

| Campo | Contenido | De dónde sale |
|---|---|---|
| `sha256` | hash medido del artefacto | `verify` (§2) |
| `platform` | slug del reader | `Artifact` |
| `title` | nombre humano | `Artifact` |
| `source_type` | clase de origen declarada (defecto `manual` si no se declaró) | `Artifact`, verbatim |
| `grantor` | quién otorgó el derecho, si el operador lo declaró (vacío si no) | `Artifact`, verbatim |
| `verification` | método(s) con los que se verificó | `verify` |
| `path` | ruta absoluta del artefacto | `promote` |

Propiedades, cada una verificable:

- **Append-only y sin borrado.** Un consumidor puede releer el archivo entero; el engine nunca reescribe líneas anteriores, porque un archivo reescrito no es un log.
- **Idempotente por `sha256+platform`.** Correr `promote` dos veces no duplica la línea: el mismo artefacto en la misma plataforma es la misma identidad. Es la misma propiedad que el protocolo de enriquecimiento exige de todos sus pasos.
- **El engine no enriquece.** No consulta IGDB, no llama a RomM, no scrapea nada. Emite el hecho y se desentiende: el enriquecimiento tiene otro dueño y otro ritmo (`metadata-enrichment.md` §5, cuatro propiedades de forma).
- **Si el archivo no existe, se crea vacío en la primera escritura.** `~/roms` no existe hoy en el host; el engine lo crea, no se versiona, y nada de esto vive en el repo.
- **Una línea sin `verification` es un defecto, no un caso borde.** Un artefacto sin verificar no llega nunca a esta etapa, así que no hay entrada posible que represente ese estado.

## 6. Perfiles de emulador

El pipeline entrega bytes; el emulador los abre con **su** configuración, que vive en el host y no en la biblioteca. La columna que decide es una sola, tomada de la tabla ya auditada: **¿el archivo lo produce una consola?** (`docs/research/emulator-requirements-audit.md` §2 y §3). Este documento **nombra** archivos y rutas; no los provee, no los transporta y no dice de dónde se obtienen.

| Emulador | Plataforma | ¿Firmware de consola? | Ruta que lee | Origen admitido | Estado acá |
|---|---|---|---|---|---|
| **DuckStation** | PS1 | **Sí** — la BIOS es obligatoria, sin fallback HLE | `~/.config/duckstation/bios/` (build AUR `duckstation-qt-bin`; otras builds usan `~/.local/share/duckstation/bios`) | **OpenBIOS MIT** ⇒ `author_license`, `~/.config/duckstation/bios/openbios.bin` | **perfil activo**: ruta del directorio verificada en este host 2026-11-18 |
| **PCSX2** | PS2 | **Sí** — BIOS obligatoria | `~/.config/PCSX2/bios/` (Flatpak: `~/.var/app/net.pcsx2.PCSX2/config/PCSX2/bios`) | ninguna: derivada de consola. OpenPS2BIOS (MIT) llega al **menú**, no a partida retail | nombrado, **sin archivo** |
| **Dolphin** | GameCube / Wii | **No** — la *common key* está compilada en el árbol; `IPL.bin` sólo habilita el boot menu | — | n/a | nombrado, nada que configurar |
| **gopher64** | N64 | **No** — ningún archivo de arranque | — | n/a | nombrado, nada que configurar |
| **RPCS3** | PS3 | **Firmware de *vendor*** (`PS3UPDAT.PUP`, lo publica Sony, se instala sin consola) | `~/.config/rpcs3/dev_flash` tras la instalación del PUP | vendor, **no** consola | nombrado, **sin archivo en el repo** |
| **shadPS4** | PS4 | **Sí** — 34 módulos de firmware derivados de consola; los PUP de Sony están cifrados | `~/.config/shadPS4/sys_modules` | ninguna | nombrado, **sin archivo**; fuera de alcance del operador |

Las rutas de RPCS3 y shadPS4 salen de la documentación de cada proyecto y **no** de una medición en este host (§9): se nombran para que el perfil exista, no para afirmar que están pobladas. DuckStation y PCSX2 sí tienen ruta verificada acá (`docs/research/emulator-bios-and-media-prep.md` §2).

Lectura de la tabla, en tres líneas:

- **Sólo dos de los seis exigen un archivo de consola** (PCSX2 y shadPS4), y RPCS3 pide un archivo de *vendor*. Dolphin y gopher64 no piden nada.
- **DuckStation es el único perfil activo con bytes reales**, y son bytes *libres*: OpenBIOS es MIT, con `source_type=author_license` porque el grantor es el propio proyecto. Eso es lo que permite ejercitar el pipeline completo sin un solo ROM con copyright (S2).
- **`openbios.bin` es firmware, no media.** No entra a `media/games`, no entra a `verified/`, no aparece en `inbox.jsonl` como título: vive en el config del emulador y su procedencia se registra como firmware. La ruta del directorio sí se verificó en el host; que el archivo esté presente es un paso de ops, no un hecho que este documento afirme.

Verificación por efecto, no por nombre de archivo:

```bash
ls -l ~/.config/duckstation/bios            # el directorio existe (verificado 2026-11-18)
md5sum ~/.config/duckstation/bios/*.bin     # DuckStation compara contra su tabla embebida
rg -i "bios found" ~/.config/PCSX2/logs/emulog.txt   # PCSX2: zona, versión y serial reales
```

DuckStation detecta OpenBIOS por la firma `OpenBIOS` en el offset `0x78` (`src/core/bios.cpp`), no por MD5: un build válido se identifica como OpenBIOS y no debería producir `Unknown BIOS hash`. Si aparece esa advertencia, el archivo no fue reconocido y hay que investigarlo. La prueba de que el emulador lo está usando es que arranca con `openbios.bin` seleccionado en la lista de BIOS y sin mensaje de BIOS faltante.

Para PS2 la verificación es **por efecto** y no por hash: PCSX2 no publica tabla de hashes, escanea archivos de 4-8 MiB y loguea `BIOS Found: <zona> vX.YY <serial>`. Una lista de hashes de terceros no es fuente canónica (`docs/research/emulator-bios-and-media-prep.md` §2).

### 6.1 La ruta as-code del perfil (Slice B)

La tabla de arriba dice **qué archivo lee cada emulador**; el archivo que decide **qué claves usa** vive en el repo y se aplica por script, con la convención de `docs/conventions/runtime-settings-as-code.md`: perfil declarativo, applier idempotente con `--check`, backup one-time y verificación por readback. DuckStation es el primer perfil que la recorre completa (`config/arr-stack/emu/duckstation.toml` + `scripts/emu-apply.py`), y la cadena entera se prueba por efecto en orden —firmware presente, config aplicada, arranque sin `No BIOS image found`— con `scripts/emu-smoke.sh` (S5). Cómo se opera, qué prueba cada paso y cómo el molde se repite para PCSX2/Dolphin/gopher64/RPCS3: **`docs/guides/emu-config-as-code.md`** (S6).

Ese smoke no reemplaza nada de este documento: el firmware sigue entrando por `sdrl.py firmware --source openbios-mit` (fuera del corpus) y la procedencia sigue al lado del archivo. Lo único que agrega es el veredicto de los tres eslabones en una sola corrida, con hueco nombrado cuando alguno no pasa.

## 7. Qué desbloquea qué (paralelismo)

| Trabajo | ¿Depende del contrato SDRL? | ¿Depende de la bytes source? | Puede correr ahora |
|---|---|---|---|
| Topología, staging, promoción, manifiesto | no | **no** | sí (esta slice) |
| Handoff a Enrichment | no (el shape de §5 es el contrato) | **no** | sí |
| Perfiles de emulador y firmware libre | no | **no** | sí |
| Research y planeamiento de bytes source (T4) | **no** — el contrato ya está escrito | es *sobre* ella | sí, en paralelo |
| Código de un adaptador real de bytes de juego | **sí** — necesita `resolve`/`fetch` y `Candidate`/`Artifact` | sí | recién con el contrato cerrado |
| Admitir un grantor nuevo | no (se registra en el manifiesto; la admisión es `enabled`) | no | sí |

La frase que resume la decisión y conviene citar entera: **los adaptadores concretos de bytes de juego son una dependencia del contrato, no de la infraestructura.** Por eso el planeamiento de fuentes arranca ya, y la infraestructura no espera a la respuesta.

## 8. Verificación por efecto (del pipeline, no de una fuente)

| Chequeo | Comando | Resultado que prueba |
|---|---|---|
| Zona de cuarentena vacía antes de un ciclo | `ls -A ~/roms/incoming` | nada: el driver es el único que escribe ahí |
| Fuente deshabilitada no produce bytes | ciclo con una fuente `enabled: false` | exit 7 y `incoming/` sigue vacío |
| Procedencia opcional, registrada igual | ciclo con un adaptador que no declara `grantor` | línea de manifiesto con `grantor` vacío y el artefacto sigue hasta `verify` |
| Promoción atómica y sin alteración | `sha256sum <origen> ~/roms/verified/<platform>/<f>` | hash idéntico y nombre definitivo aparece recién tras `os.replace` |
| Seed no huérfano (slice de bytes-source) | `stat -c '%d %i' <seed> ~/roms/verified/<platform>/<f>` y el seed sigue presente | el original sigue ahí y comparte inodo con la entrada verificada |
| Nadie reescribió el artefacto | `sha256sum` antes/después | idéntico |
| Manifiesto consistente | `scripts/rom-acquire.py verify-manifest` | `0 inconsistentes`, exit 0 |
| Handoff idempotente | correr `promote` dos veces y `wc -l` sobre `inbox.jsonl` | mismo número de líneas |
| Enriquecimiento no adelantado | `rg -c verification ~/roms/enrichment/inbox.jsonl` == `wc -l` | toda línea tiene `verification` |

## 9. Huecos declarados

- **`~/roms` no existe todavía en el host** (verificado 2026-11-19: `ls ~/roms` ⇒ *No such file or directory*). Las rutas de §2, §5 y §8 son el contrato que el engine crea; no son estado actual.
- **`openbios.bin` no está presente**: `~/.config/duckstation/bios/` existe y está vacío. La ruta del directorio está verificada; la del archivo es la que el adapter de T2 escribe.
- **Cobertura de OpenBIOS sobre títulos retail**: no medida en esta lane. Que exista un BIOS libre con grantor nombrado es un hecho del proyecto; que todos los títulos arranquen con él es otra pregunta, y este documento no la responde.
- **`RPCS3`/`shadPS4` no se ejercitaron**: no hay firmware ni se buscó. Sus filas vienen de la auditoría de requisitos, no de una prueba en este host.
- **El cruce host → `media/games`** está descrito como paso del writer único; el mecanismo concreto (Job con el claim montado) es de la slice del writer, no de esta.
- **Un documento previo difiere y se declara en vez de armonizarse a ciegas.** `docs/research/emulator-bios-and-media-prep.md` §1 describe DuckStation como "No estricto (HLE fallback)"; `docs/research/emulator-requirements-audit.md` §2 lo corrige — la BIOS es obligatoria y el folclore del fallback HLE es el error común. Acá se toma la auditoría, que cita el README del proyecto. El puntero del tracker a ADR-128 ya fue corregido a ADR-129 §2 en L5.

## 10. El adapter PS1: bytes propios, ya conectados

El primer adapter de bytes de juego existe: `sdrl_ps1_disc` (`PS1DiscDriver`), fuente `ps1-own-media`, `source_type=own_media` con grantor nombrado por corrida. **La topología de §2 y §3 no cambia por eso**: el adapter entra por `resolve`/`fetch` y nada más, que es justamente lo que el contrato prometía (`docs/conventions/acquisition-sdrl.md` §6).

| Sub-función (§2) | Quién la cumple en PS1 | Qué se observa |
|---|---|---|
| `resolve` | driver, leyendo `SDRL_PS1_SOURCE_DIRS` | un candidato por juego; multi-disco = un directorio por disco |
| `fetch` | driver, con staging del engine | bytes en el staging y alta como `incoming/` por `rom-acquire.py add` |
| `admit` | engine: procedencia registrada + admisión por config | `own_media` y su procedencia quedan escritos; sin `grantor` se registra vacío, y sólo una fuente `enabled: false` corta acá (exit 7) |
| `verify` | driver (DAT) y `scripts/ps1-ingest.sh` | tamaño + CRC32 contra `SDRL_PS1_DAT`; `chdman verify` después de convertir |
| `promote` | engine | `verified/psx/` sólo con `VERIFIED`; `UNVERIFIED` rechazado (exit 9) |
| `record` · `enrichment` | engine | `manifest.jsonl` e `inbox.jsonl`, con el mismo shape de §5 |

Tres reglas que conectan el adapter con lo ya escrito, sin renegociar nada:

- **El DAT verifica el volcado, no el contenedor.** La identidad de PS1 es tamaño + CRC32 sobre `.cue`/`.bin`; el `.chd` es para el emulador (§6, DuckStation) y se produce después. Convertir antes de verificar destruye la identidad para siempre — la misma regla que el plan de adapters fija para GameCube.
- **Multi-disco es orden, no set.** El adapter escribe el `.m3u` de staging en el orden de `SDRL_PS1_SOURCE_DIRS` (y orden natural dentro de cada directorio); `scripts/ps1-ingest.sh` escribe después el `.m3u` de los `.chd` en el orden en que recibió los discos. El orden es parte del resultado, no un detalle de invocación.
- **Ningún firmware entra por acá.** El adapter no descarga ROMs ni BIOS: los bytes son discos propios, la BIOS sigue el carril de §6 y `openbios.bin` no aparece en `incoming/`, `verified/` ni en el inbox.

Guía operativa (variables de entorno, secuencia de comandos, verificación por efecto): `docs/guides/sdrl-ps1-adapter.md`.

## 11. El adapter N64: byte-order antes de verificar

El segundo adapter de bytes de juego es `sdrl_n64_cart` (`N64CartDriver`), fuente `n64-own-cart`, `source_type=own_media` con grantor nombrado por corrida. **La topología de §2 y §3 tampoco cambia por esto**: entra por `resolve`/`fetch`, y la única sub-función que agrega una regla propia es `verify`. N64 no tiene BIOS, así que §6 no lo toca en ningún punto.

| Sub-función (§2) | Quién la cumple en N64 | Qué se observa |
|---|---|---|
| `resolve` | driver, leyendo `SDRL_N64_SOURCE_DIRS` | un candidato por corrida; el set de cartuchos, cada uno con su byte-order detectado, en el orden declarado |
| `fetch` | driver, con staging del engine | normalización a `.z64` **en staging** y alta como `incoming/` por `rom-acquire.py add`; byte-order desconocido = exit 3 sin escribir |
| `admit` | engine: procedencia registrada + admisión por config | `own_media` y su procedencia quedan escritos; sin `grantor` se registra vacío, y sólo una fuente `enabled: false` corta acá (exit 7) |
| `verify` | driver (DAT) | tamaño + CRC32 contra `SDRL_N64_DAT`, medidos **sobre el `.z64` normalizado** |
| `promote` | engine | `verified/n64/` sólo con `VERIFIED`; `UNVERIFIED` rechazado (exit 9) |
| `record` · `enrichment` | engine | `manifest.jsonl` e `inbox.jsonl`, con el mismo shape de §5 |

Tres reglas que conectan este adapter con lo ya escrito:

- **El byte-order es una transformación previa a la identidad, no parte de ella.** `.z64` (`80 37 12 40`), `.v64` (`37 80 40 12`) y `.n64` (`40 12 37 80`) son el mismo cartucho con los bytes permutados: mismo tamaño, distinto CRC32. Por eso se normaliza a `.z64` big-endian antes de medir y el DAT de referencia es el set No-Intro **BigEndian**; un orden desconocido se rechaza en vez de probarse a ciegas.
- **Normalizar no reescribe la fuente.** El `.z64` es un archivo nuevo en staging; el volcado del operador queda intacto, así que la corrida es repetible y la evidencia (`sha256` del original) sigue siendo comparable.
- **Ningún firmware entra por acá.** N64 no pide archivo de arranque (§6, gopher64) y el adapter no descarga ROM ni BIOS: los bytes son cartuchos propios, y `verified/n64/` sólo recibe el `.z64` verificado.

Guía operativa (variables de entorno, tabla de byte-orders, secuencia de comandos, verificación por efecto): `docs/guides/sdrl-n64-adapter.md`.

## 12. El adapter PS2: `.iso` 2048 antes que CHD

El tercer adapter de bytes de juego es `sdrl_ps2_dvd` (`PS2DvdDriver`), fuente `ps2-own-media`, `source_type=own_media` con el grantor del registry, «DVD PS2 propio del operador». **La topología de §2 y §3 tampoco cambia**: entra por `resolve`/`fetch`, y la sub-función que agrega reglas propias es `verify`, con una precondición nueva — la geometría del volcado.

| Sub-función (§2) | Quién la cumple en PS2 | Qué se observa |
|---|---|---|
| `resolve` | driver, leyendo `SDRL_PS2_SOURCE_DIRS` | discos en el orden declarado; una entrada que no sea `.iso` 2048 se rechaza acá (exit 3), sin escribir bytes |
| `fetch` | driver, con staging del engine | `.iso` al staging, `.m3u` del set si hay más de un disco, y alta como `incoming/` por `rom-acquire.py add` |
| `admit` | engine: procedencia registrada + admisión por config | `own_media` y su procedencia quedan escritos; sin `grantor` se registra vacío, y sólo una fuente `enabled: false` corta acá (exit 7) |
| `verify` | driver (DAT) | tamaño + CRC32 contra `SDRL_PS2_DAT`, medidos **sobre el `.iso`**, antes de cualquier conversión |
| `promote` | engine | `verified/ps2/` sólo con `VERIFIED`; `UNVERIFIED` rechazado (exit 9) |
| `record` · `enrichment` | engine | `manifest.jsonl` e `inbox.jsonl`, con el mismo shape de §5 |

Tres reglas que conectan este adapter con lo ya escrito:

- **La clase de imagen es parte de la identidad.** Un DVD tiene 2048 bytes de datos de usuario por sector; un volcado crudo tiene 2352 (2048 + sync/cabecera/ECC). Re-sectorizar produce un archivo nuevo —otro tamaño, otro CRC32— así que un `.bin` de 2352 no matchea el DAT del ISO dominado: se rechaza en `resolve`/`acquire` en vez de convertirse, y romper el corte de capa de un DVD9 cambia el CRC32 en silencio.
- **`createdvd`, y después de verificar.** El DAT se mide sobre el `.iso` y el `.chd` se produce después con `chdman createdvd` (nunca `createcd`: es otro tamaño de sector). `chdman verify` valida el contenedor contra sí mismo, no contra el disco — el único veredicto sobre el disco es el del DAT, y sólo existe antes de convertir.
- **Ningún firmware entra por acá.** La BIOS de PS2 es obligatoria para PCSX2, se vuelca de la consola propia y vive en su config (§6): no entra a `incoming/`, no entra a `verified/` y no aparece en el inbox. El engine hace la frontera ejecutable — `sdrl.py firmware` rechaza cualquier destino dentro de la raíz del corpus — y el adapter no la produce ni la lee.

Guía operativa (variables de entorno, regla `.iso`/2352, secuencia de comandos, `.m3u` multi-disco, verificación por efecto): `docs/guides/sdrl-ps2-adapter.md`.

## 13. El adapter GameCube: DAT sobre el ISO, RVZ después

El cuarto adapter de bytes de juego es `sdrl_gc_disc` (`GameCubeDiscDriver`), fuente `gc-own-media`, `source_type=own_media` con el grantor del registry, «disco GameCube propio del operador». **La topología de §2 y §3 tampoco cambia**: entra por `resolve`/`fetch`, y la sub-función que agrega una regla propia es `verify`, con una precondición nueva — el **orden de las operaciones**.

| Sub-función (§2) | Quién la cumple en GameCube | Qué se observa |
|---|---|---|
| `resolve` | driver, leyendo `SDRL_GC_SOURCE_DIRS` | un candidato por corrida con los directorios y el DAT en el payload; el barrido y el orden de discos ocurren en `fetch`, donde un contenedor derivado (`.rvz`/`.gcz`/`.wia`/`.ciso`) se rechaza (exit 3) y la ausencia de cualquier `.iso` también falla con exit 3 |
| `fetch` | driver, con staging del engine | `.iso` al staging con su `.bca` opcional como *sidecar*, `.m3u` del set si hay más de un disco, y alta como `incoming/` por `rom-acquire.py add` |
| `admit` | engine: procedencia registrada + admisión por config | `own_media` y su procedencia quedan escritos; sin `grantor` se registra vacío, y sólo una fuente `enabled: false` corta acá (exit 7) |
| `verify` | driver (DAT) | tamaño + CRC32 contra `SDRL_GC_DAT`, medidos **sobre el `.iso` de CleanRip**, antes de cualquier conversión |
| `promote` | engine | `verified/gc/` sólo con `VERIFIED`; `UNVERIFIED` rechazado (exit 9) |
| `record` · `enrichment` | engine | `manifest.jsonl` e `inbox.jsonl`, con el mismo shape de §5 |

Tres reglas que conectan este adapter con lo ya escrito:

- **El orden de las dos operaciones es el adapter.** El DAT se mide sobre el ISO 1:1 de CleanRip y el `.rvz` se produce recién cuando ese ISO ya está `VERIFIED`. El RVZ es un contenedor comprimido: el tamaño y el CRC32 que el DAT compara dejan de existir, y `dolphin-tool verify` sólo prueba que el RVZ se lee entero, no que el volcado sea el disco. Convertir primero deja el artefacto en `UNVERIFIED` para siempre, sin que nada esté roto en el disco.
- **El `.bca` se conserva y no es identidad.** CleanRip escribe opcionalmente un `.bca` con el código de barras del disco; el adapter lo deja al lado del ISO porque es procedencia del volcado, y no lo cuenta como disco, no lo compara contra el DAT y no mueve el veredicto. Un set con `.bca` y otro sin él, del mismo disco, verifican igual.
- **Ningún firmware entra por acá, porque no hay ninguno.** GameCube no pide archivo de arranque (§6, Dolphin): la *common key* está compilada en el árbol e `IPL.bin` sólo habilita el boot menu. El adapter no descarga ROM ni BIOS y no genera ninguna — no es el caso de PS2, donde la BIOS existe y hay que mantenerla fuera del corpus.

Guía operativa (variables de entorno, regla del ISO de CleanRip y del `.bca`, secuencia con `dolphin-tool`, `.m3u` multi-disco, verificación por efecto): `docs/guides/sdrl-gc-adapter.md`.

## 14. El adapter PS3: ISO ya descifrado y clave separada

El quinto adapter de bytes de juego es `sdrl_ps3_disc` (`PS3DiscDriver`), fuente `ps3-own-media`, `source_type=own_media` con el grantor del registry. **La topología de §2 y §3 tampoco cambia**: entra por `resolve`/`fetch`, y la sub-función que agrega reglas propias es `verify`, con una precondición nueva — la **clase del volcado**.

| Sub-función (§2) | Quién la cumple en PS3 | Qué se observa |
|---|---|---|
| `resolve` | driver, leyendo `SDRL_PS3_SOURCE_DIRS` | discos en el orden declarado y los identificadores de clave declarados; cero bytes movidos |
| `fetch` | driver, con staging del engine | `.iso` al staging, `.m3u` del set si hay más de un disco, y alta como `incoming/` por `rom-acquire.py add`; una entrada sin `CD001` en `0x8000` se rechaza (exit 3) |
| `admit` | engine: procedencia registrada + admisión por config | `own_media` y su procedencia quedan escritos; sin `grantor` se registra vacío, y sólo una fuente `enabled: false` corta acá (exit 7) |
| `verify` | driver (DAT) | tamaño + CRC32 contra `SDRL_PS3_DAT`, medidos sobre el ISO ya descifrado |
| `promote` | engine | `verified/ps3/` sólo con `VERIFIED`; `UNVERIFIED` rechazado (exit 9) |
| `record` · `enrichment` | engine | `manifest.jsonl` e `inbox.jsonl`, con el mismo shape de §5 |

Tres reglas que conectan este adapter con lo ya escrito:

- **La firma ISO9660 es la prueba de que el volcado está en claro.** Un disco de PS3 es un BD de datos de 2048 bytes por sector con volumen ISO9660: un ISO descifrado tiene `CD001` en el descriptor de volumen primario (`0x8000`) y uno cifrado no lo tiene. Sin la firma la entrada se rechaza con el **motivo de clave separada**, en vez de medirse contra el DAT y devolver un mismatch de hash que apunta al paso equivocado. El adapter no descifra y el carril no documenta cómo descifrar.
- **La clave es un artefacto separado, y se declara por nombre.** `SDRL_PS3_KEY_IDS` lleva identificadores, nunca bytes: el adapter los registra como procedencia y no los abre, no los compara y no los pone en la identidad. Un ISO puede verificar contra el DAT y aun así no bootear sin ese artefacto; y una clave de otro disco no se detecta acá. Es la diferencia con §6, donde el firmware es lo que hay que mantener fuera del corpus: aquí lo que queda afuera es también el material que abre la obra.
- **Ningún firmware ni clave entra por acá.** El `PS3UPDAT.PUP` es de vendor y vive en `~/.config/rpcs3/dev_flash` (§6); el material de clave no tiene destino en el repo ni en el corpus. `sdrl.py firmware` rechaza cualquier destino dentro de la raíz del corpus, así que no existe un camino por el que ninguno de los dos termine promovido como si fuera un juego.

Sin paso de contenedor: el ISO descifrado y el `.m3u` del set son lo que RPCS3 abre, así que esta secuencia termina en `promote` — `chdman` y `dolphin-tool` no aparecen, a diferencia de §12 y §13.

**Scope (§7 de este pipeline no lo cubre): el residual Clase B.** Un título de PS3 con build de PC es Clase A/Proton, no necesita DAT y no entra a este carril: 57,4 % de los notables de PS3 están en ese caso (`docs/guides/arr-stack-acquisition-classes.md:14-19`), así que el adapter apunta al 42,6 % restante. Verificar bytes y poder jugarlos son dos preguntas distintas: el techo actual de este host para RPCS3 es la GPU (`docs/research/videogames-lane.md:71`).

Guía operativa (variables de entorno, regla `CD001`/`0x8000`, frontera de clave, secuencia de comandos, `.m3u` multi-disco, verificación por efecto): `docs/guides/sdrl-ps3-adapter.md`.

## 15. Referencias

- `docs/conventions/acquisition-sdrl.md` — contrato del engine: siete sub-funciones, `Candidate`/`Artifact`, ROMarr como referencia.
- `docs/research/romarr-evaluation.md` — ROMarr como referencia viva (registry, búsqueda con scores, transporte, `IMPORT_MODE`): esqueleto y protocolo de la evaluación en sandbox, **pendiente**; `docs/research/gamarr-evaluation.md` — histórico del primer candidato rechazado y origen de la lección de `hardlink`.
- `docs/guides/rom-acquisition.md` — procedencia registrada, manifiesto, conversión; códigos de salida.
- `docs/guides/sdrl-ps1-adapter.md` · `docs/guides/sdrl-n64-adapter.md` · `docs/guides/sdrl-ps2-adapter.md` · `docs/guides/sdrl-gc-adapter.md` · `docs/guides/sdrl-ps3-adapter.md` — los cinco adapters de bytes de juego conectados (`own_media`, verificación DAT) y sus reglas de orden, byte-order, clase de imagen (`.iso` 2048 sí, `.bin`/2352 no), orden de operaciones (DAT sobre el ISO de CleanRip antes de RVZ) y clase de volcado (PS3: sólo ISO ya descifrado, con la clave declarada por nombre).
- `docs/research/emulator-requirements-audit.md` §2-§3 — qué archivo exige cada motor y si sale de una consola (SSOT de la columna 3 de §6).
- `docs/research/emulator-bios-and-media-prep.md` — rutas por build, verificación por CLI, formatos CHD/RVZ.
- `docs/conventions/metadata-enrichment.md` — R2/R5 y el flujo por deployment que consume `inbox.jsonl`.
- `docs/adr/129-arr-stack-games-leg.md` · `docs/guides/arr-stack-topology.md` §Pata videojuegos — escritor único, RomM RO, BIOS fuera del corpus.
- `docs/guides/arr-stack-standards.md` L0/L3c — hardlinks y atomic moves en el mismo filesystem; cinco capas de la pata juegos.
