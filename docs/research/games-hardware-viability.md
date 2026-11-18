# Viabilidad hardware ↔ juegos — el host actual

Status: Research (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Spec: `odd/tasks/arr-stack-videogames.md` S7.
Responde la pregunta nombrada —"qué tan viable es jugar Red Dead Redemption 2 de PS4 con mi hardware"— y de ahí generaliza. La GPU futura se evalúa en `docs/research/gpu-16gb-pilot.md`. La compra no está hecha: este documento describe el host de hoy.

## 1. El número que decide todo

El host no está limitado por CPU ni por RAM. Está limitado por **ancho de banda de memoria**, y por un factor que conviene tener a mano:

| | Ryzen 5 5600GT · Vega 7 | PS4 base | Ratio |
|---|---|---|---|
| FP32 | ~1,70 TFLOPS (448 SP, 7 CU, 1900 MHz) | 1,84 TFLOPS | **93 %** |
| Ancho de banda | **42,7 GB/s** reales (DDR4 a **2667 MT/s** medidos; 51,2 GB/s sólo con A-XMP activo) | **176 GB/s** (GDDR5) | **24 %** |
| Memoria | compartida con el sistema | 8 GB dedicados | — |

**La iGPU tiene el 93 % del cómputo de una PS4 y el 24 % de su ancho de banda: un déficit de 4,1×.** Ese solo cociente explica casi todos los resultados de abajo, y explica por qué el número de TFLOPS es una mentira útil: en GPUs de memoria compartida el techo lo pone la memoria, no los shaders. Como corroboración del orden de magnitud, un análisis de roofline de la 780M (12 CU, 73 GB/s con DDR5-5600) encontró que esa GPU puede procesar píxeles 4× más rápido de lo que la memoria se los puede entregar. Esta Vega tiene **30 % menos ancho de banda** que esa parte ya famélica.

### Tres verificaciones que hay que hacer antes de creer cualquier número

1. **¿Dual channel de verdad?** Si hay un solo módulo poblado, el pico se cae a 25,6 GB/s y **todos** los números de este documento se reducen a la mitad. `sudo dmidecode -t 17 | rg -i 'size|locator|speed'` debe mostrar dos módulos.
2. **La iGPU tiene RAM secuestrada.** Los 27 GiB usables sobre 32 GB instalados no son sólo firmware: hay un carve-out UMA de 2–4 GB. Es una asignación invisible que ninguna doc del repo declaraba (ver §7).
3. **A-XMP está apagado y eso pesa más que cualquier ajuste de juego.** Medido con `dmidecode -t memory`: **Configured Memory Speed: 2667 MT/s** en los dos módulos, no 3200. La iGPU trabaja a 42,7 GB/s, no a 51,2 — **17 % por debajo de lo estimado**, en el único eje que limita todo. `docs/guides/hardware-inventory.md:58` ya lo tenía registrado y este documento no lo cruzó. Activar A-XMP Profile 1 devuelve +20 % de ancho de banda; es la acción de mayor retorno y menor costo de toda la pata. Validar con `memtest86+` antes de confiárselo a un nodo de Kubernetes: un perfil inestable no crashea, corrompe.
4. **El carve-out se puede bajar.** De 4 GB a 2 GB en BIOS es gratis y devuelve memoria al sistema; en un host que corre Kubernetes además de juegos, eso importa.

## 2. Techo por plataforma

Sobre mediciones comunitarias (369 pruebas, 128 juegos, Windows 11, carve-out 4 GB, sin upscaling) más el requisito propio de cada motor. Es medición de un operador, no de laboratorio: sirve para ordenar, no para prometer.

| Tier | Plataformas / títulos |
|---|---|
| **Cómodo** | PS1, N64, Saturn, Dreamcast, PSP, NDS, **PS2 (PCSX2)**, GameCube y Wii (Dolphin), **Wii U (Cemu)**, la mayoría de Switch, y la mitad fácil de PS3. PC nativo 2010–2020 a 720p bajo |
| **Marginal** (30–48 fps a 720p bajo, necesita FSR y paciencia) | Elden Ring, Cyberpunk, God of War 2018, Days Gone, Spider-Man, RE4 2023, **RDR2 (37 fps)**, Witcher 3 |
| **No jugable** | TLOU Part I, Hogwarts Legacy, Darktide, Returnal, Diablo IV, y todo AAA de 2023 en adelante |

Dos correcciones al sentido común:

- **Cemu corre** (Wii U), aunque su requisito "real" esté varios escalones arriba. El tier recomendado asume resolución nativa y títulos pesados.
- **El 48 fps de Witcher 3 está medido antes del parche next-gen 4.0.** Con el remake, presupuestar 25–35 fps a 720p bajo con FSR. Toda cifra vieja de este título está inflada.

## 3. Los cuatro títulos nombrados, uno por uno

| Título | Vía correcta | Veredicto en este host |
|---|---|---|
| **Red Dead Redemption 2** | **PC nativo** | **37 fps promedio a 720p bajo** (medido), jugable con FSR. A 1080p nativo cae a ~20–24 (inferencia por ratio de píxeles, no medido). |
| **Red Dead Redemption (1)** | **PC nativo** (port de 2024-10-29) | Cómodo a 1080p: el mínimo oficial es GTX 960 / R7 360, muy por debajo de Vega 7. **No tocar RPCS3 ni Xenia para esto.** |
| **The Witcher 3** | **PC nativo** | Borderline: 25–35 fps a 720p bajo con FSR (inferencia post-4.0). La pregunta no es de emulación. |
| **God of War (2018)** | **PC nativo** (2022) | 34 fps a 720p bajo. Jugable, no agradable. Ragnarök es más pesado. |
| **Bloodborne** | **PS4** — no hay versión PC. Tres rutas desde oct-2026: port nativo `bbport` 0.7 (28-oct-2026, Linux+Windows), recompilación estática `bloodborne-recomp` 0.10.1 (10-nov-2026) y shadPS4 | La emulación **dejó de ser la única ruta** en octubre de 2026. Sigue sin haber versión de PC oficial, y las tres rutas exigen un `eboot.bin` propio (CUSA03173 1.09): no distribuyen assets. Reportes comunitarios: 50–60 fps en zonas iniciales con **todo** el stack de parches y mods sobre una Vega 7 (jul 2025), contra **360p@30** en un 5600GT Vega 7 single-channel (oct 2026). Traducción: corre **si** aceptás resolución por debajo de 720p y stutter de travesía. Es el título mejor optimizado del catálogo de shadPS4. |

### La respuesta literal a la pregunta

**"¿Qué tan viable es jugar RDR2 de PS4 con mi hardware?" → Cero, y no por tu hardware.** El issue #920 de shadPS4 está **abierto** y etiquetado `status-menus`: 0.9.0 abortaba con floating point exception, 0.10.0 llegaba a menús con rendering roto y crasheaba al entrar a gameplay (`image.cpp:210`), y 0.15.0 crashea en la pantalla de carga con `Unimplemented PM4 type 0`. Una RTX 4090 no arregla una instrucción de GPU que no está implementada. **La puerta de PS4 para RDR2 está cerrada en el código del emulador.**

La respuesta útil es la otra: **RDR2 es jugable en este host, por la versión de PC, a 720p bajo.** Y como efecto secundario, de los cuatro títulos de PS4 que el pedido nombra, **tres tienen versión nativa de PC**. PS4 queda reducido a un caso (Bloodborne), no a una plataforma.

### PS5 — el estado real (2026-11-18)

**No existe emulador de PS5 que corra un AAA comercial.** Existen proyectos reales, en alpha, que arrancan un puñado de títulos y algunos indie a 60 fps — y ninguno sirve de plan de biblioteca.

- Proyectos serios: **KytyPS5**, **AnyPS5**, **SharpEmu** (GPL-2.0), más Prosperity/PS5PCEM. Todos "experimentales, ninguno corre juegos de PS5 en general" (latence.app, 2026-11-05).
- **SharpEmu**: ~40 informes "Playable", casi todos 2D/indie (Hades, Hades II, Dead Cells, Silksong, Blasphemous 2), medidos mayormente en **Ryzen 7 5800X3D + RTX 4070 Super**. Ars Technica 2026-10-01 reporta 10 juegos probados, seis "fully playable at 60 fps" (Tetris Forever, Astro Bot, Demon's Souls).
- **God of War Ragnarök, TLOU Part I/II y Spider-Man 2 no bootean.** Gran Turismo 7 da ~22 fps a 4K en una **RTX 5090** con un fork dedicado.
- **AnyPS5** lleva **10.126 de 37.932 funciones de sistema (27 %)** al 2026-11-05. Llegó al 100 % de las 1.166 instrucciones de shader RDNA1/2 y aun así: *"playing all PS5 games natively on PC is still far off"* (Tom's Hardware, 2026-10-10).
- **shadPS4 es PS4-only** por su propio README; RPCSX (PS4+PS5) "run test samples and play in-game with a handful of titles".

**Jailbreak ≠ emulación — el error que hay que desarmar.** El jailbreak es real pero acotado: Kstuff Lite 1.11 cubre firmware **1.00–13.60** (2026-09-20) y el soporte **FPKG nativo público llega hasta 11.60** (2026-11-15). Un FPKG se instala **en la consola jaqueada** con el Package Installer; no es un formato que un emulador de PC ejecute. Los emuladores exigen **dump desencriptado propio**, y "for most players, none of this is usable today". Sony publicó firmware 26.07-14.23.00 el 2026-11-17.

**El obstáculo no es la CPU** (el CPU de PS5 es Zen 2 x86-64, corre nativo) ni la GPU del host: falta traducir el command stream **AGC/PM4** y recompilar **shaders RDNA2 a SPIR-V/Vulkan**, más el 73 % de la superficie de sistema que no está implementada. En Vega (GCN5) habría que emular además rasgos RDNA2 por software. **Veredicto para este host: cero, y no por el hardware.** Panorama de proyectos, trackers y fuentes citables: `docs/research/ps5-emulation-landscape.md`.

### Bloodborne en Vega — las mediciones que sí existen

shadPS4 **sí arranca** en Vega 7: CPU cumple x86-64-v3 (Zen 3), Vega obtiene **Vulkan 1.3/1.4 vía Mesa RADV**, y el VRAM no es límite por ser UMA — el límite es ancho de banda (~51 GB/s).

- 5600G + Vega 7, 16 GB, shadPS4 0.5.1 WIP con todo el stack de parches: **50–60 fps** en zonas iniciales y Cleric Beast — **resolución no declarada** (r/BloodbornePC, 2025-07-06).
- 5600GT + Vega 7, 16 GB **single-channel**: **360p @ 30 fps** (r/shadps4, 2026-10-04).
- La brecha se explica por **single vs dual channel**: con dual-channel (~51 GB/s) este host cae más cerca del caso bueno.
- Compatibilidad: el repo oficial `shadps4-compatibility` es SSOT; los snapshots de terceros discrepan (**28 % playable** en playableyet vs 109 títulos en otro tracker) y **cada "playable" se midió en GPU dedicada**, mayoría RTX 30/40.

## 4. Streaming: cambia el destino, no el techo

Sunshine/Moonlight en este host es viable y gratis, pero hay que saber qué entrega. Cezanne trae **VCN 2.x**: H.264 y **HEVC Main 8-bit** de encode. **No hay AV1 y no hay HEVC Main10**, así que **no hay HDR**, y no hay AV1 para comprar latencia. Verificar antes de construir nada:

```
vainfo --display drm --device /dev/dri/renderD128 | rg EncSlice
```

Si sólo aparece `EntrypointVLD`, es decode y no encode: el plan de streaming no existe.

Presupuesto de latencia en LAN cableada a 1080p60: encode VCN 3–8 ms + red 1–2 ms + decode del cliente 5–15 ms ≈ **20–40 ms punta a punta**, contra el objetivo de <16 ms de Moonlight. Sirve para third-person y estrategia; marginal para fighting y rhythm; inútil para FPS competitivo.

**Una trampa documentada que es exactamente la forma de este host:** el issue #1660 de Sunshine es un 5600G **con dGPU** donde `/dev/dri/card0` no existía para la APU y VAAPI hacía coredump al reconectar. Al agregar una GPU dedicada, hay que fijar el dispositivo de encode (o dejar que NVENC/AMF encodee) **antes** de comprarla.

**¿Cambia la conclusión? No.** Moonlight entrega los 37 fps de RDR2 a la TV; no los crea. Lo que sí compra es ergonomía a costo cero: la TV o el teléfono como destino, sin escritorio, y a suficiente distancia como para que 720p escalado se lea aceptable. Eso es real y no cuesta plata.

## 5. Veredicto del host de hoy

Es una **máquina competente de retro y de PS2-a-Wii U, y una máquina de PC gaming a 720p bajo**, con exactamente un título de PS4 (Bloodborne, parcheado, por debajo de 720p) y **ningún camino** a RDR2 vía PS4. No hace AAA a 1080p nativo, no hace streaming HDR, y no sostiene un modelo de 24B sin offload parcial a CPU.

**El cambio más barato que más destraba no es la GPU.** Son las dos cosas gratis de §1: confirmar dual channel y bajar el carve-out UMA de 4 GB a 2 GB. Todo acá está limitado por ancho de banda, y hay 3,4× de diferencia contra una PS4 base.

## 6. Qué desbloquea una GPU dedicada

Una RX 6600-clase es lo que hace RDR2 a 1080p alto/60 y lo que vuelve a RPCS3 de "menús" a "catálogo". La comparación de las 16 GB nuevas está en `docs/research/gpu-16gb-pilot.md`.

## 7. Drift de documentación detectado (defecto, no cosmética)

`docs/conventions/hardware-limits.md:14` declara:

> **GPU** | Ninguna (procesamiento exclusivamente CPU)

Es **falso**. Hay una Radeon Vega 7 (Cezanne) que además retiene 2–4 GB de la RAM que ese mismo documento cuenta como disponible para workloads. Consecuencia: cada cálculo de `resources.requests` del repo hereda una asignación de varios GB que la doc niega que exista. Corregido en el mismo slice que este documento; el cambio es factual (nombrar la GPU y el carve-out), no cambia las reservas declaradas.

También menor: el documento dice boost 4,4 GHz; el CPU reporta 4,67 GHz de máximo. La reserva conservadora sigue siendo válida — no se toca.

## 8. Gaps declarados

- **Todas las cifras de este documento que dependen del ancho de banda fueron calculadas con 51,2 GB/s y el host corre a 42,7 GB/s.** El orden de los tiers y las conclusiones cualitativas se sostienen (el déficit es mayor, no menor), pero los fps extrapolados están 17 % optimistas. Corregir al activar A-XMP.

- Las cifras por juego son mediciones comunitarias de un operador, no benchmarks de laboratorio. Sirven para ordenar tiers, no para prometer fps.
- `vainfo` no se corrió en este host: el soporte de encode HEVC de VCN 2.x está afirmado por la arquitectura, no medido acá. Es la primera verificación a hacer si el streaming entra en alcance.
- A 1080p nativo los números son inferencia por ratio de píxeles respecto de 720p, marcados como tales.
- El conteo de compatibilidad de shadPS4 es seguimiento comunitario; el proyecto no publica cifras.
