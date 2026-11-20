# Cliente de la pata juegos — motores, frontend y mando en la máquina que juega

Status: Active (`feat/arr-stack-games`, base `forgejo/main@bb5bc2bab`). Spec: `odd/tasks/arr-stack-games.md` T7 (S5).
Es el **manual del operador**: qué se instala en la máquina que renderiza y cómo se mapea. No re-decide dónde corre el cómputo ([arr-stack-games-enveloping.md](arr-stack-games-enveloping.md)), ni qué archivo exige cada motor ([emulator-requirements-audit.md](../research/emulator-requirements-audit.md)), ni qué título llega siquiera a un emulador ([arr-stack-acquisition-classes.md](arr-stack-acquisition-classes.md)). Sin credenciales, sin BIOS ni claves, sin instrucciones de descarga: este documento **nombra** archivos, nunca los produce. Se documenta, no se empaqueta: no hay artefacto reconciliable acá (T7).

## 1. El corte, en una línea

**El cluster posee el catálogo y el selector; esta máquina posee el renderer y el display.**

Eso es herencia, no argumento: el porqué está en [arr-stack-games-enveloping.md](arr-stack-games-enveloping.md) (RomM y `media/games` adentro, cores/frontend/Sunshine afuera, con la razón técnica por componente y el caso opuesto discutido en serio). Acá sólo se opera la consecuencia: si un componente nuevo pide **display, audio o evdev**, vive en este documento; si sirve **bytes o metadata por red**, no aparece acá.

## 2. Tabla núcleo — plataforma, motor, archivo, ruta

Raíz del árbol en Linux: `~/ES-DE/ROMs/<sistema>/` (ES-DE Home es configurable; los nombres de sistema de abajo son los de `es_systems.xml`, no una convención nuestra). Cada motor se instala como build nativa del sistema y ES-DE lo localiza por su ruta de sistema; los standalone (DuckStation, PCSX2, Dolphin, PPSSPP) van como ejecutable propio, no como core.

| Plataforma | Motor de referencia | ¿Archivo de consola? | Ruta en ES-DE |
|---|---|---|---|
| **PS1** | **DuckStation** standalone | **Sí** — BIOS de PS1, obligatoria, sin fallback HLE | `psx` |
| **PS2** | **PCSX2 2.8** | **Sí** — BIOS de PS2, obligatoria | `ps2` |
| **GameCube** | **Dolphin** | **No** — ningún archivo; el IPL sólo hace falta para el boot menu, no para arrancar un título | `gc` |
| **Wii** | **Dolphin** | **No** — la *common key* está compilada en el árbol | `wii` |
| **N64** | **gopher64** (Vulkan) · **ares** (exactitud) | **No** — nada | `n64` |
| **NES** | **MesenCE** (fork mantenido) · ares | sin fila en el audit — ver §2.1 | `nes` |
| **SNES** | **ares** / bsnes · MesenCE | sin fila en el audit — ver §2.1 | `snes` |
| **GB / GBC** | **SameBoy** · Gambatte | sin fila en el audit — ver §2.1 | `gb` · `gbc` |
| **GBA** | **mGBA** | sin fila en el audit — ver §2.1 | `gba` |
| **PSP** | **PPSSPP** | **No** — HLE completo, sin BIOS | `psp` |
| **NDS / DSi** | **melonDS 1.1** | **No** para jugar (FreeBIOS en el árbol); el firmware real sólo habilita el menú y el modo DSi | `nds` |
| **PS3** | **RPCS3** | **No** — el firmware lo publica el fabricante e instala sin consola | `ps3` |
| **Switch 1** | Eden | **Sí** — claves derivadas de consola **y** firmware ⇒ **fuera de alcance de este operador** | `switch` |
| **PS4** | shadPS4 | **Sí** — 34 módulos de firmware derivados de consola ⇒ **fuera de alcance** | `ps4` |

**La columna 3 no se re-deriva acá: es la de [emulator-requirements-audit.md](../research/emulator-requirements-audit.md) §2 y §3.** Su línea es la que ordena la instalación: **PS1 y PS2 son las dos únicas plataformas del tier cómodo que exigen un archivo de consola** (el audit marca una tercera, Xbox con MCPX + flash BIOS, fuera de este manual); PS3, GameCube, Wii, PSP, NDS, N64 y 3DS no exigen nada, y Wii U sólo pide claves **si el contenedor viene cifrado** — un WUA ya descifrado no pide ninguna. Un archivo de consola lo aporta el operador por su cuenta y este repo no lo provee, no lo transporta y no documenta su obtención — cuando falta, el síntoma es "no arranca", no un error de configuración.

### 2.1 Gap declarado: NES, SNES, GB/GBC y GBA

Esas cuatro plataformas **no tienen fila en el audit** (T2 cubrió PS1, PS2, PS3, PS4, GameCube, Wii, Wii U, Switch, N64, NDS, 3DS, PSP y Xbox). Tampoco figuran en su lista de plataformas que exigen consola (§3), pero **esta tabla no convierte esa ausencia en un hecho verificado**: se marcan como hueco del audit, no como "no hace falta nada". El motor sí está decidido (`docs/research/videogames-lane.md` §2) y es lo único que este documento necesita para la puesta a punto.

### 2.2 Lo que la tabla no dice

- **PS3 corre y no se juega entero**: RPCS3 no pide consola, pero el techo acá es la GPU, no el firmware — menús y títulos 2D sí, el catálogo pesado no (`docs/research/games-hardware-viability.md` §4).
- **PS4 es un proyecto, no una plataforma**: 34 módulos más un emulador en estado experimental. Queda fuera por la razón del audit (§4), no por falta de consola, y coincide con "Fuera de scope" de `odd/tasks/arr-stack-games.md`.
- **Switch 1 queda fuera** por lo mismo: claves de consola y, además, **sin proyecto estable que citar** — el audit declara ese hueco en vez de inventar un estado. Eden se nombra como referencia y **no** como plan.

## 3. Frontend: ES-DE, no RetroArch como biblioteca

**El frontend es [ES-DE](https://es-de.org/), y RetroArch no puede serlo como biblioteca universal: DuckStation se relicenció CC-BY-NC-ND y prohíbe el empaquetado, así que el mejor motor de PS1 no puede existir como core de RetroArch** (`docs/research/videogames-lane.md` §1 y §3). Un plan "todo por RetroArch" ya perdió PS1 antes de empezar, y con eso el argumento del frontend único desaparece.

Qué **sí** posee ES-DE: el lanzamiento, el mapeo de input por sistema, la presentación de la lista y el tema. Qué **no** posee: el catálogo y la metadata (eso es RomM, capas 3+5), los motores (capa 1, uno por plataforma) y el plano de saves (RomM por API). Su scraper queda **apagado**: encenderlo duplica la dueñidad de P0+P1 que el repo ya asignó a RomM (`docs/guides/arr-stack-standards.md` L3c).

## 4. El mando

**El DualShock 4 es el mando mejor soportado del ecosistema de emulación**: RetroArch trae autoconfig de primera clase para su VID (`1356`); Dolphin, PCSX2, PPSSPP, DuckStation, RPCS3, Cemu y shadPS4 lo mapean vía SDL2/hidapi; MAME lo toma por SDL; ES-DE lo soporta. Agarre, touchpad y gyro usables como motion. Es el único periférico de la pata donde la latencia se siente, así que la elección no es cosmética.

**No existe un DualShock 4 USB-C.** v1 es `CUH-ZCT1` y v2 es `CUH-ZCT2` (2016): **ambos micro-USB**. Cualquier unidad que se anuncie como "DS4 USB-C" es un clon o es un DualSense. El v2 agrega modo USB de comunicación y lightbar por el touchpad, y por eso es el que interesa.

Marcas de falsificación que se verifican antes de pagar:

- **Peso**: ~210 g el genuino; los falsos pesan 30–40 g menos.
- **Tornillos**: PH00 en el genuino; PH1 en los clones.
- **Serigrafía**: `SHARE`/`OPTIONS` desalineados o de fuente corrida en el clon.
- **Sticker**: strings que no corresponden al modelo declarado.
- **Batería**: unidades de 2013–2019 en el mercado usado llegan con la celda al final de su vida.

**Recomendación honesta:** un **ZCT2 genuino sólo si la unidad se puede inspeccionar** (pesarla, mirar sticker y tornillos) antes de pagar. Si no se puede, saltearlo y poner la plata en un **8BitDo Pro 2 nuevo** o un **DualSense**: misma cobertura SDL/XInput, sticks nuevos y sin lotería de falsificación. El "precio barato" del usado es exactamente donde vive el clon.

Quirks que se sienten y hay que tener escritos:

- **RetroArch tiene dos drivers compitiendo**, `udev` y `hid`. `hid` habilita gyro/acelerómetro, pero un dispositivo **no puede ser gamepad y mouse a la vez**: **touchpad-as-mouse es una limitación conocida**, no un bug de configuración. SDL2 además oculta touchpad-as-pointer.
- **El remapeo es por motor**, no global: el mismo mando se configura una vez en cada engine y en ES-DE.
- **Bluetooth funciona, USB es el camino seguro de latencia** (la diferencia BT es de pocos a decenas de ms), y el v2 soporta el modo USB correcto.

## 5. Streaming opcional: Sunshine en el host, Moonlight en la TV o el teléfono

**Es opcional y no cambia el techo del renderer**: Moonlight entrega los fps que el host produce, no los crea (`docs/research/games-hardware-viability.md` §4). Lo que compra es ergonomía a costo cero: la TV o el teléfono como destino, sin escritorio, a distancia suficiente para que 720p escalado se lea aceptable.

Lo que necesita y lo que no entrega:

- **Encode por hardware.** Este host es Cezanne, **VCN 2.x**: H.264 y **HEVC Main 8-bit**. No hay **AV1** y no hay HEVC Main10, así que **no hay HDR** y no hay codec moderno para comprar latencia.
- **Verificación previa, antes de construir nada:** `vainfo --display drm --device /dev/dri/renderD128 | rg EncSlice`. Si sólo aparece `EntrypointVLD`, hay decode y **no** encode: el plan de streaming no existe. (No corrida en este host: el soporte de VCN 2.x está afirmado por arquitectura, no medido — es la primera verificación si esto entra en alcance.)
- **Presupuesto de latencia**, LAN cableada a 1080p60: encode VCN 3–8 ms + red 1–2 ms + decode del cliente 5–15 ms ≈ **20–40 ms punta a punta**, contra el objetivo de **<16 ms** de Moonlight. Sirve para third-person y estrategia; marginal para fighting y rhythm; inútil para FPS competitivo.
- **La trampa del dispositivo equivocado.** El issue **#1660** de Sunshine es un **5600G** —APU, igual que este host— donde `/dev/dri/card0` no existía para la APU y VAAPI hacía coredump al reconectar. En un host APU el nodo de encode deja de ser el que uno asume, así que **el dispositivo de encode se fija antes de construir el lado Sunshine**, no después. Y mientras el encoder sea el iGPU, **Sunshine comparte silicio con el renderer**: eso no es orquestación, es un techo físico.
- **Qué cambia una dGPU:** saca el encode del silicio que renderiza (NVENC o AMF en vez de VCN) y, en las partes nuevas, agrega AV1 — menos bitrate para la misma latencia. **No** cambia el techo de render: para eso hace falta la GPU de `docs/research/gpu-16gb-pilot.md`, que está fuera de horizonte.

## 5bis. Guardado: requisito arquitectónico, no consejo

**La regla, sin matices: si no se puede guardar la partida, el juego no se abre.** Un título largo sin guardado persistente no es una sesión, es una pérdida diferida. Y no hay categoría exenta: incluso un deportivo necesitas guardar la carrera.

Esto convierte al guardado en el **único dato de la pata que es verdaderamente irreemplazable** — la clase `irreplaceable` de ADR-129. Un ROM se re-verifica por hash, un juego de PC se re-baja; una partida de 60 horas no vuelve.

### El problema, por bloque

| Bloque | Dónde vive el guardado | Qué lo destruye |
|---|---|---|
| **PC / Proton** | en el *prefix* de compatibilidad (`compatdata/<appid>/pfx/...`), **fuera** del directorio del juego | limpiar el prefix para liberar espacio — que es exactamente lo que hace la rotación si se hace a mano. Un cambio mayor de versión de Proton también puede resetearlo |
| **Emuladores** | tarjetas de memoria y save-states en el directorio de configuración del emulador | borrar `~/.config/<emu>` o reinstalar el emulador |

La rotación por sí sola **no** preserva nada: desinstalar deja el prefix, pero nada garantiza que siga ahí cuando vuelvas.

### La arquitectura, en tres piezas

1. **Los guardados no viven donde vive el juego.** Se separan del directorio de instalación por diseño, no por costumbre. Si el guardado está adentro de lo que se borra, está mal puesto.
2. **Un sincronizador con inventario, no un `cp`.** Para PC: **Ludusavi** — mantiene un manifiesto curado de miles de títulos, sabe dónde guarda cada uno y hace backup/restore por juego. Para emuladores: sincronización de guardados de **RomM** (WebDAV), con las tarjetas y save-states apuntando al PVC del cluster.
3. **Un destino que sobrevive al cliente.** Los guardados van a la lane `athanor-vault` (offsite, inmutable, estricta) — nunca a `athanor-media`, que es la clase re-descargable.

### La compuerta

Antes de liberar espacio por un título, el paso es **verificar que existe el backup y que restaura**, no confiar en que el prefix sigue ahí. **Sin guardado verificado no se borra.** Si el backup falla, el juego se queda y se libera espacio en otro lado. Lo mismo vale para admitir el título: **sin restauración verificada no se admite ningún título ni se libera espacio**, porque BIOS, tarjetas, save-states y prefixes son `irreplaceable` y no son media re-descargable. El contrato ejecutable y su prueba sintética están en [games-save-restore-procedure.md](games-save-restore-procedure.md).

### Dos consecuencias operativas

- **Provisionar el guardado antes del primer título largo**, no después. Es precondición de entrada, no tarea de mantenimiento.
- **El guardado tiene su propio presupuesto de espacio**: los save-states de emulador pesan cientos de MB acumulados, y los prefixes de PC pesan 1-3 GB cada uno. Rotar sin contar eso llena el disco con los restos de los juegos que ya borraste.

## 5ter. Contrato de restauración verificable (T3, S4-S6)

La compuerta de §5bis ya tiene dato y procedimiento: [games-save-restore-procedure.md](games-save-restore-procedure.md). Las fuentes se declaran en `config/arr-stack/saves/save-sources.toml` —DuckStation, PCSX2, Dolphin y `compatdata/<appid>/pfx/` de PC— con destino `athanor-vault`; `athanor-media` y `media/games` se rechazan antes de cualquier write. Es la forma ejecutable de la clase `irreplaceable` y de la pregunta de admisión: sin este `PASS`, no se admite título ni se libera espacio.

Comandos exactos:

```bash
FIXTURE="$(mktemp -d)"
bash scripts/verify-save-restore.sh --config config/arr-stack/saves/save-sources.toml --fixture-root "$FIXTURE"
bash tests/scripts/test_verify_save_restore.sh
bash scripts/check-doc-links.sh docs/guides/arr-stack-games-client.md docs/guides/games-save-restore-procedure.md
```

Observación: el verifier cierra con `PASS: 4/4 sources, 12/12 files byte-identical after synthetic mutation; no title admitted, no space released` y la prueba con `RESULT: 0 failed, 22 passed`.

### Evidencia real pendiente

BIOS real, tarjeta de memoria y save-state reales, prefix `compatdata/<appid>/pfx/...` real de PC y arranque real de un título por familia **siguen pendientes**. El fixture es sintético (`fixture-title`, `appid` `000000`): no hay cluster, WebDAV, Ludusavi ni escritura en `athanor-vault` involucrados. La biblioteca nunca lee el vault; RomM sincroniza por API hacia `/config`, nunca hacia `media/games`.

## 6. Los dos pasos, dichos sin rodeos

**RomM muestra el catálogo y la metadata; el lanzamiento pasa acá.** Se elige el título en RomM (web, OIDC, desde cualquier dispositivo) y se abre en ES-DE o en el motor suelto de esta máquina. **No hay botón de "play" cross-machine, y eso es un costo deliberado del corte**, no una funcionalidad pendiente: un play en el navegador es exactamente lo que se compra con la aceleración y se paga con el render por software ([arr-stack-games-enveloping.md](arr-stack-games-enveloping.md) §La consecuencia de UX).

Consecuencia operativa que sí hay que tener presente: **el plano de saves cruza el corte**. El save-state y la tarjeta de memoria los escribe el motor en esta máquina; RomM es el destino de sincronización y entra por su **API** hacia `/config` — nunca hacia `media/games`, que sigue siendo RO para RomM y propiedad exclusiva del gestor DAT. BIOS y firmware siguen el mismo camino, por la misma razón: son infraestructura de emulación, no media.

## 7. Lo que el operador NO necesita

Esta es la sección que evita gastar plata. Nada de lo de abajo está en el camino crítico de la pata:

- **Ni miniPC de gaming.** El renderer corre en el host que ya existe, y el catálogo en el cluster. Lo único que una caja extra aportaría es *decode*, y para eso alcanza la TV o el teléfono con Moonlight.
- **Ni eGPU.** El cuello medido es **ancho de banda de memoria** (42,7 GB/s reales contra 176 de una PS4 base: 24 %), y las opciones evaluadas son cinco tarjetas PCIe (`docs/research/gpu-16gb-pilot.md` §2). Una eGPU no está en esa lista ni tiene medición que la respalde.
- **Ni SO de gaming dedicado.** Batocera y Lakka son *appliance OS*: quieren la máquina entera y su propio `/userdata`, no se reconcilian, y su scraper duplica la metadata de RomM (`docs/guides/arr-stack-standards.md` L3c). Instalar uno convierte el host en otra cosa.
- **Ni una segunda máquina.** El corte ya está hecho: catálogo adentro, renderer afuera, y esta máquina es la de afuera. Comprar otra para emular repite el hardware que la APU ya cubre en el tier cómodo (PS1, N64, PSP, NDS, PS2, GameCube/Wii).
- **Ni HDR en el streaming.** VCN 2.x no lo tiene; perseguirlo es comprar un problema de codec, no de hardware de juego.

## Referencias

- [arr-stack-games-enveloping.md](arr-stack-games-enveloping.md) — la regla del corte, por componente, con el caso opuesto argumentado (SSOT de dónde corre cada cosa).
- [emulator-requirements-audit.md](../research/emulator-requirements-audit.md) — qué archivo exige cada motor y si es de consola (SSOT de la columna 3).
- [arr-stack-acquisition-classes.md](arr-stack-acquisition-classes.md) — qué título llega a un emulador siquiera: PC primero, emulación como fallback del residual.
- `docs/research/videogames-lane.md` §1–§3 y §6 — capas 1–5, elección de motor por plataforma, restricción de licencia de DuckStation, cobertura de mando.
- `docs/research/games-hardware-viability.md` §4 — encode VCN, presupuesto de latencia, issue #1660 de Sunshine.
- `docs/research/gpu-16gb-pilot.md` — el único hardware que cambiaría esta decisión, y su ROI.
- `docs/guides/arr-stack-standards.md` L3c y `docs/guides/arr-stack-topology.md` — capas de la pata y dueñidad del filesystem.
