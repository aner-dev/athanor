# Emuladores — BIOS y preparación de medios (CLI)

Status: Research (`feat/arr-stack-videogames`). Spec: S5 (reproducción).
Reference operativa: cómo verificar BIOS/firmware y cómo preparar imágenes de disco, con comandos exactos verificados contra doc oficial (2026-11-18). Hermana de `videogames-lane.md` (motores), `games-hardware-viability.md` (techo) y `.agents/skills/emulator-perf-tuning/SKILL.md` (stutter).
**Los archivos de BIOS son material con copyright de Sony/Sega/Nintendo: nunca se commitean al repo.** Los hashes sí son datos y se pueden documentar.

## 1. Qué BIOS necesita cada motor

| Emulador | ¿BIOS? | Dónde la busca | Verificación oficial |
|---|---|---|---|
| **PCSX2** (PS2) | Sí, obligatorio | `bios/` del config dir: `~/.config/PCSX2/bios`, Flatpak `~/.var/app/net.pcsx2.PCSX2/config/PCSX2/bios` | **No hay tabla de hashes.** Escanea todo archivo de 4–8 MiB, lee `romdir`/`ROMVER` y loguea `BIOS Found: <zona> vX.YY(fecha) <serial>` |
| **DuckStation** (PS1) | No estricto (HLE fallback) | **varía por build**: en `duckstation-qt-bin` (AUR) es `~/.config/duckstation/bios`; en builds XDG clásicos `~/.local/share/duckstation/bios`. Verificar con `ls` antes de copiar el archivo | **Sí: MD5 contra tabla embebida** (`src/core/bios.cpp`, `s_image_info_by_hash[]`, 100+ entradas). Hash desconocido → warning `Unknown BIOS hash` |
| **Dolphin** (GC/Wii) | **No** | — | Arranca sin nada. `IPL.bin` es opcional (animación de arranque, menú GC) |
| **PPSSPP** | **No** | — | "PPSSPP simulates the BIOS and the entire internal operating system". Firmware opcional para fuentes/XMB |
| **melonDS** (NDS) | Sí | `bios9.bin` (4 KB), `bios7.bin` (16 KB), `firmware.bin` (128/256/512 KB) | Verifica por **tamaño exacto**; sin hash documentado |
| **Mednafen/Beetle Saturn** | Sí | `sega_101.bin` (JP), `mpr-17933.bin` (NA/EU) | **SHA-256 publicado** en su doc (`sega_101.bin` = `dcfef4b9…b7deac`) |

## 2. Verificación por CLI

La verdad incómoda: **no existe un comando único "verificá el BIOS"**. Hay tres métodos, en orden de fuerza.

**Método 1 — hash contra lista conocida (el más fuerte, no disponible en PCSX2):**
```bash
# ruta VERIFICADA en este host (AUR duckstation-qt-bin):
ls -l ~/.config/duckstation/bios
md5sum ~/.config/duckstation/bios/*.bin
# comparar contra src/core/bios.cpp del repo de DuckStation
sha256sum ~/.config/mednafen/firmware/sega_101.bin   # contra la doc de Mednafen
```

**Método 2 — verificación por efecto (el SSOT para PCSX2):** arrancá el emulador y leé el log. La línea `BIOS Found:` te dice zona, versión y serial reales; eso es lo que el emulador va a usar, no lo que dice el nombre del archivo.
```bash
pcsx2-qt 2>&1 | rg -i "bios found|bios"
# o el emulog del config dir
rg -i "bios found" ~/.config/PCSX2/logs/emulog.txt
```
Pasos: (a) confirmar que dice **Found** y no `BIOS not found`; (b) que la **zona** coincida con la región de tu juego (NTSC-U/NTSC-J/PAL); (c) que el **serial** sea el esperado.

**Método 3 — tamaño como filtro rápido:** PCSX2 solo considera archivos de 4–8 MiB; melonDS exige tamaños exactos. Un archivo de 1 KB o un `.zip` no es BIOS.
```bash
file ~/.config/PCSX2/bios/* && du -h ~/.config/PCSX2/bios/*
```

**Ojo con el "checksum" de PCSX2:** es un XOR de los primeros 4 MiB, **no** un MD5/SHA. No sirve para comparar contra listas de internet. Para PS2 no existe lista oficial de hashes en el repo de PCSX2; las de terceros (RetroBIOS, wikis) no son fuente canónica.

## 3. Formatos de medio — comandos exactos

| Conversión | Herramienta | Comando | ¿Lossless? | Verificar |
|---|---|---|---|---|
| BIN/CUE → CHD (PS1, CD) | `chdman` | `chdman createcd -i game.cue -o game.chd` | Sí | `chdman verify -i game.chd` |
| ISO → CHD (PS2, DVD) | `chdman` | `chdman createdvd -i game.iso -o game.chd` | Sí | `chdman verify -i game.chd` |
| ISO → CHD (PSP) | `chdman` | `chdman createdvd -hs 2048 -i game.iso -o game.chd` | Sí | `chdman verify -i game.chd` |
| ISO/GCZ/WIA → RVZ (GC/Wii) | `dolphin-tool` | `dolphin-tool convert -i game.iso -o game.rvz -f rvz -b 131072 -c zstd -l 5` | Sí **sin** `-s/--scrub` | `dolphin-tool verify -i game.rvz` |
| ISO → CSO (PSP) | `maxcso` | `maxcso game.iso` | Sí (DEFLATE) | PPSSPP lee CSO directo |

**Por qué CHD/RVZ y no ZIP:** son formatos **indexados y verificables**. Un ZIP obliga al emulador a descomprimir; CHD permite acceso aleatorio a sectores, y `chdman verify` te da SHA-1 del contenido. RVZ es lo que Dolphin recomienda por nombre: *"WBFS and CISO are lossy… we recommend RVZ"*.

**Flags que importan:**
* `createdvd` **no** es lo mismo que `createcd`: para discos de DVD (PS2, PSP) el tamaño de sector cambia. Usar el equivocado produce un CHD que el emulador no lee.
* RVZ exige `-b` (block), `-c` (codec) y `-l` (level). Sin los tres, falla.
* `chdman verify` **nunca** con `--fix`: `-f` modifica el archivo de entrada.
* `chdman info -i game.chd` muestra el SHA-1 de datos: guardalo en tu manifiesto de intake.

## 4. Multi-disco (tu caso FF7 y Xenogears)

Un `.m3u` es un archivo de texto con un `.chd` por línea, en orden:
```
Final Fantasy VII (USA) (Disc 1).chd
Final Fantasy VII (USA) (Disc 2).chd
Final Fantasy VII (USA) (Disc 3).chd
```
Se carga el `.m3u`, no los discos. DuckStation y PCSX2 lo soportan. Los save-states quedan asociados al `.m3u`, así que cambiás de disco sin pelear.

## 5. Qué no hacer

- No commitear BIOS ni firmware al repo (copyright + tamaño).
- No asumir que el nombre del archivo dice la región: verificá por efecto (§2).
- No usar `createcd` para un DVD, ni `createdvd` para un CD.
- No usar `--fix` en `chdman verify`.
- No confiar en listas de hashes de PS2 de terceros como si fueran oficiales: PCSX2 no las publica.

## 6. Fuentes (verificadas 2026-11-18)

- PCSX2 `BiosTools.cpp`: https://raw.githubusercontent.com/PCSX2/pcsx2/master/pcsx2/ps2/BiosTools.cpp · Configuration Guide: https://github.com/PCSX2/pcsx2/blob/master/pcsx2/Docs/Configuration_Guide/Configuration_Guide.md
- DuckStation `bios.cpp`: https://raw.githubusercontent.com/stenzek/duckstation/master/src/core/bios.cpp
- chdman (MAME 0.289): https://docs.mamedev.org/tools/chdman.html
- DolphinTool Convert/Verify: https://github.com/dolphin-emu/dolphin/blob/master/Source/Core/DolphinTool/ConvertCommand.cpp · FAQ: https://dolphin-emu.org/docs/faq/
- PPSSPP FAQ: https://www.ppsspp.org/docs/faq/ · maxcso: https://github.com/unknownbrackets/maxcso
- melonDS FAQ: https://melonds.kuribo64.net/faq.php
- Mednafen Saturn: https://mednafen.github.io/documentation/ss.html

**Huecos declarados:** no hay hunk size "recomendado para PS2" en doc oficial (solo PSP documenta `-hs 2048`); el hash-check de melonDS no está documentado; `dolphin-tool verify` valida el RVZ, no prueba bit-identidad contra el ISO origen.
