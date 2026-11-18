---
name: emulator-perf-tuning
description: >
  Trigger: shader stutter, freeze al entrar a una zona, precompilar shaders,
  pipeline cache, 1% low, 0.1% low, MangoHud, DXVK cache, emulador lento,
  PSO inmutable, GPL, ubershaders, fossilize. Diagnóstico y reducción medida de
  stutter de compilación de shaders en emuladores (Dolphin, RPCS3, PCSX2,
  shadPS4, KytyPS5) y en capas DXVK/vkd3d-proton sobre RADV. No promete "sin
  stutter": promete reducción medida. Fundamentos y fuentes:
  docs/research/emulator-shader-pipeline-cache.md
license: Apache-2.0
---

# Emulator perf tuning (shader stutter)

Scope: host de un solo operador con iGPU Vega 7 / RADV. El techo de hardware no se discute acá (`games-hardware-viability.md`); esta skill mueve **la latencia de compilación**, que es otra cosa.

## Cuándo se activa

Síntomas que justifican esta skill:

- **Freeze al entrar a una zona**, girar la cámara hacia geometría nueva, abrir un menú o ver un efecto por primera vez.
- **Primera pasada mala, segunda pasada buena** en el mismo tramo, sin cambiar nada.
- **1 % low / 0.1 % low** muy por debajo del promedio (p. ej. 55 promedio, 12 low).
- Alguien pide "precompilar shaders", "bajar el DXVK cache" o "activar pipeline cache".
- Un emulador arranca bien y **stutterea sólo los primeros minutos** de cada sesión.

No se activa para: fps parejos pero bajos (es techo de GPU → `games-hardware-viability.md`), tearing, o caídas de frametime cuantizadas a 16,7/33,3 ms (es vsync/limiter).

## Diagnóstico en 7 pasos

1. **Medir antes.** `MANGOHUD_CONFIG=arch,fps_metrics=avg,0.001,frametime,gpu_stats,cpu_stats mangohud --log <cmd>` → CSV. **El número que se reporta es 0.1 % low**, nunca el promedio.
2. **Dos corridas idénticas** del mismo tramo, sin tocar nada. Spike sólo en la 1ª ante un evento visual nuevo ⇒ shader. Igual de malo en ambas ⇒ ir al paso 5.
3. **Probar que la caché se escribe.** El dir `~/.cache/mesa_shader_cache` crece entre corridas; `DXVK_HUD=compiler,pipelines` cuenta PSOs; `MESA_SHADER_CACHE_SHOW_STATS=1` imprime hits/misses al cerrar.
4. **Probar que acierta.** Hits > 0 en la 2ª corrida. Cero hits con dir creciendo ⇒ dir no escribible, driver/versión distintos, o hash de app id distinto (cambió build, prefijo o ejecutable).
5. **Descartar lo que no es shader.** GPU <95 % con un hilo de CPU al 100 % ⇒ CPU-bound. VRAM al límite (dGPU) ⇒ thrash. Frametime cuantizado a 16,7/33,3 ms ⇒ vsync/limiter. Cualquiera de los tres cierra esta skill.
6. **Una palanca por vez**, de lo barato a lo caro: setting del emulador → capa (GPL, caché vkd3d) → driver (`MESA_SHADER_CACHE_MAX_SIZE`, dir en SSD) → pre-warm (pasada por el nivel, `fossilize-replay`).
7. **Verificar por efecto.** Re-medir el mismo tramo: 0.1 % low + el spike concreto. **No borrar cachés entre corridas.**

## Palancas por emulador / layer

| Capa | Palanca | Efecto | Aviso |
|---|---|---|---|
| Mesa/RADV | `~/.cache/mesa_shader_cache` | caché de shaders en disco | si no crece, nada más importa |
| Mesa/RADV | `MESA_SHADER_CACHE_MAX_SIZE` | techo del dir; sube estabilidad en sesiones largas | desaloja al llenarse |
| Mesa/RADV | `MESA_SHADER_CACHE_SHOW_STATS` | hits/misses al salir | barato y decisivo |
| Mesa/RADV | `MESA_SHADER_CACHE_DISABLE` | apaga caché | sólo diagnóstico |
| Mesa/RADV | `MESA_DISK_CACHE_DATABASE=1` | caché en formato DB | requisito para Fossilize |
| Mesa/RADV | `MESA_DISK_CACHE_READ_ONLY_FOZ_DBS` | carga `.foz` pre-hechas como RO | pre-warm sin ensuciar el cache escribible |
| DXVK | GPL por defecto | fast-link del primer uso | `False` empeora |
| DXVK | `dxvk.enableGraphicsPipelineLibrary` (en `dxvk.conf` o `DXVK_CONFIG=`) | interruptor real de GPL | **no** existe `DXVK_GRAPHICS_PIPELINE_LIBRARY` |
| DXVK | `DXVK_HUD=compiler,pipelines` | compilaciones y PSOs en pantalla | — |
| DXVK | `dxvk.numCompilerThreads` | hilos de compilación | más hilos = menos bloqueo, más CPU robada |
| DXVK | `DXVK_SHADER_CACHE` / `_PATH` | prende/ubica caché | state cache eliminado en 2.7 |
| vkd3d-proton | `VKD3D_SHADER_CACHE_PATH`, `vkd3d-proton.cache` | caché D3D12 | vive bajo el prefijo |
| Dolphin | Specialized / Hybrid Ubershaders / Exclusive / Skip Drawing | ubershader elimina stutter a costa de GPU | Hybrid + Vulkan en NVIDIA sí stutterea |
| RPCS3 | async + shader interpreter (PR #18956) | dibuja interpretado mientras compila | pop-in como residuo |
| PCSX2 | caché GL en disco (PR #5194) | persiste entre sesiones | DX12 linking sigue draft (#14583) |
| shadPS4 | `pipelineCacheEnable=true` en `[Vulkan]` de `config.toml` | caché multinivel | **opt-in**, apagado por defecto |
| Steam/Fossilize | `fossilize-replay` | replay de `.foz` contra el driver | pre-warm genérico |

`RADV_PERFTEST` **no** es palanca de stutter: no toca la política de compilación de pipelines.

## Reglas duras

- **Una palanca por vez.** Dos cambios y un mejor low no dicen cuál pagó.
- **Medir 0.1 % low, nunca promedio.** El promedio esconde exactamente el defecto que se investiga.
- **No borrar cachés entre corridas.** Borrar reinicia la medición y borra la evidencia.
- **Verificar que la caché acierta (hits), no sólo que se escribe.** Un dir que crece con cero hits es un diagnóstico, no un éxito.
- **Nunca prometer "sin stutter".** Prometer reducción medida, con el antes/después del mismo tramo.

## Anti-patrones

- **`DXVK_GRAPHICS_PIPELINE_LIBRARY=1`**: no existe. Es `dxvk.enableGraphicsPipelineLibrary` en `dxvk.conf` o `DXVK_CONFIG=`. En `False` empeora.
- **Bajar un `.dxvk-cache` de internet**: el state cache se eliminó en DXVK 2.7; GPL no se distribuye como archivo de estado portable.
- **"Async compilation es gratis"**: se paga con pop-in y geometría faltante. Cambia un freeze por un artefacto.
- **"Más GPU = sin stutter"**: el costo es del compilador, en CPU. En Vega 7/RADV el techo lo fija el ancho de banda UMA (~51 GB/s).

## Cómo reportar

Cuatro líneas, sin prosa:

```
Tramo: <zona/mapa/evento>   Medición: MangoHud CSV (arch,fps_metrics=avg,0.001,frametime)
Antes:  0.1% low <N> fps — spike concreto <M> ms en <evento>
Después: 0.1% low <N'> fps — spike <M'> ms
Palanca: <una sola>   Archivo tocado: <ruta exacta>
```

Si la palanca no movió el 0.1 % low, se reporta eso y se revierte. Un "no cambió" medido vale más que un cambio sin medición.
