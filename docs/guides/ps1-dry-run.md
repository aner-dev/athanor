# PS1 dry-run — pipeline completo sin cluster ni VPN

Propósito: validar de punta a punta la preparación de medios (BIOS → conversión → verificación → multi-disco → arranque → medición) con **2-3 juegos de PS1**, en la workstation, sin depender del clúster ni de la VPN.
Sirve además como **baseline pre-GPU** exigido por `docs/research/gpu-post-operations.md` §1 (títulos 1 y 2 de esa tabla son FF7 y Xenogears).

Referencia de comandos y porqués: `docs/research/emulator-bios-and-media-prep.md`. Tuning de stutter: `.agents/skills/emulator-perf-tuning/SKILL.md`.

## Prerrequisitos — estado verificado del host (2026-11-18)

Host de juego: **`athanor-node-01`**, **Artix Linux** (pacman, sin systemd). *Es la misma máquina que corre el clúster k3s* — consecuencia en `docs/research/gpu-post-operations.md` §2.3.

Verificado en el host con `pacman -Qq`, `ls /usr/share/vulkan/icd.d/` y `modinfo`:

| Componente | Estado inicial | Qué implica |
|---|---|---|
| Mesa 26.2.7 / OpenGL 4.6 | presente | renderizado GL funciona |
| `vulkan-icd-loader` + `libvulkan.so.1.4.363` | presentes | el loader existe |
| **ICD de Vulkan (`/usr/share/vulkan/icd.d/`)** | **AUSENTE** | **no hay driver Vulkan**: DXVK, Proton, Dolphin-Vulkan, PCSX2 y shadPS4 no arrancan |
| `vulkaninfo` | ausente | no se puede verificar Vulkan hasta instalar `vulkan-tools` |
| `/dev/ntsync` | ausente (el módulo `ntsync.ko.zst` sí existe) | Wine 11 cae al camino lento |
| `chdman`, `dolphin-tool`, `mangohud`, DuckStation, PCSX2 | ausentes | los pasos de esta guía no son ejecutables todavía |

Instalación (paquetes resueltos desde repos oficiales de Artix, sin AUR):

```bash
sudo pacman -S --needed vulkan-radeon vulkan-tools mame-tools mangohud
sudo modprobe ntsync            # persistir en /etc/modules-load.d/ntsync.conf
```

**Criterio de aceptación — por efecto, no por paquete instalado:**

```bash
vulkaninfo --summary | rg -i "deviceName"   # debe listar "AMD Radeon Graphics (RADV RENOIR)"
test -e /dev/ntsync && echo "ntsync OK"
chdman --help >/dev/null && echo "chdman OK"
```

DuckStation, Dolphin y PCSX2 no están en los repos oficiales de Artix: verificar AUR/Flatpak antes de asumir que se instalan con `pacman`.

## Requisitos

- DuckStation instalado (standalone; su licencia prohíbe empaquetarlo como core de RetroArch).
- `chdman` (paquete `mame-tools`) y, para GameCube/Wii, `dolphin-tool`.
- Los discos propios ya volcados a `bin/cue` o `iso` (este runbook **no** cubre adquisición).
- BIOS de PS1 en `~/.local/share/duckstation/bios`.

## Paso 1 — Verificar BIOS (antes de tocar nada)

DuckStation es el único emulador de la familia con tabla MD5 embebida, así que acá sí hay verificación fuerte:

```bash
ls -l ~/.local/share/duckstation/bios/*.bin
md5sum ~/.local/share/duckstation/bios/*.bin
```

Comparar el MD5 contra la tabla de `src/core/bios.cpp` del repo de DuckStation. Un hash desconocido produce el warning `Unknown BIOS hash` en el log del emulador.
Biomas de 512 KiB = PS1; 4 MiB = PS2. Cualquier otro tamaño no es BIOS.

**Nunca** commitear archivos de BIOS al repo.

## Paso 2 — Convertir y verificar

```bash
# CD (PS1): un CHD por disco
chdman createcd -i "Final Fantasy VII (Disc 1).cue" -o "Final Fantasy VII (Disc 1).chd"

# Verificación: SHA-1 del contenido, sin tocar el origen (nunca --fix)
chdman verify -i "Final Fantasy VII (Disc 1).chd"
chdman info   -i "Final Fantasy VII (Disc 1).chd"   # guardar el SHA-1 en el manifiesto
```

Regla: si `verify` no dice `Compression: ...  Verifying ... OK`, el archivo no entra a la biblioteca.

## Paso 3 — Multi-disco (.m3u)

Para FF7 (3 discos) y Xenogears (2) el `.m3u` es obligatorio; sin él, los save-states y el cambio de disco se rompen.

```
Final Fantasy VII (USA) (Disc 1).chd
Final Fantasy VII (USA) (Disc 2).chd
Final Fantasy VII (USA) (Disc 3).chd
```
Guardar como `Final Fantasy VII (USA).m3u` junto a los `.chd`, y cargar **el `.m3u`**, no los discos.

## Paso 4 — Medir (esto es el baseline)

```bash
MANGOHUD_CONFIG=arch,fps_metrics=avg,0.001,frametime,gpu_stats,cpu_stats \
  mangohud --log=baseline-ps1-<juego>-run1.csv duckstation-qt
```

Protocolo:
1. **Dos corridas idénticas** por juego, en la misma zona (p. ej. campo abierto del mundo inicial, o el pueblo de Xenogears).
2. La diferencia entre run1 y run2 = stutter de compilación de shaders. Si run2 no mejora, no era shader.
3. El número que se reporta es **0.1 % low**, no el promedio.
4. Anotar: build de DuckStation, versión de Mesa, kernel, y si el clúster tenía workloads corriendo.

## Paso 5 — Registrar

| Fecha | Juego | Resolución | Avg | 0.1% low | run2 mejoró | Notas |
|---|---|---|---|---|---|---|
| | | | | | | |

Esa tabla es el baseline. Sin ella, `gpu-post-operations.md` §3 no se puede evaluar.

## Qué prueba este dry-run (y qué no)

**Prueba:** que el pipeline de medios funciona (BIOS válida, CHD verificable, multi-disco correcto), que el emulador arranca y que existe un número de partida reproducible.
**No prueba:** nada del clúster (RomM, storage, CNP), nada de adquisición, y no valida la lane VPN.

## Criterio de éxito

- Los 2-3 juegos arrancan desde el `.m3u` y cambian de disco sin perder save-state.
- `chdman verify` da OK en todos los discos.
- Hay CSV de dos corridas por juego, y el 0.1 % low quedó registrado.
