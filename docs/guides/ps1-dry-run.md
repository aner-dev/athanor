# PS1 dry-run — pipeline completo sin cluster ni VPN

Propósito: validar de punta a punta la preparación de medios (BIOS → conversión → verificación → multi-disco → arranque → medición) con **2-3 juegos de PS1**, en la workstation, sin depender del clúster ni de la VPN.
Sirve además como **baseline pre-GPU** exigido por `docs/research/gpu-post-operations.md` §1 (títulos 1 y 2 de esa tabla son FF7 y Xenogears).

Referencia de comandos y porqués: `docs/research/emulator-bios-and-media-prep.md`. Tuning de stutter: `.agents/skills/emulator-perf-tuning/SKILL.md`.

## Prerrequisitos — estado verificado del host (2026-11-18)

Host de juego: **`athanor-node-01`**, **Artix Linux** (pacman, sin systemd). *Es la misma máquina que corre el clúster k3s* — consecuencia en `docs/research/gpu-post-operations.md` §2.3.

Verificado en el host con `pacman -Qq`, `ls /usr/share/vulkan/icd.d/` y `modinfo`:

| Componente | Estado inicial (antes) | Estado verificado (2026-11-18, tras instalar) |
|---|---|---|
| Mesa 26.2.7 / OpenGL 4.6 | presente | presente |
| `vulkan-icd-loader` + `libvulkan` | presentes sin driver | presentes |
| **ICD de Vulkan** | **AUSENTE** — sin driver, DXVK/Proton/Dolphin-Vulkan/PCSX2/shadPS4 no arrancaban | **`vulkan-radeon` instalado**: `vulkaninfo` reporta `deviceName = AMD Radeon Graphics (RADV RENOIR)`, `driverName = radv`, `apiVersion 1.4.354` |
| `/dev/ntsync` | ausente (módulo `ntsync.ko.zst` presente) | **presente** tras `modprobe ntsync` |
| `chdman`, `mangohud`, `vulkaninfo` | ausentes | **instalados y en `PATH`** |
| `dolphin-emu` | ausente | **instalado** (`world/dolphin-emu 1:2609-1`); el paquete trae sólo `/usr/bin/dolphin-emu` |
| `dolphin-tool` | ausente | **sigue ausente**: viene en el paquete aparte `world/dolphin-emu-tool`, no instalado |
| DuckStation | ausente | **instalado** vía AUR (`duckstation-qt-bin`) |
| PCSX2, gopher64 | ausentes | **no están en repos oficiales de Artix** → AUR (`yay`/`paru` presentes) o build propio |

Instalación ejecutada el 2026-11-18 (paquetes resueltos desde repos oficiales de Artix, sin AUR):

```bash
sudo pacman -S --needed vulkan-radeon vulkan-tools mame-tools mangohud
sudo modprobe ntsync
```

Persistencia de `ntsync` entre reinicios (todavía **no** aplicada — el módulo se cargó a mano). Este host **no corre systemd**: el canal es OpenRC, `/etc/conf.d/modules`, la lista que lee el servicio `modules` (runlevel `boot`). `/etc/modules-load.d/` es un mecanismo de systemd y en esta máquina **no existe** — escribir ahí no persiste nada y el `tee` falla con `No such file or directory`:

```bash
# sumar ntsync a la lista existente, sin duplicar
grep -qw ntsync /etc/conf.d/modules || sudo sed -i 's/^modules="\(.*\)"$/modules="\1 ntsync"/' /etc/conf.d/modules
rg -n '^modules=' /etc/conf.d/modules
```

La prueba es el próximo reinicio, no el servicio: `test -e /dev/ntsync`. Un `rc-service modules restart` recarga todo lo listado y no demuestra persistencia.

Emuladores:

```bash
sudo pacman -S --needed dolphin-emu dolphin-emu-tool   # ambos en world/, sin AUR
yay -S duckstation-qt-bin pcsx2-bin                    # AUR: revisar el PKGBUILD antes
```

**Criterio de aceptación — por efecto, no por paquete instalado (resultados reales):**

```bash
vulkaninfo --summary | rg -i "deviceName"   # -> AMD Radeon Graphics (RADV RENOIR)
test -e /dev/ntsync && echo "ntsync OK"     # -> ntsync OK
chdman --help >/dev/null && echo "chdman OK" # -> chdman OK
dolphin-tool --help >/dev/null && echo "dolphin-tool OK"  # -> requiere dolphin-emu-tool
```

`flatpak` no está instalado en este host; si se prefiere ese canal para los emuladores ausentes de los repos, hay que instalarlo primero.

## Requisitos

- DuckStation instalado (standalone; su licencia prohíbe empaquetarlo como core de RetroArch).
- `chdman` (paquete `mame-tools`) y, para GameCube/Wii, `dolphin-tool`.
- Los discos propios ya volcados a `bin/cue` o `iso` (este runbook **no** cubre adquisición).
- BIOS de PS1 en el directorio que use tu build (ver §"De dónde sale el BIOS"): en este host, `~/.config/duckstation/bios`.

## Paso 1 — Verificar BIOS (antes de tocar nada)

DuckStation es el único emulador de la familia con tabla MD5 embebida, así que acá sí hay verificación fuerte:

```bash
ls -l ~/.config/duckstation/bios/*.bin    # ruta VERIFICADA en este build (AUR duckstation-qt-bin)
md5sum ~/.config/duckstation/bios/*.bin
```

Comparar el MD5 contra la tabla de `src/core/bios.cpp` del repo de DuckStation. Un hash desconocido produce el warning `Unknown BIOS hash` en el log del emulador.
Biomas de 512 KiB = PS1; 4 MiB = PS2. Cualquier otro tamaño no es BIOS.

**Nunca** commitear archivos de BIOS al repo.

## De dónde sale el BIOS (y por qué no es un paquete)

**No se instala con pacman/yay y no se descarga.** El BIOS es el firmware del hardware original: código de Sony extraído de la consola. Ningún repositorio lo distribuye legalmente. Esto no es una limitación del stack — es el único punto donde la emulación toca el ROM propietario del equipo original.

| Emulador | ¿BIOS obligatorio? | Sin BIOS |
|---|---|---|
| **DuckStation** (PS1) | no estricto | arranca en modo **HLE** propio: muchos juegos andan, la compatibilidad baja y no está soportado |
| **PCSX2** (PS2) | **sí, obligatorio** | no bootea nada |
| **Dolphin** (GC/Wii) | **no** | funciona completo sin BIOS |
| **PPSSPP** (PSP) | **no** | simula todo el sistema |

**Fuente legítima: volcar el firmware de tu propia consola.** Tener una PS2 da el **BIOS de PS2** (no el de PS1 — son firmwares distintos). El volcado se hace con herramientas de la scene sobre la consola propia (`uLaunchELF`/FreeMcBoot o equivalente).

**Ruta sin BIOS:** para el dry-run de PS1 alcanza con el modo HLE de DuckStation y una imagen obtenida legalmente. Lo que no se puede es correr **PCSX2** sin BIOS.

**Verificación por efecto, no por tamaño:** el log del emulador debe decir la zona y versión reales (`BIOS Found: <zona> vX.YY <serial>` en PCSX2; `Unknown BIOS hash` en DuckStation es señal de fallo).

## Paso 1.5 — Convertir con el script (en vez de a mano)

`scripts/ps1-ingest.sh` hace los pasos 2 y 3 de una, con verificación obligatoria:

```bash
scripts/ps1-ingest.sh "Final Fantasy VII (Disc 1).cue" --out ~/roms/psx
scripts/ps1-ingest.sh "Disc 1.cue" "Disc 2.cue" "Disc 3.cue" --out ~/roms/psx   # escribe el .m3u
```
Si `chdman verify` falla, **descarta el `.chd` y sale con código 5**: nunca deja una biblioteca a medio convertir.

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
