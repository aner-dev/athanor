# Stutter de shaders — PSO inmutable, cachés y palancas por capa

Status: Research (`feat/arr-stack-videogames`). Spec: extensión de S5 (input/reproducción) y S10 (docs).
Hermana de `games-hardware-viability.md` (techo del host) y `videogames-lane.md` (motores por plataforma). El veredicto de qué corre en este host no se re-decide acá; este documento explica **por qué un emulador que corre bien igual se congela**, y qué palanca mueve cada capa. Sin MATERIAL secreto.

## 1. Por qué existe el stutter de shaders

En **D3D11 y OpenGL** el driver recibe el shader por separado y ensambla el estado en el draw call. Eso le deja margen para reutilizar y parchear: el programa ya compilado se reusa aunque cambien blend, depth o el formato de render target, y el costo de una combinación nueva es marginal.

En **Vulkan y D3D12 el PSO (pipeline state object) es inmutable**: shaders + estado de rasterizado, depth y blend se compilan **juntos**, como un objeto único. El emulador descubre la combinación exacta recién en el momento del draw — el juego corriendo define el estado —, así que el primer uso de cada combinación paga traducción a SPIR-V más compilación del driver **en el hilo de render**. Ese es el freeze de decenas a cientos de milisegundos: no es un tirón de GPU, es CPU compilando mientras nadie dibuja.

Dolphin lo dice literal en su explicación de ubershaders: la única opción es "delay the CPU thread while the GPU thread and the video driver perform the compilation". Y precompilar todo es geométricamente imposible: el TEV del GameCube/Wii tiene del orden de **5,64×10^511** configuraciones posibles. No hay tabla que se precocine; hay que elegir qué se prioriza.

`VK_EXT_graphics_pipeline_library` (GPL) ataca la raíz, no el síntoma: parte el PSO en subsets compilables durante la carga, de modo que el fast-link del primer uso ensambla piezas en vez de compilar desde cero. El precio es explícito — el fast-link cuesta **hasta ~50 % del rendimiento de dispositivo** frente al pipeline totalmente optimizado. GPL compra latencia predecible pagando techo.

## 2. Palancas reales por capa

Cada capa tiene su propia caché y su propio interruptor. Mover la capa equivocada no mueve el número.

| Capa | Palanca | Qué hace | Costo / aviso |
|---|---|---|---|
| **Mesa / RADV** | `~/.cache/mesa_shader_cache` | Caché de shaders en disco, clave por driver+app | Si no crece, nada más importa |
| | `MESA_SHADER_CACHE_MAX_SIZE` | Techo del directorio; al llenarse, desaloja | Subirlo estabiliza sesiones largas |
| | `MESA_SHADER_CACHE_DISABLE` | Apaga la caché | Sólo para diagnosticar, nunca para jugar |
| | `MESA_SHADER_CACHE_SHOW_STATS` | Reporta hits/misses al salir | La forma barata de probar que acierta |
| | `MESA_DISK_CACHE_DATABASE=1` | Cache en formato DB (single-file por app) | Requisito para leer cachés Fossilize |
| | `MESA_DISK_CACHE_READ_ONLY_FOZ_DBS` | Carga cachés Fossilize pre-hechas como RO | Pre-warm sin quemar la caché escribible |
| **DXVK** | GPL activo por defecto | Fast-link en el primer uso | En `False` empeora: no es un toggle neutral |
| | `DXVK_HUD=compiler` | Muestra compilaciones en curso | `,pipelines` agrega el conteo de PSOs |
| | `DXVK_SHADER_CACHE` / `DXVK_SHADER_CACHE_PATH` | Prende/ubica la caché de estado | El state cache ya no existe desde 2.7 |
| | `dxvk.enableGraphicsPipelineLibrary` | El interruptor real de GPL, vía `dxvk.conf` | No hay variable de entorno con ese nombre (§4) |
| | `dxvk.numCompilerThreads` | Hilos de compilación | Más hilos = menos bloqueo del hilo de render, más CPU robada |
| **vkd3d-proton** | `VKD3D_SHADER_CACHE_PATH`, `vkd3d-proton.cache` | Caché de shaders y de pipelines D3D12 | Vive bajo el prefijo del juego |
| **Dolphin** | Specialized / Hybrid Ubershaders / Exclusive / Skip Drawing | Ubershader elimina el stutter a costa de GPU; Hybrid sólo en los primeros usos | Hybrid + Vulkan en **NVIDIA** sí stutterea: documentado |
| **RPCS3** | async con shader interpreter (PR #18956, merged 2026-06-29) | Dibuja con interpretación mientras compila en background | Evita el freeze; el pop-in es el residuo |
| **PCSX2** | caché GL en disco (PR #5194) | Persiste pipelines entre sesiones | shader linking DX12 sigue en draft (PR #14583) |
| **shadPS4** | `pipelineCacheEnable=true` bajo `[Vulkan]` en `config.toml` (PR #3816) | Caché de pipelines multinivel | **Opt-in**: apagado por defecto |
| **Steam / Fossilize** | `fossilize-replay` | Replay de una captura `.foz` contra el driver | La vía de pre-warm genérica |

**`RADV_PERFTEST` no es palanca de stutter.** Gobierna decisiones de rendimiento del driver, no la política de compilación de pipelines; tocarlo esperando menos freezes es buscar en el cajón equivocado.

## 3. Checklist de diagnóstico (7 pasos)

1. **Medir antes de tocar nada.** `MANGOHUD_CONFIG=arch,fps_metrics=avg,0.001,frametime,gpu_stats,cpu_stats` y `mangohud --log` a CSV. El número que importa es **0.1 %/1 % low**, no el promedio: un promedio de 55 fps con un low de 12 es un juego que se traba.
2. **Dos corridas idénticas.** Si el spike aparece **sólo en la primera** al llegar a un evento visual nuevo (entrar a una zona, girar la cámara hacia algo, abrir un menú), es shader. Si las dos son igual de malas, saltear al paso 5: no es compilación.
3. **Probar que la caché se escribe.** El directorio crece entre corridas; `DXVK_HUD=compiler,pipelines` cuenta PSOs; `MESA_SHADER_CACHE_SHOW_STATS=1` imprime el resumen al cerrar.
4. **Probar que la caché acierta** — no es lo mismo. Hits > 0 en la segunda corrida. Cero hits con el directorio creciendo significa: dir no escribible, driver o versión distintos a los que la generaron, o hash de app id distinto (cambió el ejecutable, el prefijo o la build).
5. **Descartar lo que no es shader.** GPU por debajo del 95 % con un hilo de CPU al 100 % ⇒ CPU-bound. VRAM al límite en GPU dedicada ⇒ thrash de memoria. Frametime cuantizado a 16,7 / 33,3 ms ⇒ vsync o limiter, no compilación.
6. **Una palanca por vez, de lo barato a lo caro.** Setting del emulador → capa de traducción (GPL, caché de vkd3d) → driver (`MESA_SHADER_CACHE_MAX_SIZE`, directorio en SSD) → pre-warm (una pasada por el nivel, `fossilize-replay`).
7. **Verificar por efecto.** Re-medir el mismo tramo y comparar el **0.1 % low** y el spike concreto que se venía midiendo. No borrar cachés entre corridas: borrar es haber vuelto al paso 1 sin saber qué pasó.

## 4. Cuatro mitos

- **"`DXVK_GRAPHICS_PIPELINE_LIBRARY=1`"** no existe. El interruptor es `DXVK_CONFIG="dxvk.enableGraphicsPipelineLibrary = True"` o la línea en `dxvk.conf`. Y ponerlo en `False` no es "desactivar una optimización": empeora.
- **"Bajate un `.dxvk-cache` de internet"** ya no hace nada. El state cache se eliminó en **DXVK 2.7**; su lugar lo ocupa GPL, que no se distribuye como archivo de estado portable entre máquinas.
- **"La compilación asíncrona es gratis."** Se paga con pop-in y geometría faltante en pantalla mientras el shader no existe. Cambia un freeze por un artefacto: es una elección estética, no una optimización.
- **"Con más GPU no stutterea."** El costo es del **compilador, en CPU**. Y en este host hay un techo anterior: en Vega 7/RADV el límite es ancho de banda UMA (~51 GB/s) — ver `games-hardware-viability.md` §1. Una GPU más rápida compila shaders más rápido, pero sigue esperando al compilador.

## 5. PlayStation específico

**shadPS4.** Recompila GCN→SPIR-V con un compilador derivado del de Hades (yuzu), hornea constantes de especialización para no recompilar variantes, y mantiene una caché **multinivel** que está **opt-in** (PR #3816, 2025-11-19). Con el flag apagado se paga recompilación por sesión. Aviso que invierte la intuición: recargar la caché puede **bajar** los FPS (issue #4805) — más trabajo al arrancar no siempre compra un mejor frametime.

**PS5.** El obstáculo es AGC/PM4 más shaders RDNA2. **AnyPS5** declara el **100 % de las formas de shader RDNA2** (1460/1460 al 2026-10-27) y aun así no corre juegos comerciales: cubrir el vocabulario de shaders no es cubrir el command stream ni la superficie de sistema.

**KytyPS5.** Recompilador RDNA2 → IR → SPIR-V en `src/graphics/shader/recompiler`. Su **async shader compile (PR #2119)** bajó el bloqueo del hilo de render de **20,2 s a 1,8 s (−91 %)**. Dos defectos abiertos: SIGSEGV en el warm-up paralelo del shader cache (issue #2069, NVIDIA 580.178.04), y la caché de pipelines que **se invalida y recompila en el primer arranque tras cada update**.

**Fork `chenxiao07` (Demon's Souls).** El launcher ofrece **precompilar shaders**; sin eso la primera sesión carga lento y stutterea. Cada versión del juego (**1.05 / 1.07**) tiene **su propio shader cache** — mezclarlas es corrupción silenciosa. El build del 20-oct sumó **153 shader programs** al precompile, incluidos tres de Shrine of Storms que **congelaban hasta 40 s**.

## 6. Fuentes

- docs.mesa3d.org — `envvars` (caché de shaders RADV, variables `MESA_SHADER_CACHE_*`, `MESA_DISK_CACHE_*`).
- github.com/doitsujin/dxvk — README, `dxvk.conf`, release **v2.7** (eliminación del state cache).
- github.com/HansKristian-Work/vkd3d-proton — `VKD3D_SHADER_CACHE_PATH`, formato `vkd3d-proton.cache`.
- dolphin-emu.org/blog/2017/07/30/ubershaders/ + guía de rendimiento (Specialized / Hybrid / Exclusive / Skip Drawing, aviso Hybrid+NVIDIA Vulkan).
- github.com/RPCS3/rpcs3/pull/18956 — async shader compile con shader interpreter (merged 2026-06-29).
- PCSX2 PR #5194 (caché GL en disco) y PR #14583 (shader linking DX12, draft).
- shadPS4 PR #3816 (pipeline cache opt-in, 2025-11-19) e issue #4805 (recargar la caché baja FPS).
- github.com/ValveSoftware/Fossilize — `fossilize-replay`.
- docs.vulkan.org — `VK_EXT_graphics_pipeline_library` (fast-link vs pipeline optimizado).
- Docs de KytyPS5 — PR #2119 (20,2 s → 1,8 s), issue #2069 (SIGSEGV en warm-up).
- framesgames.com/demons-souls-ps5-pc-emulator/ (2026-10-21) — fork `chenxiao07`, precompile, caché por versión.
- en.gamegpu.com (2026-11-05) — estado de los emuladores de PS5.
