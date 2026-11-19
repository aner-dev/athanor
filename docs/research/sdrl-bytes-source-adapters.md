# SDRL — plan de adapters de bytes-source (post-contracto)

Status: Research (`feat/sdrl-openbios-ingest`, base `forgejo/main@1d1e3195f`). Spec: `odd/tasks/sdrl-openbios-ingest.md` S8.
Responde **qué adapter se escribe después** del engine SDRL, no de dónde bajar ROMs. Sin MATERIAL secreto; sin links a ROMs/BIOS con copyright.

Actualización 2026-11-19 (`feat/sdrl-ps1-disc-adapter`): la fila 1 pasó de plan a **driver implementado** (`sdrl_ps1_disc`); lo que sigue faltando es hardware, no código. El resto del plan no cambia. Operación: `docs/guides/sdrl-ps1-adapter.md`.

Actualización 2026-11-19 (`feat/sdrl-n64-cart-adapter`): la fila 3 también pasó a **driver implementado** (`sdrl_n64_cart`). La dependencia de hardware no se movió —sigue faltando dumper y cartucho propio— y el riesgo de byte-order ahora tiene una política explícita: el adapter normaliza a `.z64` big-endian **antes** de verificar. Operación: `docs/guides/sdrl-n64-adapter.md`.

Actualización 2026-11-19 (`feat/sdrl-ps2-dvd-adapter`): la fila 2 pasó a **driver implementado** (`sdrl_ps2_dvd`, fuente `ps2-own-media`). La dependencia de hardware no se movió —sigue faltando lectora de DVD y discos propios— y el modo de fallo de la fila ahora tiene una política explícita: el adapter **sólo** acepta `.iso` de 2048 bytes por sector y verifica antes de `createdvd`, porque re-sectorizar 2352→2048 no reproduce el ISO dominado. Operación: `docs/guides/sdrl-ps2-adapter.md`.

## Veredicto de dependencia

**Los adapters concretos de bytes-source son una dependencia del contrato, no de toda la infraestructura.**

El contrato ya existe en `scripts/sdrl.py` (`resolve`/`fetch`, `Candidate`/`Artifact`), la compuerta sigue en `scripts/rom-acquire.py:57-63,86-94` y la topología en `docs/guides/sdrl-ingest-pipeline.md` §2. Ningún adapter de bytes necesita PVC, namespace, CNP, secret ni Flux. Pueden **planearse ahora** y codificarse en paralelo contra el contrato; lo que no puede hacerse es conseguir bytes reales: el host no tiene lectora óptica, dumper de cartucho, Wii ni PS3 (`docs/guides/hardware-inventory.md:7-23`).

## Orden de implementación y contrato por plataforma

| # | Driver | `source_type` / grantor | Hardware | Salida e identidad | Container | Modo de fallo que importa |
|---|---|---|---|---|---|---|
| 1 | **`sdrl_ps1_disc`** · `PS1DiscDriver` — **implementado** | `own_media` / «disco propio PS1 <serial>» | **pendiente**: lectora CD de la lista compatible de Redump + DiscImageCreator, y discos propios | `.cue`+`.bin` 2352; identidad **tamaño + CRC32** contra el DAT Redump PS1 (MD5/SHA1 cuando el DAT los trae), medida **antes** de convertir; `.m3u` en orden de discos → `chdman createcd` | host; verificación en cluster | una lectora fuera de lista corre el pregap/offset y el dump nunca matchea el DAT |
| 2 | **`sdrl_ps2_dvd`** · `PS2DvdDriver` — **implementado** | `own_media` / «DVD PS2 propio del operador» | **pendiente**: lectora de DVD (lista Redump, más permisiva para DVD que para CD), DIC o MPF, y discos propios; PS2 BIOS aparte, de consola propia y **fuera del corpus** | **sólo** ISO 2048 (`.bin`/2352 rechazado en `resolve`/`acquire`) → `chdman createdvd`; identidad tamaño + CRC32 contra el DAT Redump PS2, medida **antes** de convertir; `.m3u` en orden de discos | host; verificación en cluster | re-sectorizar 2352→2048 o romper dual-layer cambia el CRC32 silenciosamente — por eso el adapter rechaza la imagen cruda en vez de convertirla |
| 3 | **`sdrl_n64_cart`** · `N64CartDriver` — **implementado** | `own_media` / «cartucho propio N64 <code>» | **pendiente**: OSCR/cartreader, Retrode2 + plug-in N64 o RetroBlaster 2.0, y cartuchos propios | `.z64` big-endian **normalizado antes de verificar** (`.z64`/`.v64`/`.n64` detectados por *magic bytes*); identidad **tamaño + CRC32** contra el DAT No-Intro N64, set **BigEndian** (el set ByteSwapped es otro set) | host; verificación en cluster | **byte-order**: normalizar reescribe el archivo y lo saca del set correcto — el adapter normaliza una **copia** en staging, nunca el volcado original, y un orden desconocido se rechaza |
| 4 | `disc_gc_cleanrip` | `own_media` / «disco propio GC <serial>» | Wii con HBC + CleanRip, o unidad de la lista Redump | ISO sin scrubbing → `dolphin-tool convert … -f rvz -c zstd`; DAT sobre el **ISO**, nunca sobre el RVZ | host; verificación en cluster | convertir antes de verificar destruye la identidad 1:1 para siempre |
| 5 | `disc_ps3_dump` | `own_media` (BD) / «disco propio PS3 <serial>»; PSN digital → `purchase` | PS3 con CFW **o** lectora BD compatible; la clave no la extrae un drive de PC | ISO descifrado o carpeta JB; DAT Redump PS3; firmware `PS3UPDAT.PUP` de vendor al reader | host; verificación en cluster | el dump termina pero la clave es un artefacto separado: sin ella no matchea ni bootea |

Contrato común derivado del engine actual:

- `Candidate` debe poder llevar `expected_hash`, `dat_set` y `grantor_ref` (`payload` ya existe en `scripts/sdrl.py`).
- `Artifact.extra` debe poder registrar `pre_container_hash`, `container_hash`, `dat_crc32`, `dat_size` y `transform`; el manifiesto actual de `rom-acquire.py` sólo guarda `sha256` final (`docs/guides/rom-acquisition.md` §5).
- El adapter corre en el **host plane**. El cluster sólo recibe el artefacto ya admitido y verificable.

Lectura de la tabla para la fila 3, que tampoco es plan: el driver `sdrl_n64_cart` (`N64CartDriver`, fuente `n64-own-cart`) existe, toma volcados propios por `SDRL_N64_SOURCE_DIRS` (directorios separados por `:`, en el orden declarado) y verifica contra el DAT que declare `SDRL_N64_DAT` por tamaño + CRC32. **La advertencia de byte-order es la razón de ser del driver**: `.z64` (`80 37 12 40`, big-endian), `.v64` (`37 80 40 12`, byte-swapped) y `.n64` (`40 12 37 80`, little-endian) son el mismo cartucho con los bytes permutados, el tamaño no los distingue y el CRC32 sí; por eso se normaliza a `.z64` **antes** de medir, sin reescribir el volcado del operador. Nunca descarga ROM ni BIOS (N64 no tiene BIOS en este carril) y `UNVERIFIED` no promueve. **La dependencia que queda es hardware**: dumper de cartucho + cartuchos propios; el host no tiene ninguno de los dos (`docs/guides/hardware-inventory.md` §Node). Cómo se opera: `docs/guides/sdrl-n64-adapter.md`.

Lectura de la tabla para la fila 1, que ya no es plan: el driver `sdrl_ps1_disc` (`PS1DiscDriver`, fuente `ps1-own-media`) existe, toma volcados `.cue`/`.bin` propios por `SDRL_PS1_SOURCE_DIRS` (un directorio por disco, separados por `:`) y verifica contra el DAT que declare `SDRL_PS1_DAT` por tamaño + CRC32. Nunca descarga ROM ni BIOS, y `UNVERIFIED` no promueve. **La dependencia que queda es hardware**: lectora CD de la lista Redump + DiscImageCreator + los discos propios; el host actual no tiene unidad óptica. Cómo se opera: `docs/guides/sdrl-ps1-adapter.md`.

Lectura de la tabla para la fila 2, que tampoco es plan: el driver `sdrl_ps2_dvd` (`PS2DvdDriver`, fuente `ps2-own-media`) existe, toma imágenes propias por `SDRL_PS2_SOURCE_DIRS` (directorios separados por `:`, en el orden declarado) y verifica contra el DAT que declare `SDRL_PS2_DAT` por tamaño + CRC32. **La regla de clase de imagen es la razón de ser del driver**: un DVD tiene 2048 bytes de datos de usuario por sector y un volcado crudo 2352 (2048 + sync/cabecera/ECC), así que re-sectorizar produce otro archivo —otro tamaño, otro CRC32— que el DAT del ISO dominado nunca va a matchear; un `.bin` de 2352 se rechaza en `resolve`/`acquire` (exit 3) en vez de convertirse. La verificación corre **antes** de `createdvd` y el `.chd` se produce después, porque `chdman verify` valida el contenedor contra sí mismo, no contra el disco. Nunca descarga ROM ni BIOS: **la BIOS de PS2 queda fuera del corpus** (se vuelca de la consola propia y vive en el config de PCSX2, `docs/guides/sdrl-ingest-pipeline.md` §6) y el adapter no la produce. **La dependencia que queda es hardware**: lectora de DVD + DIC/MPF + los discos propios; el host actual no tiene unidad óptica. Cómo se opera: `docs/guides/sdrl-ps2-adapter.md`.

## Qué se puede ejecutar ya

- **Sí, ahora**: **los adapters PS1, PS2 y N64 ya existen** (`sdrl_ps1_disc`, `sdrl_ps2_dvd` y `sdrl_n64_cart`), ejercitados con fixtures sintéticos de `.cue`/`.bin` multi-disco, de ISOs 2048 multi-disco y de los tres byte-orders de N64; reglas de byte-order, de clase de imagen (`.iso` 2048 sí, `.bin`/2352 no) y de «verificar antes de convertir»; wiring con `scripts/ps1-ingest.sh` (`createcd` vs `createdvd`); esqueletos de registry con `enabled: false` para las demás plataformas hasta que exista grantor real.
- **No, hasta que haya hardware/medios propios**: el primer dump real de PS1/PS2/N64/GC/PS3.
- **PS3 con cautela adicional**: `docs/guides/arr-stack-acquisition-classes.md:14-17` mide que 57,4 % de los títulos notables de PS3 tienen versión PC (Clase A, storefront/Proton, sin DAT). Un driver PS3 debe apuntar al residual Clase B, no al catálogo uniforme; además el host actual no puede abrir esos juegos (`docs/research/videogames-lane.md:71`).

## Fuentes

- `scripts/rom-acquire.py:57-63,86-94,110-118` — compuerta y manifiesto reutilizables.
- `scripts/ps1-ingest.sh:1-13,29-56` — conversión/verificación de medios, explícitamente sin BIOS.
- `docs/guides/arr-stack-topology.md:54-62` y `docs/adr/129-arr-stack-games-leg.md:51-78` — writer único, firmware fuera de `games/`.
- `docs/guides/hardware-inventory.md:7-23` — inventario sin lectora/dumper/consola.
- `wiki.redump.info/Disc_Dumping_Guide_(DIC_CLI)` y `wiki.redump.info/Optical_Disc_Drive_Compatibility` — requisito de drive compatible para CD; DVD más permisivo.
- `retrode.com/en/plug-in-adapters/`, `dumping.guide/carts/nintendo/n64`, `github.com/emukidid/cleanrip` — dumper de cartucho y GC.
- `wiki.rpcs3.net/Help:Dumping_PlayStation_3_games` y `wiki.redump.info/Optical_Disc_Drive_Compatibility:_PlayStation_3_%26_4` — clave PS3 separada del drive.
