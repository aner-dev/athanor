# Compatibilidad Windows en Linux — Raven y los proyectos Rust con R

Status: Research (`feat/arr-stack-videogames`). Spec: S5 (eje de reproducción PC).
Complementa `linux-gaming-wine.md` (stack decidido: Proton/umu/Heroic/Lutris). Responde: ¿existe el proyecto con R en Rust, más óptimo que Wine, que elimina Windows para gaming? Respuesta corta: **el proyecto con R es Raven (vivo, pre-alpha, sin release) y NO está en Rust (C++). En Rust no existe ningún reemplazo de Wine para gaming moderno.** Sin MATERIAL secreto.

## 1. Raven (mirkobrombin/raven) — el proyecto con R

Qué es: capa de compatibilidad Windows→Linux que **no usa Wine**: el PE corre en un proceso supervisado y un runtime externo contesta sus llamadas como "kernel + servicios Windows" (procesos/hilos, archivos, registro, USER32/GDI, input). Gráficos a Wayland (Skia + libwayland) y D3D a Vulkan vía DXVK/vkd3d-proton. Autor: Mirko Brombin (Bottles 2017, Vanilla OS).

Estado real 2026-11 (vivo, pre-alpha, **sin release — todo se compila de fuente**):
- Anuncio 2026-10-23: "it's in its early days and I don't even feel like calling it an alpha" — https://useraven.org/news/introducing-raven/
- Repo 2026-10-24, ~1110 stars, 11 issues — https://github.com/mirkobrombin/raven
- 2026-11-09: "every copy today is built from source" — https://www.starryhope.com/linux/raven-windows-apps-linux/
- Nov 2026: "Chrome thinks it's on Windows 10", X11 experimental — https://useraven.org/news/
- Build CMake + C++20 + MinGW-w64; MIT en el anuncio, licencias por componente.

Corrección a la memoria: **NO es Rust.** El anuncio: "Initially it was an experiment in Go… Today Raven is written in C++." Los benchmarks citados son del autor, una máquina (i7-13700H), **render por software (Mesa lavapipe)**: ClassiCube 71,5 FPS vs 63,0 de Wine 11,0; arranque 0,04 s vs 3,70 s. Sin números con GPU real (mismo post + https://lockergnome.com/raven-plays-windows-kernel-on-linux/ 2026-10-25).

## 2. Raven vs Wine/Proton en 3 líneas

- **Wine/Proton:** reimplementan las DLLs como librerías ELF in-process; el binario carga ntdll/kernel32/user32 en su propio espacio, sin frontera de syscalls Windows.
- **Raven:** separa programa y runtime (modelo microkernel) con sandbox; por eso instala MSI/.NET 2.0–4.8/WinSxS "como en Windows" sin winetricks ni overrides.
- **En juegos son iguales:** la traducción gráfica es la misma (DXVK/vkd3d-proton). Raven solo cambia manejo de instaladores y árbol de sistema.

## 3. Veredicto para este stack: curiosidad, no reemplaza nada

- No toca Windows single-player (`linux-gaming-wine.md` fila Proton 11.x/GE vía umu): sin Steam Runtime, sin protonfixes, sin parches por título, sin anti-cheat, sin cifras en Vega 7. No instalable hoy.
- No toca GOG/Epic/itch (Heroic/Lutris→umu) ni DOS-retro.
- Único encaje futuro: fila "App Win32 legacy" (Bottles/Wine-Staging) — irónico, mismo autor; su tesis ataca justo esa trampa.
- Y el techo de este host es ancho de banda de memoria, no la capa de traducción: "más rápido que Wine" no mueve nada acá.

## 4. ¿Y en Rust? Lo que sí existe (ninguno reemplaza Wine para gaming)

| Proyecto | Qué es | Estado 2026-11 |
|---|---|---|
| **Weave** (The-Libre-Project) | Reimplementación Win32 en Rust desde cero (2.506 exports/214 hechos), apps escritorio y juegos "SDL-era" | Experimental — https://github.com/The-Libre-Project/Weave (README 2026-10-07) |
| **Katra3D** | "Native Rust Windows gaming runtime", performance-first | Creado 2026-08-21, 0 stars — https://github.com/infinityabundance/Katra3D |
| **Drydock/Drydock86** | Juegos 32-bit/D3D7 vía Unicorn+wgpu | Creado 2026-10-17, 1 star — https://github.com/LinusU/drydock86 |
| **Theseus** | Traduce PE x86 a fuente Rust (evmar) | Experimental — https://github.com/evmar/theseus |

Confusiones probables (R pero no-Rust, o Rust pero no-Wine): **ReactOS** (R, C/C++, OS completo, alpha 0.4.16 2026-08-29); **Redox OS** (R + Rust, OS desde cero, sin Steam/Wine — oct 2026: Golang y GIMP, no gaming); **Ruffle** (R + Rust, emulador de Flash, nada Win32); **Rusticl** (OpenCL, sin relación); **ReWine** (loader muerto 2019).

## 5. Gaps

- Benchmarks Raven solo citados por el autor (no verifiqué la página ni hilos HN/Reddit — fetch de Reddit falló).
- "No existe proyecto R en Rust" = ausencia de evidencia en las consultas hechas, no prueba de inexistencia.
- Re-evaluar Raven solo cuando tenga release + números con GPU real + protonfixes o equivalente.
