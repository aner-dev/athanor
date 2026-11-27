# GPU dedicada — operaciones posteriores (runbook diferido)

Status: Deferred runbook (`feat/arr-stack-videogames`). Spec: S8 (`pilot .md` de GPU 16 GB) extendido.
**No ejecutar hasta que se cumpla el trigger de §0.** Este archivo existe para que el día que llegue la GPU no haya que improvisar: procedimiento, criterios de aceptación y trampas, escritos de antemano.
Hermanas: `gpu-16gb-pilot.md` (qué comprar), `games-hardware-viability.md` (techo actual), `hardware-limits.md` (requests del nodo), `emulator-shader-pipeline-cache.md` (performar después).

## 0. Trigger

Se activa cuando **cualquiera** de estas condiciones se cumpla, y no antes:
- Existe una GPU dedicada instalada y el host la ve (`vulkaninfo --summary` la lista como device 0).
- O hay una fecha de compra confirmada con el modelo elegido en `gpu-16gb-pilot.md`.

**Revisión:** si al **2027-05-18** no se cumplió, se re-evalúa este runbook o se archiva (la escena de emulación cambia rápido: lo que hoy no corre puede correr).

## 1. Baseline pre-GPU — **hacer AHORA, no cuando llegue la GPU**

Sin número de partida, "mejoró" es una sensación. Correr antes de comprar cualquier placa:

| # | Título | Motor | Qué mide |
|---|---|---|---|
| 1 | Final Fantasy VII (PS1) | DuckStation | FPS + 0.1% low en campo abierto |
| 2 | Xenogears (PS1) | DuckStation | FPS en pueblo + transición de batalla |
| 3 | Resident Evil 4 (GameCube) | Dolphin | FPS en pueblo (primera visita = stutter de shaders) |
| 4 | Super Mario 64 | gopher64/ares | FPS estable, trivial |
| 5 | Un PS2 (PCSX2) a elección | PCSX2 2.8 | FPS con upscale 2x |
| 6 | Un título "marginal" de PC | Proton | RDR2 o GoW 2018 a 720p low |

Comando de medición (repetible, con log a CSV):
```bash
MANGOHUD_CONFIG=arch,fps_metrics=avg,0.001,frametime,gpu_stats,cpu_stats mangohud --log=baseline-<juego>.csv <lanzador>
```
Protocolo:
1. **Dos corridas idénticas** por título. La diferencia entre la 1ª y la 2ª te dice cuánto es stutter de shaders y cuánto es techo real (ver `.agents/skills/emulator-perf-tuning/SKILL.md`).
2. Guardar los CSV en un directorio versionado **fuera** de `media/` (son datos, no biblioteca).
3. Anotar: build del emulador, versión de Mesa, kernel, y si hay workloads del cluster corriendo.
4. Registrar el resultado como tabla en §5 de este archivo.

**Sin este baseline, el post-GPU no se puede evaluar y el runbook no arranca.**

## 2. Checklist de migración (el día de la GPU)

1. **Carve-out UMA.** Hoy la Vega retiene 2–4 GB. Con dGPU, bajar el carve-out en BIOS a mínimo y **recontar RAM usable** (27 GiB → ~30 GiB).
2. **`docs/conventions/hardware-limits.md`.** Actualizar: la fila GPU deja de decir "ninguna"; recalcular el total disponible para workloads; revisar cada `resources.requests` que se haya dimensionado contra el número viejo. Este doc **ya tuvo un drift** por esto — es el punto que más se olvida.
3. **Contención cluster/escritorio — RESUELTO por medición (2026-11-18).** Son la **misma caja**: `hostname = athanor-node-01` y `k3s` presente en el host de juego. Consecuencias que ya no son hipótesis:
   - El baseline **no puede medirse "en soledad" por defecto**: hay que registrar la carga del nodo en ese momento (workloads activos) y, si se quiere el número limpio, medirlo aparte y declararlo.
   - Cualquier cifra de fps en esta máquina compite con los workloads del clúster. Un reporte de fps sin la carga del nodo al lado vale menos.
   - Con dGPU, el carve-out UMA libera 2–4 GB, pero esa RAM vuelve al pool del nodo **y** al escritorio: el reparto entre k3s y juego deja de ser implícito y hay que fijarlo.
4. **Vulkan.** `vulkaninfo --summary` → confirmar device y que RADV/nvk lo tome. Sin driver ICD el juego cae a OpenGL y DXVK no corre (fallo silencioso nº1). **Verificado 2026-11-18:** el host arrancó **sin** ICD (`/usr/share/vulkan/icd.d/` inexistente) y se corrigió instalando `vulkan-radeon`; hoy reporta `RADV RENOIR`. En Artix/Arch el paquete es `vulkan-radeon`, no `mesa-vulkan-drivers`.
5. **Caché de shaders.** Dir en SSD, `MESA_SHADER_CACHE_MAX_SIZE` explícito. Primera pasada de cada juego para poblar caché, y recién después medir.
6. **No migrar nada del cluster** en el mismo commit: primero host, después workloads.

## 3. Criterios de aceptación post-GPU

Se declara "GPU integrada" solo si **todas** las filas pasan. Los números son objetivos y medibles, no "anda mejor".

| Plataforma | Título de control | Criterio |
|---|---|---|
| **PS3** | Un título del catálogo medio de RPCS3 (no menús) | ≥ 30 fps estables con 1% low ≥ 25; era "menús/2D" antes |
| **PS2** | El mismo título del baseline | Upscale 3x+ mantenido; 1% low ≥ baseline |
| **GameCube/Wii** | RE4 GC, mismo pueblo | 60 fps con 1% low ≥ 50; el stutter de primera visita desaparece en la 2ª corrida |
| **PS1** | FF7/Xenogears | 60 fps estables con upscale 6x; sin regresión |
| **PC (Proton)** | RDR2 o GoW 2018 | 1080p medio ≥ 60 fps, o el tier que fije `gpu-16gb-pilot.md` |
| **PS4** | *(opcional)* un título exclusivo | > 720p con fps estables; si no, sigue siendo "un caso", no una plataforma |
| **PS5** | *(opcional)* Demon's Souls | Solo con la nota de que el caso jugable vive en forks de un autor; no diseñar biblioteca sobre eso |

Si una fila falla, **no se revierte la compra**: se registra el desvío en §5 y se ajusta el techo documentado. El error a evitar es declarar "PS3 viable" sin haber corrido un título del catálogo medio.

## 4. Qué re-medir después (y qué NO)

**Sí:** los 6 títulos del baseline, mismo comando, mismo protocolo de dos corridas.
**Sí:** el 0.1% low, no el promedio. Un promedio alto con 0.1% low malo sigue siendo una mala experiencia.
**No:** no comparar contra cifras de internet de otra GPU. Solo contra tu baseline o contra el mismo título con la misma placa.
**No:** no borrar cachés entre mediciones; si se borran, se declara y se re-mide.

## 5. Registro de mediciones

*(vacío hasta que exista baseline; una fila por título y corrida)*

| Fecha | Título | Motor | Hardware | Resolución | Avg | 0.1% low | Notas |
|---|---|---|---|---|---|---|---|
| | | | Vega 7 | | | | |

## 6. Señales de que el runbook envejeció

- RPCS3 cambia su tier recomendado (hoy RX 5600 XT/RTX 2060 clase).
- Aparece emulador de PS4/PS5 con tier "Playable" estable y medido en GPU de gama media.
- Cambia el soporte de RADV para Vega (hoy GCN sin soporte en KytyPS5; RDNA1 ya requiere Mesa ≥26.2.6 por `fragmentShaderBarycentric`).

Cuando cualquiera pase, se reescribe §3 con la evidencia nueva.
