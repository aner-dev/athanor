# Adapter N64 — cartuchos propios con política de byte-order

Status: Active (`feat/sdrl-n64-cart-adapter`, base `forgejo/main@92d01033`). Spec: `odd/tasks/sdrl-n64-cart-adapter.md` S2, S4, S5, S7.
Contrato del driver: `docs/conventions/acquisition-sdrl.md`. Topología de bytes: `docs/guides/sdrl-ingest-pipeline.md`. Plan de adapters por plataforma: `docs/research/sdrl-bytes-source-adapters.md`. Motor previo (procedencia + manifiesto): `docs/guides/rom-acquisition.md`.
Este documento describe **cómo se opera** el segundo adapter de bytes de juego. No provee ni transporta obras ni firmware: los bytes son volcados de cartuchos del operador, y el adapter no descarga nada.

## 1. Qué es, en una línea

**`sdrl_n64_cart` (`N64CartDriver`) toma volcados de cartucho N64 que ya están en el disco del operador, los normaliza a `.z64` big-endian, los identifica contra un DAT estilo No-Intro por tamaño + CRC32 y, sólo si coinciden, devuelve el artefacto como promovible.**

Es el adapter de la fuente `n64-own-cart` (`source_type=own_media`, grantor nombrado: el cartucho propio). Es la segunda plataforma de bytes de juego, y la primera cuyo problema central no es el soporte óptico sino el **orden de los bytes**: el mismo cartucho produce tres archivos distintos según el dumper, y sólo uno de ellos matchea el DAT que se aporte.

Las cinco cosas que **no** hace:

| No hace | Por qué |
|---|---|
| **no descarga ROMs** | el adapter lee directorios locales; no hay cliente HTTP en el camino (S4) |
| **no descarga ni genera BIOS** | N64 no pide archivo de arranque: ningún emulador del carril necesita uno (`docs/guides/sdrl-ingest-pipeline.md` §6, gopher64) |
| **no adivina el byte-order** | lo detecta por *magic bytes* o rechaza la corrida (exit 3); un orden desconocido no se prueba por fuerza bruta (S5) |
| **no reescribe el volcado original** | normalizar escribe un archivo **nuevo** en staging: la copia del operador queda intacta y la corrida es repetible |
| **no escribe en `media/games`** | el único writer de la biblioteca es el gestor DAT (`docs/adr/129-arr-stack-games-leg.md` §2) |

## 2. Contrato de entorno

Dos variables, nada más. Ambas son **entradas del operador**: el adapter no las busca, no las completa y no las cachea.

| Variable | Forma | Qué significa |
|---|---|---|
| `SDRL_N64_SOURCE_DIRS` | directorios separados por `:` | directorios con volcados de cartucho (`.z64`/`.v64`/`.n64`); uno o varios cartuchos por directorio |
| `SDRL_N64_DAT` | ruta a un archivo | DAT estilo No-Intro N64 en XML con **tamaño y CRC32** por entrada (y MD5/SHA1 cuando el DAT los trae) |

Reglas del contrato de entorno, cada una con consecuencia medible:

- **El orden declarado se preserva.** `.../zelda:.../mario` produce esos dos cartuchos en ese orden: el orden entre directorios es el que el operador escribió y no se reordena alfabéticamente. Dentro de un directorio el orden es natural por nombre de archivo (`Cart 2` antes que `Cart 10`).
- **Un directorio puede contener varios volcados.** Cada archivo es un cartucho (una entrada del DAT); el set no cambia la identidad de ninguno. Todos los nombres de destino terminan en `.z64`, y una colisión posterior a la normalización (`rom.z64` y `rom.v64` en el mismo directorio) se resuelve con prefijo `cN-`.
- **Sin `SDRL_N64_DAT` no hay verificación, y sin verificación no hay promoción.** El DAT se aporta; no está versionado en el repo y el adapter no lo descarga. Un `params.dat_path` en el registry sirve de default cuando el entorno no lo declara.
- **El DAT describe el volcado normalizado.** Un DAT No-Intro N64 está hecho sobre `.z64` big-endian; verificar contra él un `.v64` crudo no matchea nunca por más que los bytes sean los del cartucho (§3).
- **La raíz del corpus sigue siendo la del engine:** `--library DIR` > `SDRL_ROMS_ROOT` > `~/roms`.

## 3. Byte-order: `.z64` / `.v64` / `.n64` y la normalización a `.z64`

El cartucho tiene un solo orden de bytes; los dumpers no. El adapter reconoce tres representaciones por los **primeros cuatro bytes** del archivo (offset `0x00`, donde arranca la cabecera del cartucho):

| Sufijo | Nombre habitual | Byte-order | Magic bytes (`0x00`) | Qué es |
|---|---|---|---|---|
| `.z64` | Z64 / imagen nativa | **big-endian** | `80 37 12 40` | el orden del cartucho; **es el destino de la normalización** |
| `.v64` | Doctor V64 | byte-swapped (pares de 16 bits) | `37 80 40 12` | cada par de bytes adyacente está invertido |
| `.n64` | Mr. Backup Z64 | little-endian (words de 32 bits) | `40 12 37 80` | los cuatro bytes de cada word están invertidos |

Reglas de la política, todas observables:

- **La detección es por *magic bytes*, no por extensión.** Un `.v64` renombrado a `.z64` sigue siendo un `.v64`: la extensión no es identidad, es una costumbre del dumper.
- **Se normaliza a `.z64` antes de verificar, y sólo entonces se calcula el CRC32.** Las tres representaciones tienen el **mismo tamaño** (una permutación de bytes), así que el tamaño no distingue nada: lo que cambia es el CRC32. Verificar antes de normalizar compara el set equivocado.
- **La normalización escribe un archivo nuevo; el original no se toca.** El `.z64` se produce en staging y es ese archivo el que entra a `incoming/`, se hashea y se mide contra el DAT. Re-correr la corrida produce el mismo resultado porque la fuente nunca cambió.
- **Un byte-order no reconocido se rechaza antes de escribir un solo byte.** Si los primeros cuatro bytes no son ninguno de los tres *magic*, `resolve`/`acquire` fallan con exit 3 y el mensaje nombra el archivo y el magic observado. El adapter no prueba permutaciones "hasta que algo matchee": eso convertiría una identidad en una adivinanza, y un archivo vacío cae en el mismo rechazo.
- **El DAT BigEndian es la identidad; el set ByteSwapped es otro set.** No-Intro publica sets N64 distintos por orden de bytes. Este adapter toma el **BigEndian** como DAT de referencia porque su salida ya es `.z64`; un volcado crudo contra el set ByteSwapped matchearía el archivo equivocado y la biblioteca quedaría con dos identidades para el mismo cartucho.

El chequeo del operador es una lectura, no una intuición:

```bash
head -c 4 "<volcado>" | xxd -p    # 80371240 = .z64 | 37804012 = .v64 | 40123780 = .n64
```

## 4. Identidad: tamaño + CRC32 contra el DAT No-Intro

El veredicto se apoya en el par que todo DAT No-Intro garantiza: **tamaño exacto en bytes + CRC32**, medidos **sobre el archivo normalizado**. Cuando la entrada trae además MD5 o SHA1, se comparan también; cuando no los trae, no se inventan (`scripts/sdrl_dats.py` es el helper compartido que aplica esa regla, el mismo que usa el adapter PS1).

El DAT que se aporta tiene una sola forma: `datafile` → `game` → `rom`, con `size` y `crc` obligatorios en cada `<rom>`.

```xml
<datafile>
  <game name="Some Game (USA)">
    <rom name="Some Game (USA).z64"
         size="33554432" crc="1a2b3c4d" md5="..." sha1="..."/>
  </game>
</datafile>
```

| Situación | Veredicto | Qué pasa después |
|---|---|---|
| normalizado, tamaño y CRC32 coinciden con una entrada del DAT | `VERIFIED` | el artefacto es promovible |
| normalizado, tamaño o CRC32 difieren | `UNVERIFIED` | queda en cuarentena con el motivo; `promote` lo rechaza |
| no hay `SDRL_N64_DAT`, o el cartucho no está en el DAT | `UNVERIFIED` | igual que arriba: no se promueve |

**`VERIFIED` exige el set completo.** Con varios cartuchos en la corrida, el veredicto es `VERIFIED` sólo si todos los volcados tienen entrada en el DAT y todos coinciden; un solo mismatch deja el artefacto entero en `UNVERIFIED`, con los nombres que fallaron en el motivo.

**Un byte-order no reconocido ni siquiera llega a esta tabla:** se rechaza en `resolve`/`acquire` (exit 3) y no se escribe nada (§3).

**Un hash prueba identidad, no procedencia.** Que el volcado matchee el DAT prueba que los bytes son los del cartucho; de dónde salieron y bajo qué concesión se registra aparte, en los campos opcionales `source_type` y `grantor` del manifiesto (`docs/guides/rom-acquisition.md` §4).

## 5. La secuencia completa

Cuatro pasos, en este orden. El orden no es estilo: el registry decide antes de escribir bytes y la normalización corre antes de verificar.

```bash
# el operador aporta las dos entradas
export SDRL_N64_SOURCE_DIRS="/mnt/dumps/zelda-oot:/mnt/dumps/mario-64"
export SDRL_N64_DAT="/mnt/dumps/no-intro-n64-bigendian.dat"

# 0. estado del registry: la fuente tiene que estar ON (los placeholders de otras
#    plataformas siguen OFF y no resuelven nada)
scripts/sdrl.py sources

# 1. resolve: qué ve el driver, sin mover un solo byte
scripts/sdrl.py resolve --source n64-own-cart

# 2. acquire: procedencia -> staging -> normalización a .z64 -> DAT -> incoming/
scripts/sdrl.py acquire --source n64-own-cart
```

`acquire` imprime el `Artifact` completo: `path` en `incoming/` (el `.z64` normalizado del **primer** cartucho del set, que es lo que la admisión de un archivo por corrida del engine acepta), `sha256` y `size` medidos, y `verification` con el método aplicado. El set completo, con el byte-order detectado de cada volcado y en el orden declarado, queda en el `Artifact` (`files` y `carts`). **Ese `verification` es lo que decide el paso 3** — si dice `UNVERIFIED`, no hay promoción posible.

```bash
# 3. promoción: sólo acepta VERIFIED, y el archivo es el .z64 que quedó en incoming/
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform n64 --title "Some Game" \
    --source-type own_media --grantor "cartucho propio N64 <código>" \
    --verification VERIFIED
```

| Paso | Quién lo hace | Efecto observable |
|---|---|---|
| 0 `sources` | engine | `ON n64-own-cart … own_media / <grantor>`; los placeholders OFF imprimen su `disabled_reason` |
| 1 `resolve` | driver | `Candidate[]` en JSON: afirmaciones (directorios, DAT y cero bytes movidos); acá se detecta el byte-order y se rechaza el desconocido |
| 2 `acquire` | engine + driver | `.z64` normalizado en `incoming/` + línea en `manifest.jsonl` |
| 3 `promote` | engine | `verified/n64/<archivo>` + línea en `enrichment/inbox.jsonl` |

El slug de plataforma es `n64` (el del reader, no el nombre humano) — el path es una clave (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

Códigos de salida del engine (`scripts/sdrl.py`), que son el dialecto de `rom-acquire.py`:

| Código | Significado | Cuándo aparece en la secuencia N64 |
|---|---|---|
| 0 | ok | — |
| 2 | uso inválido / fuente desconocida | `--source` mal escrito |
| 3 | archivo o adaptador ausente | `SDRL_N64_SOURCE_DIRS` sin definir, apuntando a un directorio inexistente o sin volcados; **byte-order desconocido** |
| 7 | la fuente está deshabilitada por config (`enabled: false` en el registry) | placeholder OFF; la falta de `--grantor` no corta acá |
| 8 | manifiesto inconsistente | `rom-acquire add` no registró el archivo, o el hash cambió tras promover |
| 9 | verificación no `VERIFIED` / artefacto no promovible | DAT ausente o mismatch de tamaño/CRC32; `--verification UNVERIFIED` |

## 6. `UNVERIFIED` nunca se promueve

La compuerta de la promoción es explícita y no tiene excepción "para probar rápido":

```bash
# rechazo observable, sin tocar verified/ ni el inbox
scripts/sdrl.py promote --file "<el path que imprimió acquire>" \
    --platform n64 --title "Some Game" \
    --source-type own_media --grantor "cartucho propio N64 <código>" \
    --verification UNVERIFIED
# ERROR: no se promueve sin verificación VERIFIED (verificación observada: UNVERIFIED)
# exit 9
```

- **El engine re-mide al promover.** `promote` calcula el `sha256` del archivo destino y lo compara con el del origen: si difieren, exit 8 y el artefacto no queda publicado con nombre definitivo (la escritura es un `.sdrl-tmp` + `os.replace`).
- **`UNVERIFIED` no llega al inbox de Enrichment.** La entrada de `inbox.jsonl` la emite `promote`, así que un artefacto no verificado no puede producir metadata enriquecida de algo que nadie probó.
- **Un rechazo no deja basura.** El archivo se queda en `incoming/` con su motivo y el contador de `manifest.jsonl` no se mueve.

## 7. Frontera legal y qué falta para el primer volcado real

La clase de origen es **`own_media`** y el grantor es el del registry, **`cartucho N64 propio del operador`**; para promover, el operador puede refinarlo por corrida con el cartucho concreto (`cartucho propio N64 <código>`), y ese string es el que queda en el manifiesto. Los dos campos son procedencia registrada, no un requisito de admisión: lo que admite una fuente es su `enabled: true` en el registry. Nada de esta cadena requiere una fuente comercial habilitada, y ninguna lo está: los placeholders de PS2/GC/PS3 siguen `enabled: false` en `config/arr-stack/sdrl/sources.json`.

**No hay descarga de ROM ni de BIOS, en ninguna forma.** El adapter lee directorios locales; la frontera es la misma del adapter PS1 y no tiene excepción. Lo que **falta es hardware, no código** — y para N64 son dos piezas, no una:

1. **un dumper de cartucho**: OSCR/cartreader, Retrode2 con plug-in N64, o RetroBlaster 2.0 (`docs/research/sdrl-bytes-source-adapters.md` fila 3);
2. **los cartuchos propios** — el grantor de la corrida es el cartucho que el operador tiene en la mano.

El host no tiene ninguno de los dos (`docs/guides/hardware-inventory.md` §Node: sin lectora, sin dumper). Hasta entonces el adapter se ejercita con fixtures sintéticos: imágenes generadas de los tres byte-orders, sin contenido con copyright y sin red. El pipeline completo (registry → normalización → DAT → promoción → inbox) corre igual; lo único que no existe es el cartucho.

Nota que separa N64 de PS1: **acá no hay firmware en juego**. N64 no tiene BIOS que aportar ni que verificar, así que el adapter no roza el carril de firmware de `docs/guides/sdrl-ingest-pipeline.md` §6 en ningún punto.

## 8. Verificación por efecto

| Chequeo | Comando | Resultado que prueba |
|---|---|---|
| Suite sintética del adapter y del engine | `python3 -m unittest discover -s tests/scripts -v` | verde, sin red y sin escribir en `~/roms` |
| La fuente está habilitada con la clase correcta | `scripts/sdrl.py sources` | `ON n64-own-cart … own_media / <grantor>` |
| El byte-order se detecta, no se adivina | `head -c 4 "<volcado>" \| xxd -p` | `80371240` / `37804012` / `40123780`, o rechazo si es otro |
| Lo que entra a `incoming/` ya está normalizado | `head -c 4 ~/roms/incoming/<archivo> \| xxd -p` | `80371240` siempre, venga el volcado en el orden que venga |
| El volcado original no se reescribió | `sha256sum "<volcado>"` antes y después del ciclo | idéntico: normalizar produce un archivo nuevo |
| Nada se movió antes de `resolve` | `ls -A ~/roms/incoming` antes y después | igual: `resolve` no transporta bytes |
| Sin DAT no hay veredicto | ciclo con `SDRL_N64_DAT` sin definir | `verification: UNVERIFIED` y `promote` con exit 9 |
| Promoción atómica | `sha256sum <origen> ~/roms/verified/n64/<archivo>` | hash idéntico; el nombre definitivo aparece sólo tras `os.replace` |
| Handoff idempotente | correr `promote` dos veces y `wc -l ~/roms/enrichment/inbox.jsonl` | mismo número de líneas |

## 9. Huecos declarados

- **El primer volcado real no existe**: no hay dumper ni cartucho (§7). Todo lo ejercitado son fixtures sintéticos; ningún byte con copyright entró ni salió.
- **Cobertura del DAT sobre el catálogo N64**: no medida acá. Que No-Intro publique el set BigEndian es un hecho del proyecto; cuántos cartuchos del operador tienen entrada es otra pregunta.
- **Un archivo por corrida en `promote`.** El engine admite un archivo por `acquire`; en una corrida multi-cartucho el artefacto apunta al primer `.z64` y el set completo viaja en el `Artifact`. Promover el set entero es trabajo del motor, no de este adapter.
- **El orden se preserva, y nada más se promete sobre el orden.** Si el operador necesita una secuencia concreta (por ejemplo, para reportar el resultado de un lote de volcados), la fija con el orden de `SDRL_N64_SOURCE_DIRS`.

## 10. Referencias

- `docs/conventions/acquisition-sdrl.md` — contrato `resolve`/`fetch` y las siete sub-funciones que el adapter no re-implementa.
- `docs/guides/sdrl-ingest-pipeline.md` — topología `incoming/` → `verified/` → `media/games`, writer único, handoff a Enrichment, perfiles de firmware por emulador (N64: ninguno).
- `docs/guides/rom-acquisition.md` — procedencia `source_type` + `grantor` (opcional), `manifest.jsonl`, códigos de salida.
- `docs/research/sdrl-bytes-source-adapters.md` — el plan de adapters por plataforma y por qué N64 va segundo: sin BIOS, con problema de byte-order.
- `scripts/sdrl_n64_cart.py` — el adapter: detección por *magic*, normalización y verificación contra el DAT.
- `docs/guides/sdrl-ps1-adapter.md` — el adapter hermano; comparte helper de DAT y la regla "verificar antes de convertir".
- `docs/guides/hardware-inventory.md` §Node — el host no tiene dumper de cartucho ni lectora óptica.
