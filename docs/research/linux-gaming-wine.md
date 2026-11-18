# Linux gaming — Wine/Proton y dónde entra en el workflow

Status: Research (`feat/arr-stack-videogames`). Spec: `odd/tasks/arr-stack-videogames.md` S5 (eje de reproducción: keyboard + gamepad).
Hermana de `videogames-lane.md` (emuladores de consola) y `games-hardware-viability.md` (techo del host Vega 7). Host: Ryzen 5 5600GT, iGPU Vega 7 sin dGPU, 27 GiB RAM. Sin MATERIAL secreto.

Tesis en una línea: **Wine/Proton es runtime de la workstation, no una capa del arr-stack y nunca toca `media/games`.** El cuello de este host es ancho de banda de memoria (29 % del BW de PS4), no la capa de traducción — no hay que optimizar Wine, hay que elegir bien por caso.

## 1. Stack por caso

| Caso | Stack | Trampa |
|---|---|---|
| Juego nativo Linux | Steam nativo + Steam Linux Runtime 4.0 (`steamrt4`, appid 4183110); emuladores como core suelto | El runtime es contenedor (`pressure-vessel`+`bwrap`), no Wine |
| Windows single-player sin anti-cheat | Steam + **Proton oficial 11.x** (default); fallback **GE-Proton 11-12** vía **umu** | GE = Proton bleeding-edge + parches por título (media playback, FSR, prompts Xbox, haptics DualSense USB). Overlay Wayland frágil |
| GOG/Epic/itch (fuera de Steam) | **Heroic** (GOG/Epic) o **Lutris** (scripts) — ambos rutean por **umu** → Proton-GE | `umu-launcher` = `SteamLinuxRuntime_sniper` + protonfixes sin Steam. Lutris 0.5.20 y Heroic 2.22.2 ya usan umu por default |
| App Win32 / legacy per-prefix | **Bottles** (o Wine-Staging 11.22 a mano, 282 parches) | Wine puro solo cuando NO es juego; Staging es área de pruebas, no base |
| Con anti-cheat kernel-level | **No planificar.** Chequear por título en `areweanticheatyet.com` antes de comprar | Vanguard/EA AC/Hyperion = denied. EAC/BattlEye son opt-in del vendor (Halo MCC supported, Apex denied). Steam Input como dispositivo virtual puede leerse como "untrusted system file" |
| DOS-retro | **DOSBox Staging 0.83.1** (primario). Nunca Wine | Win9x (95/98) = **86Box/PCem**, fuera del alcance de Wine |

Notas de host: Proton-Wayland es opt-in (`PROTON_ENABLE_WAYLAND=1`) y rompe overlay/gamepads según compositor → XWayland por default. HDR no existe acá (VCN 2.x sin HEVC Main10). Wine 11 usa NTSync si hay kernel ≥6.14 + `/dev/ntsync` (fsync/ntsync = frametimes estables, no fps; esync desapareció).

## 2. El límite duro con el arr-stack

- **PC games NO son ROMs.** No existe DAT No-Intro/Redump para juegos comerciales de PC: meter un instalador GOG en `games/pc/` crea una biblioteca no verificable por hash y destruye la propiedad que hace la lane DAT demostrable (`videogames-lane.md` §5.2). RomM lo scrapearía contra IGDB como plataforma de consola.
- **Adquisición PC = compra (Steam/GOG) + entitlement**, no tracker ni Prowlarr (sin tipo de app juegos, PR #2725 abierto). Nada que sincronizar.
- **Saves PC = Steam Cloud / carpeta de prefix**, no WebDAV de RomM. Wine no agrega ningún manifiesto al repo: es config de escritorio. Si se documenta operativa, va como guía de workstation, no como app reconciliable.
- Vocabulario: Wine no es sexta capa ni "emulador de PC" — es **traducción de API** en la capa de reproducción.

## 3. Input: keyboard ↔ gamepad

- Steam Input bindea cualquier botón a acciones de gamepad/teclado/mouse; el **Desktop Layout** (Settings→Controller) mapea pad→teclado fuera del juego. Pero inyecta solo en procesos que Steam lanza: ES-DE/emulador fuera de Steam (sin shortcut no-Steam) hay que probarlo por efecto.
- 8BitDo Pro 2 cambia de protocolo por switch trasero **S/D/X** (X = XInput). SDL borró mappings de pads que comparten placa (clones) → `SDL_GAMECONTROLLERCONFIG`/`gamecontrollerdb.txt` si un clon no enumera.
- Phoronix: Pro 2 cableado X-input en Linux 6.3 — https://www.phoronix.com/news/Linux-6.3-8BitDo-Pro-2-Wired

## 4. Fuentes (2026-11-18)

- Wine 11.0 release (NTSync, kernel ≥6.14): https://list.winehq.org/hyperkitty/list/wine-announce@list.winehq.org/message/MXULWEMXQ5C24UEJ2STHPIUHNOZ7AZPQ/
- Wine-Staging 11.22 (2026-11-13, 282 parches): https://list.winehq.org/hyperkitty/list/wine-devel@list.winehq.org/thread/I4DP6TSGDEWF3BNA7VPCC25K3HC3FMGU/
- GE-Proton 11-12 (2026-11-03, DXVK 3.1.1-174, VKD3D 3.1): https://github.com/GloriousEggroll/proton-ge-custom/releases
- GamingOnLinux (VKD3D 3.1 2026-10-28, DXVK 3.1 2026-08-29): https://www.gamingonlinux.com/2026/10/vkd3d-proton-3-1-brings-a-new-stable-release-ahead-of-more-important-changes-to-come/
- steam-runtime (`steamrt4` 4183110 vs `sniper` 1628350): https://github.com/ValveSoftware/steam-runtime/blob/master/doc/reporting-steamlinuxruntime-bugs.md
- umu-launcher: https://github.com/Open-Wine-Components/umu-launcher
- areweanticheatyet.com (solo 16 entradas renderizadas — sin conteo agregado verificado, no citar proporciones)
- DOSBox Staging 0.83.1 (2026-11-14, fix joystick): https://github.com/dosbox-staging/dosbox-staging/discussions/2054

## 5. Pendiente (no medido en este host — probar por efecto)

- [ ] `uname -r` ≥ 6.14 + `ls -l /dev/ntsync`
- [x] **Verificado 2026-11-18 en el host: falta el ICD de Vulkan.** `vulkan-icd-loader` y `libvulkan` están presentes, pero `/usr/share/vulkan/icd.d/` no existe → sin driver RADV, DXVK/Proton no corren. En Artix/Arch el paquete es **`vulkan-radeon`** (+ `vulkan-tools` para verificar). Criterio de aceptación: `vulkaninfo --summary` lista `AMD Radeon Graphics (RADV RENOIR)`. **Resuelto 2026-11-18:** instalado y verificado (`driverName = radv`, `apiVersion 1.4.354`).
- [x] **Verificado 2026-11-18: `/dev/ntsync` ausente** aunque el módulo `ntsync.ko.zst` existe en el kernel 7.1.9 → cargar con `modprobe ntsync`. **Resuelto 2026-11-18:** `/dev/ntsync` presente; falta persistirlo en `/etc/conf.d/modules` (OpenRC — este host no corre systemd, `/etc/modules-load.d/` no existe y nada lo lee).
- [ ] Delta Proton vs nativo sobre Vega (cifras de viabilidad son Windows 11, no Linux)
- [ ] D3D12/VKD3D en 7 CU con VRAM compartida (peor caso esperado)
- [x] **Resuelto 2026-11-18: sí, es la misma caja** (`hostname = athanor-node-01` y `k3s` presente en el host de juego) → consecuencias y forma del baseline en `docs/research/gpu-post-operations.md` §2.3. Sigue **sin medir** la contención con workloads y el carve-out UMA.
- [ ] DS4 (VID 1356) vs DualSense bajo SDL2/hidapi en este host (enumeración, touchpad, gyro)
- [ ] Steam Input fuera de Steam + AC como riesgo
