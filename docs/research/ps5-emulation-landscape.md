# Emulación de PS5 — panorama curado y fuentes citables

Status: Research (`feat/arr-stack-videogames`). Spec: extensión de S5.
Reference de **qué es cada proyecto, qué dicen sus trackers y qué fuentes se pueden citar**. Corrige el sesgo de dos lados: ni "no existe nada" ni "ya es jugable". Complementa `games-hardware-viability.md` §3 (techo del host) y `emulator-shader-pipeline-cache.md` (stutter).
Fecha de curación: **2026-11-18**. Este campo cambia en semanas: re-verificar antes de citar.

## 1. El mapa real de proyectos

**Cuatro cosas distintas que la prensa mete en la misma bolsa:**

| Proyecto | Qué **es** técnicamente | Estado | Repo |
|---|---|---|---|
| **KytyPS5** | Emulador: translation layer en C++ que reusa el x86-64 del juego + HLE de libs + recompilador **RDNA2 → IR → SPIR-V** | Activo, el más avanzado en alcance AAA | `github.com/KytyPS5/KytyPS5` |
| **AnyPS5** | **NO es emulador**: relinker que convierte el ejecutable de PS5 a formato nativo + reimplementación de libs PRX. El juego corre **nativo**, sin runtime separado | Activo, muy alto volumen | `github.com/boykopovar/AnyPS5` |
| **SharpEmu** | Emulador desde cero en **C#**; foco en accuracy | Experimental, tier "Playable" propio | `sharpemu.app` |
| **RPCSX** | PS4+PS5 experimental (linaje RPCS3); el "Rust" que se le atribuye es la UI **Tauri** | Dormido (último build 2026-06-29) | `rpcsx.github.io` |
| ~~prosper / "Prosperity"~~ | La Emulation General Wiki lo marca como **casi todo generado por IA, "highly not recommended"** | — | descartar |

**Por qué la distinción importa:** un relinker nativo (AnyPS5) y un emulador (KytyPS5) tienen perfiles de rendimiento, requisitos y fallas completamente distintos. Comparar sus porcentajes es comparar peras con manzanas.

## 2. Cómo leer los trackers (donde casi todos se equivocan)

**La escalera canónica de KytyPS5 no tiene escalón "playable".** Está en `scripts/lib/issue-form.mjs`:
```
["doesnt-boot", "logo", "main-menu", "in-game"]
```
`playable` y `perfect` **se pliegan a `in-game`**. O sea: cuando un titular dice "X es playable en KytyPS5", o está usando un fork, o está leyendo un agregador que inventó el tier.

Cuatro trampas de lectura:

1. **"In-game" no significa jugable.** Significa que llegó a gameplay. Puede ser 5 fps.
2. **El denominador se mueve.** AnyPS5 pasó de 15.861 a 27.784 funciones declaradas el 30-oct: el porcentaje **bajó** (45,5 % → 27,4 %) sin perder una sola función. Un % que sube o baja puede ser contabilidad, no progreso.
3. **Los porcentajes describen código, no juegos.** Textual del propio AnyPS5: *"counted from the code, not from playing games, so they say nothing about whether a game runs"*.
4. **Los agregadores no son fuente primaria.** `kytyps5emu.com` (espejo stale), `playableyet` (paywall 402) y similares sirven para contraste, nunca para citar.

**Fuente primaria de compatibilidad KytyPS5:** el repo del sitio, `KytyPS5/kytyps5.github.io`, un markdown por reporte en `src/content/compat/*.md` con `testedVersion / testedDate / os / hardware` y link al issue. Snapshot declarado: **347 juegos testeados, 372 reportes**. La URL pública `kytyps5.github.io/compatibility` es una SPA: no sirve para fetch, sí para navegar.

## 3. Fuentes: qué se cita y qué se rechaza

### Rechazada — `rpcs5.com` (granja SEO / binario no verificable)

No es un proyecto: es un sitio de marketing con "RPCS5 Beta v0.4.2", sin repo, sin org, sin licencia, sin changelog. Su FAQ menciona "our GitHub Issue Tracker" sin enlazar nada. El nombre calca la familia real (rpcs3.net / RPCSX) sin relación.

**La prueba dura está en sus propios digests de descarga:**
- Windows "SHA-256" = `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` → **el SHA-256 de la cadena vacía**.
- Linux "SHA-256" = prefijo del **SHA-512 de la cadena vacía**.

Ningún binario de 36–38 MB hashea así. Es el mismo tell que este repo ya documenta para OpenBao: *una lectura vacía tiene hash conocido*. Acá el "checksum" delata que no hay archivo.

Y el listado se refuta solo: declara "53 % Playable" sin denominador ni total, con **fechas futuras** ("GTA VI — Playable — 20 Nov 2026") y contradiciendo al tracker primario, que no tiene tier playable. Clasificado como badware por uBlockOrigin/uAssets (#32153, 2026-03-11) junto a `rpcs4.com`.

**Veredicto: no citable, ni como opinión.** Único uso legítimo: ejemplo negativo de por qué se verifica un checksum.

### Citables

| Fuente | Uso permitido |
|---|---|
| `github.com/KytyPS5/KytyPS5` | Estado del repo, requisitos, PRs, política de AI-disclosure |
| `KytyPS5/kytyps5.github.io` | **Tracker primario de compatibilidad** (markdown por reporte con hardware) |
| `github.com/boykopovar/AnyPS5` + `PROGRESS.md` (en el repo de AnyPS5) | Qué es (relinker), metodología, cifras declaradas |
| `boykopovar.github.io/AnyPS5/progress.html` | Serie diaria, **con el caveat de que mide código** |
| `sharpemu.app/compatibility` | Tracker de SharpEmu (único con tier Playable propio) |
| Discussions "Game bring-up" (AnyPS5) | **Débil**: anécdotas sin agregado |

## 4. Requisitos y dónde queda Vega

- **KytyPS5:** Vulkan **1.3**; CPU x86-64-v3 (**AVX2 + BMI2 + FMA**, verificado en `src/utils.cmake` y `tests/BuildFlagsTests.cpp`); **`fragmentShaderBarycentric` obligatorio** — el código emite warning explícito en `vulkanWindow.cpp` si falta. **No declara VRAM mínima**; el hardware es por reporte.
- **AnyPS5:** mismo x86-64-v3 obligatorio (el guest corre nativo) + GPU capaz de SPIR-V.
- **AMD viejo:** el hueco de `fragmentShaderBarycentric` muerde. Issue abierto **#2285** (2026-11-15) con **RX 580** (Polaris/gfx803). RDNA1 (RX 5000) quedó **sin verificar** en esta pasada; Vega (GCN) no tiene evidencia de soporte.
- **Conclusión para este host:** Vega 7 no está en la lista de lo soportado. No es opinión: es la intersección de requisitos declarados.

## 5. Qué corre de verdad (no qué "%")

- **KytyPS5**: 281/466 títulos llegan a **in-game**; 53 no bootean; **0 "playable" formales**.
- **SharpEmu**: **46/105 (44 %) "Playable"** en Windows, medidos por testers individuales (mayoría RTX 30/40).
- **Demon's Souls** (el caso de prensa): jugable **solo en el fork `chenxiao07`**, 57–60 fps a 1440p en **RTX 5090**; el build oficial sigue en menú/crash.
- **AAA que no bootean o van a fps de curiosidad:** God of War Ragnarök, TLOU I/II, Spider-Man 2, Ghost of Yōtei (~1 fps), Ghost of Tsushima (~0.5 fps).
- **Cyberpunk 2077**: "in-game" desde 2026-08-07 en Ryzen 7 7700X + RX 9070 XT, **sin fps reportado**. Nada más.

## 6. Cómo monitorear (sin re-investigar cada mes)

Vigilar **tres** señales, no titulares:
1. El escalón aparece o no en `issue-form.mjs` de KytyPS5 → si agregan `playable`, cambió el juego.
2. `PROGRESS.md` (en el repo de AnyPS5) de AnyPS5 → si el denominador se estabiliza y el % sube, es progreso real.
3. `sharpemu.app/compatibility` → si los "Playable" empiezan a medirse en GPU de gama media (no RTX 4070+), se volvió relevante para hardware común.

**Disparador para reescribir esto:** que un AAA corra ≥30 fps en una GPU de gama media de forma reproducible por alguien que no sea el autor del fork.

## 7. Fuentes (2026-11-18)

- KytyPS5 repo y API: https://github.com/KytyPS5/KytyPS5 · tracker: https://github.com/KytyPS5/kytyps5.github.io (`src/content/compat/*.md`, `scripts/lib/issue-form.mjs`)
- AnyPS5: https://github.com/boykopovar/AnyPS5 (README, AGENTS.md y su PROGRESS doc de progreso) · serie: https://boykopovar.github.io/AnyPS5/progress.html
- SharpEmu: https://sharpemu.app/compatibility/ · su propio blog desmintiendo el "Demon's Souls 30 fps" (video Bink pre-renderizado, `draws=0`): https://sharpemu.dev/blog/demon-s-souls-at-30-fps-on-sharpemu-yes-but/
- RPCSX: https://rpcsx.github.io/wiki/faq/
- rpcs5.com (rechazada): home, `/download`, `/compatibility`, `/tos` · uBlockOrigin/uAssets #32153 (2026-03-11)
- Fork Demon's Souls: framesgames.com/demons-souls-ps5-pc-emulator/ (2026-10-21)

**No verificado:** si `chenxiao07` y `TheCruZ` siguen existiendo con el contenido que se les atribuye (un 404 y un sin-verificar); VRAM mínima oficial de KytyPS5; estado del async shader compile; si AnyPS5 corre algún título comercial concreto y en qué GPU.
