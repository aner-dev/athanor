# Requisitos por emulador — qué archivo exige cada motor, y si sale de una consola

Status: Research (`feat/arr-stack-games`, base `forgejo/main@bb5bc2bab`). Specs: `odd/tasks/arr-stack-games.md` T2 (S2, S6); hereda S2 de `odd/tasks/arr-stack-videogames.md`.
Responde **una** pregunta: por cada emulador, qué archivo exige estrictamente para arrancar, de dónde es ese archivo por naturaleza (consola o vendor), si existe reemplazo libre y qué se pierde sin él.
**No** decide adquisición (T3, el documento de clases de adquisición de este slice), ni topología (T10), ni viabilidad de host (→ `docs/research/games-hardware-viability.md`). Sin MATERIAL secreto: este documento **nombra** archivos, nunca los produce, no dice de dónde salen y no contiene claves, BIOS ni dumps.

## 1. Las tres capas que la pregunta conflaciona

La discusión recurrente —"¿necesito la consola?" — no tiene una respuesta. Tiene tres, porque la frase mezcla tres cosas:

| Capa | Qué es | ¿La produce una consola en tu casa? |
|---|---|---|
| **(a) Emulador** | el programa que **reimplementa el hardware** en software | **Nunca.** No consulta tu consola: reimplementa el chip |
| **(b) Prerrequisito derivado de consola** | un archivo que **sólo puede producirse desde hardware que tenés**: BIOS, claves, módulos de firmware | **Sí, por definición.** O lo producís vos desde tu unidad |
| **(c) Contenido** | los datos del juego | No sale de la consola: la consola lo lee |

**Un emulador nunca necesita una consola en tu casa.** (a) es software puro; que reimplemente una máquina no implica tenerla. Lo que sí puede faltar es (b): un archivo que el emulador pide *porque el fabricante lo puso en la máquina y no en el juego*. Ese archivo es la única razón por la que una consola aparece en la conversación.

De ahí la distinción que este documento usa de acá en adelante:

- **(a) sin (b) ni consola** → el emulador corre hoy, con lo que hay en el repo del proyecto.
- **(b) de vendor** → el archivo lo publica el fabricante y se instala sin consola (PS3). Consola: **no**.
- **(b) de consola** → el archivo sólo existe en una unidad física (PS2, PS1, Xbox, PS4, Switch). Consola: **sí**, y ningún documento de este repo provee ese archivo.

> Regla dura de este documento: se nombra **qué es** el archivo, nunca **de dónde se obtiene**. La clase de adquisición y su política viven en la enmienda de T3 y en ADR-128, no acá.

## 2. Tabla por emulador

| Emulador | Plataforma | Qué exige estrictamente para arrancar | ¿De consola o de vendor? | ¿Existe reemplazo libre? | Qué se degrada si falta |
|---|---|---|---|---|---|
| **PCSX2 2.8** | PS2 | **BIOS de PS2**, obligatoria: no hay emulación de BIOS por software | **Consola** | **Parcial**: OpenPS2BIOS (MIT, v0.6) lleva ~74 discos comerciales al **menú** | Sin BIOS no hay arranque. Con OpenPS2BIOS: menú sí, partida no — el título retail sigue pidiendo la BIOS original |
| **Dolphin** | GameCube + Wii | **Nada.** La *common key* de Wii está compilada en el árbol (`Source/Core/Core/IOS/IOSC.cpp`, `HANDLE_COMMON_KEY`) | — no aplica | n/a: no hace falta nada | Sólo el **boot menu** de GameCube, que usa el IPL. El arranque directo de un título no lo necesita |
| **RPCS3** | PS3 | **Firmware de PS3** (`PS3UPDAT.PUP`) | **Vendor**: lo publica Sony y se instala sin consola | No, pero **irrelevante**: el archivo es del vendor, no de tu casa | Sin firmware no arranca ningún título |
| **DuckStation** | PS1 | **BIOS de PS1**, obligatoria | **Consola** | **No.** El folclore de que existe un fallback HLE es el error común | Sin BIOS no hay arranque, punto |
| **shadPS4** | PS4 | **34 módulos de firmware** | **Consola** | **No** | Sin módulos no arranca. Los PUP de Sony están cifrados y el proyecto declara que **no puede descifrarlos** |
| **Cemu 2.x** | Wii U | **Claves**, sólo si el contenedor está **cifrado** (WUD/WUX) | **Consola** (para esos dos formatos) | **Sí, por la vía del formato**: un WUA ya descifrado no pide ninguna clave | Con WUA descifrado, nada. Con WUD/WUX y sin claves, no abre |
| **PPSSPP** | PSP | **Nada** (HLE completo) | — no aplica | n/a | Nada |
| **melonDS 1.1** | DS / DSi | **Nada** para boot directo; FreeBIOS viene en el árbol | — para jugar: el firmware real sólo hace falta para el **menú** y el modo DSi | **Sí**: FreeBIOS es parte del proyecto | Sin firmware real: no hay menú de consola ni modo DSi; los títulos DS corren igual |
| **Azahar** | 3DS | **Nada** para arrancar; el *keyblob* está compilado en el árbol | — no aplica | **Sí**, embebido en el árbol | Bota títulos sin cifrar; **rechaza rips cifrados por política del proyecto** |
| **MesenCE · ares** | NES / SNES | **Nada** | — no aplica | n/a | Nada. El chip de lockout (CIC/10NES) es un *handshake de autenticación*, no cifrado: los bytes del ROM están en claro y el emulador lo simula |
| **SameBoy · Gambatte** | GB / GBC | **Nada** | — no aplica | n/a | Nada |
| **mGBA** | GBA | **Nada** | — no aplica | n/a | Nada |
| **gopher64 · ares** | N64 | **Nada** | — no aplica | n/a | Nada |
| **xemu** | Xbox (2001) | **MCPX boot ROM + flash BIOS** | **Consola** | **No** | Sin esos dos no hay arranque. La **EEPROM es opcional**: el emulador crea una por defecto |

### 2.1 De dónde sale cada afirmación

| Fila | Qué dice el proyecto | Dónde se lee |
|---|---|---|
| PCSX2 | la BIOS es requisito, y no hay alternativa soportada | README y FAQ de `pcsx2/pcsx2` |
| PCSX2 (reemplazo) | OpenPS2BIOS se declara MIT, v0.6, y su alcance es llegar al menú en ~74 discos comerciales — **cifra de conteo comunitario, no publicada por el proyecto** `[?]` | README/repo de OpenPS2BIOS |
| Dolphin | la *common key* está en el árbol como `HANDLE_COMMON_KEY`; el IPL es opcional (boot menu) | `Source/Core/Core/IOS/IOSC.cpp`; FAQ de `dolphin-emu/dolphin` |
| RPCS3 | firmware obligatorio y su formato de instalación | quickstart de la wiki de `RPCS3/rpcs3` |
| DuckStation | la BIOS es obligatoria; no hay HLE de BIOS | README de `stenzek/duckstation` |
| shadPS4 | lista los módulos de firmware que necesita y declara que no puede descifrar los PUP de Sony | README y FAQ de `shadps4-emu/shadPS4` |
| Cemu | las claves sólo intervienen en contenedores cifrados; WUA no | FAQ de `cemu-project/Cemu` |
| PPSSPP | emula por HLE, sin BIOS | README de `hrydgard/ppsspp` |
| melonDS | FreeBIOS incluido; el firmware real habilita menú y modo DSi | README de `melonDS-emu/melonDS` |
| Azahar | el *keyblob* está en el árbol; los títulos cifrados se rechazan por política | README de `azahar-emu/azahar` |
| MesenCE · SameBoy · Gambatte · mGBA | sin archivo de arranque; el lockout CIC/10NES es autenticación, no cifrado | README de cada proyecto + descripción pública del CIC |
| gopher64 · ares | no requiere archivos de arranque | README de ambos |
| xemu | MCPX boot ROM y flash BIOS obligatorios; la EEPROM se genera por defecto si falta | documentación de `xemu-project/xemu` |
| **§2 completo** | la lectura cruzada —"qué falta y qué se pierde"— es agregación de este documento, no una frase de ningún proyecto | **mío** |

## 3. La tabla que se usa

Derivada de §2, sin hechos nuevos (`mío`); la columna 2 es la que cierra la discusión.

| Plataforma | ¿Necesito la consola? | Fuente del archivo | Jugable sin consola |
|---|---|---|---|
| **PS3** | **No** | vendor (Sony publica el firmware) | **Sí** — el límite es la GPU, no el archivo |
| **GameCube** | **No** | ningún archivo | **Sí** |
| **Wii** | **No** | ningún archivo (clave compilada) | **Sí** |
| **NES / SNES** | **No** | ningún archivo (el lockout se simula) | **Sí** |
| **GB / GBC** | **No** | ningún archivo | **Sí** |
| **GBA** | **No** | ningún archivo | **Sí** |
| **PSP** | **No** | ningún archivo (HLE completo) | **Sí** |
| **NDS / DSi** | **No** | FreeBIOS; el firmware real sólo para el menú | **Sí** |
| **N64** | **No** | ningún archivo | **Sí** |
| **3DS** | **No** | *keyblob* compilado | **Sí**, con contenido sin cifrar |
| **Wii U** | **No** | claves sólo si el contenedor está cifrado | **Sí**, con WUA descifrado |
| **PS1** | **Sí** | BIOS de PS1 | No |
| **PS2** | **Sí** | BIOS de PS2 | No |
| **Xbox (2001)** | **Sí** | MCPX boot ROM + flash BIOS | No |
| **PS4** | **Sí** | 34 módulos de firmware | No |
| **Switch 1** | **Sí** | claves + firmware | No |
| **Switch 2** | **Sí** | claves + firmware | No (además: sin emulador maduro) |

**PS3, GameCube, Wii, PSP, NDS, N64 y 3DS dicen no.** Esa es la línea, y no es una opinión sobre emulación: es lo que cada proyecto pide en su propio README.

## 4. Las tres excepciones donde la consola es la única ruta

Son las únicas tres del catálogo, y cada una lo es por una razón distinta:

| Caso | Qué exige | Qué dice el proyecto |
|---|---|---|
| **Switch 1** | `prod.keys` **y** firmware | No hay proyecto estable que citar: Ryujinx murió (2024-10), Ryubing está en mantenimiento desde 2026-02 y los forks viven bajo oleadas de DMCA (`docs/research/videogames-lane.md` §2) `[?]` |
| **Switch 2** | lo mismo, más un emulador que no existe | Nada que citar: **no hay emulador maduro**. Es un hueco declarado, no un requisito documentado `[?]` |
| **PS4** | 34 módulos de firmware, derivados de consola | shadPS4 declara que **no puede descifrar** los PUP de Sony; sin módulos propios, no arranca (`docs/research/videogames-lane.md` §4) |

La diferencia con PS3 es la que importa y la que se pierde siempre: **Sony publica el firmware de PS3** e **instala sin consola**; el de PS4 hay que extraerlo de la máquina, y el proyecto lo dice explícitamente. Misma marca, misma generación contigua, requisito opuesto.

## 5. Qué significa para el plan del operador

Tres consecuencias, atadas al hardware que ya está en la casa:

- **Tu PS2 es el único hardware de origen que destraba algo, y destraba PS2.** PCSX2 es el mejor caso del host —tier "cómodo" en `docs/research/games-hardware-viability.md` §2— y también una de las dos plataformas cuyo archivo de arranque es de consola. Es la coincidencia más favorable de todo el mapa: la consola que tenés es la que hace falta.
- **Todo lo demás que el plan de biblioteca nombra no necesita nada de tu casa.** PS3, GameCube, Wii, PSP, NDS, N64, 3DS y Wii U corren sin consola; cuando no corren, el bloqueo es GPU y no hardware de origen (`docs/research/games-hardware-viability.md` §1 y §5). Decir "necesito la PS3" es un error de diagnóstico que cuesta una compra.
- **PS1 es la excepción incómoda:** también es tier cómodo y también exige BIOS de consola, así que cae del **lado caro** de la tabla de §3 junto a PS2 y no del lado barato (mío: no está en el inventario declarado). Switch 1, Switch 2 y PS4 quedan **fuera de la pata** por la razón de §4 —no por falta de consola—, coherente con "Fuera de scope" de `odd/tasks/arr-stack-games.md`.

## 6. Gaps declarados

- **Ninguna fila se re-ejecutó en esta sesión**: no se arrancó ningún emulador ni se verificó versión por versión. Las afirmaciones son las de los README/FAQ/árbol de cada proyecto, y la única cita con granularidad de archivo verificada es la de Dolphin (`Source/Core/Core/IOS/IOSC.cpp`).
- **OpenPS2BIOS ~74 discos** es conteo comunitario, no cifra del proyecto `[?]`. El 34 de shadPS4 es el número de módulos que lista el proyecto y **deriva con las releases**: re-contar antes de citarlo como presupuesto.
- **Switch 1 y 2** no tienen proyecto citable hoy; se marcan `[?]` en vez de inventar un estado.
- Los recuentos de compatibilidad de shadPS4 son seguimiento comunitario, no publicación del proyecto (`docs/research/videogames-lane.md` §8): la fila de PS4 describe **requisito de arranque**, no catálogo jugable.
- Este documento no entra en `docs/research/INDEX.md` en este slice: el índice es un snapshot con su propia regla de fila y no estaba en la superficie de edición delegada.
