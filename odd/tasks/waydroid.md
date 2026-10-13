# ODD Foundation: waydroid (feat/waydroid) — research curation

**Status:** DRAFT checklist — must be reviewed SI O SI in the `feat/waydroid` worktree before any install/manifest is written.
**Authorized by:** user 2026-10-13 (save curated deep-research now, execute later; quedan features antes que esta).
**Scope:** research curation only. No installs, no kernel changes, no GApps/Magisk patching, no secrets values in this file.
**Normative refs:** `docs/conventions/tooling-mise.md` (rg/fd/sd), homelab `AGENTS.md` operating boundaries (worktrees human-only, ask before destructive, stay inside repo).

## Mandatory gate for the future worktree

The coordinator of the `feat/waydroid` ODD MUST read this file first and resolve all items marked [UNDECIDED] to DECIDED before touching the host (kernel modules, Waydroid init, Cage session, Magisk/Kitsune).
An UNDECIDED item blocks its dependent step. Re-verify all 2025-2026 sources at execution time — bypass ecosystem churns fast.

## Verdict snapshot (research, not tested in this repo)

- Celular sigue siendo *unskippable constraint* para fintech (Takenos/Belo/Binance) HOY. Waydroid sirve para Android genérico en PC, no como reemplazo del celular para banca.
- Causa raíz: Play Integrity (DEVICE/STRONG) + detección root/emulador + falta de atestación hardware en contenedor. Reporte XDA 4765590: con ReZygisk + PIF + TrickyStore + TrickyAddon en Waydroid solo pasa BASIC, no los 3 niveles.
- Comunidad bancaria: "extremely picky", la mayoría falla aun con Play Services; solo casos puntuales (SecureGo Plus) reportados OK. Sin lista amplia de bancos OK en Waydroid/Anbox.
- Estrategia 100% local / sin costo recurrente del usuario: priorizar web (Binance web) + scrcpy-espejo como puente, no burnear tiempo en evasión hasta tener ingresos estables.
- Anbox archivado; Waydroid es el mejor camino Linux 2025 (linuxtoday 2025-07-19). X11 sigue vía Cage nested-Wayland (ArchWiki vigente).

## Tabla resumen (curada de esta sesión)

| App | Viabilidad Waydroid | Mecanismo detección provável | Alternativa recomendada |
|-----|---------------------|------------------------------|--------------------------|
| Takenos | Baja / no probada — esperar FAIL | Play Integrity DEVICE/STRONG + root/emulador (patrón fintech, sin ToS verificada en este pass) | Web si existe + celular físico; no evadir |
| Belo | Baja / no probada — esperar FAIL | Idem + Play Services; docs solo confirman red BNB Chain, no política emulador | Web/Help-center flow + celular; evaluar web completa en worktree |
| Binance | Media-Baja en app / Alta en web | Play Integrity + root/emulador en app; web evita el problema | Binance web como camino primario; app solo si web no cubre P2P/withdraw |

> Gap explícito: no se verificó ToS/FAQ oficial de Takenos/Belo/Binance prohibiendo emulador en este pass. Queda [UNDECIDED] para el worktree con source_check.

## Bloque A — billing/payment constraints [UNDECIDED en detalle]

- Detección estándar Android: `su` paths, Build.PRODUCT sdk/emulator, SafetyNet→Play Integrity 3 niveles (BASIC/DEVICE/STRONG), ADB, sensores virtuales (fuente: stackademic root/emulator guide + droidwin PIF guide + PrivSec banking-compat #342).
- Bypass en Waydroid: MagiskOnWaydroid-Revived (fork revive, pide Magisk Delta; Zygisk sin ETA en ese fork), nitanmarcel/waydroid-magisk (root+zygisk+módulos, solo Kitsune Mask Canary), mistrmochov/WaydroidSU (fork Kitsune + fork moderno MagiskForWaydroid), módulos PIF / TrickyStore / Shamiko / ZygiskNext / LSPosed.
- Tasa éxito reportada: BAJA para banca. XDA 4765590 = solo BASIC con stack completo. droidwin advierte endurecimiento Android 13+. PrivSec: si el banco exige MEETS_DEVICE/STRONG_INTEGRITY no hay solución de usuario — contactar al banco.
- Postura oficial fintech: NO VERIFICADA en este pass (buscar ToS/FAQ/comms en worktree). No asumir prohibición ni permiso.
- Binance web: vía de escape principal. Pendiente mapear qué ops exigen app obligatoria (P2P, withdraw, KYC, 2FA) [UNDECIDED].

## Bloque B — Waydroid en Xorg/Arch [DRAFT guide, re-verificar]

- Estado 2025-2026: Waydroid solo corre en sesión Wayland; en X11 usar nested session. Cage sigue siendo el estándar (ArchWiki + hadow.fr guide + 1999AZZAR/use-waydroid-on-x11 + discusión CachyOS XFCE/X11 #2437).
- Cadena: `CachyOS/XFCE → X11 → Cage → Wayland → Waydroid → LineageOS 20 / Android 13 → GApps` (probado en Celeron N4020 + 4GB según #2437).
- Deps sesión gráfica: `python-pyclip` + `xclip` (X11) o `wl-clipboard` (Wayland) según ArchWiki.
- Compositores: script `waydroid-session.sh` con `WAYDROID_COMPOSITOR:-cage`, override `WAYDROID_COMPOSITOR=weston`; Cage más estable en suspend/resume para varios setups (install.sh 1999AZZAR).
- Kernel Arch: se necesitan `binder` + `ashmem` — forma de instalación en Arch RE-VERIFICAR en worktree contra ArchWiki vigente (custom vs repos oficiales cambió en el tiempo, no queda fijado aquí).
- Riesgos: Cage + Nvidia 1070 + xserver en Arch reporta pantalla vacía / `Failed to bind socket @/tmp/.X11-unix/X0` + `GL_INVALID_OPERATION` (cage-kiosk/cage #441). Rendimiento/estabilidad/suspend-resume en Arch+Xorg queda [UNDECIDED] para prueba local L1-L4.
- Guía despliegue concreta NO cerrada: el worktree debe producir comandos exactos + script inicio/parada fiable solo tras leer ArchWiki + hadow.fr + 1999AZZAR al día de ejecución.

## Bloque C — alternativas [curado parcial]

- Anbox archivado → descartado; Waydroid lo reemplaza como mejor opción nativa (linuxtoday 2025-07-19).
- Evaluar en worktree: redroid, Genymotion, Android Studio Emulator, scrcpy (espejo, no ejecución nativa — útil como puente celular→PC sin evasión).
- Ninguna alternativa ofrece ventaja probada de evasión para banca en esta data; reporte HN: "no success with either Anbox or Waydroid for banking". Factually: sin lista amplia de bancos OK, solo éxitos puntuales.
- Servidor headless + streaming: posible técnicamente, latencia/UX sin medir [UNDECIDED]; choca con sesgo 100% local / sin costo del usuario si implica nube.

## Bloque D — estrategia freelancer sin ingresos estables [propuesta, no decidida]

1. No pelear contra Play Integrity STRONG hoy: costo-tiempo alto, churn mensual (keybox/prints), riesgo de baneo/cierre fintech. Celular físico = constraint.
2. Camino PC-first realista: Binance/Belo/Takenos web donde cubra + scrcpy para lo que exija app, todo local y sin suscripción.
3. Comparar Takenos/Belo/Brubank/Lemon por integración PC (web/API) en worktree [UNDECIDED].
4. Buscar fintech con API o web completa [UNDECIDED] — ninguna confirmada en este pass.

## Plan de acción para feat/waydroid (priorizado)

1. [UNDECIDED] source_check ToS/FAQ Takenos/Belo/Binance + matriz web-vs-app (qué exige app).
2. [UNDECIDED] Re-leer ArchWiki Waydroid + hadow.fr + 1999AZZAR al día + fijar binder/ashmem en Arch actual.
3. [UNDECIDED] Spike L1-L4 local: Cage nested + Waydroid + GApps sin Magisk; medir boot, render, suspend/resume, Nvidia si aplica.
4. [UNDECIDED] Solo si 1-3 pasan: spike aislado Kitsune/WaydroidSU + PIF/TrickyStore con-test app no-bancaria; registrar nivel Integrity alcanzado (BASIC/DEVICE/STRONG).
5. [UNDECIDED] Decidir GO/NOGO fintech en Waydroid; si NOGO, cerrar con scrcpy+web como arquitectura oficial.

## Fuentes (URLs verificadas en esta sesión, re-verificar en worktree)

- ArchWiki Waydroid: https://wiki.archlinux.org/title/Waydroid
- 1999AZZAR/use-waydroid-on-x11: https://github.com/1999AZZAR/use-waydroid-on-x11 ( + install.sh raw)
- hadow.fr Arch Waydroid guide: https://hadow.fr/blog/archlinux-waydroid-installation-guide.html
- CachyOS XFCE/X11 + Cage discusión: https://github.com/waydroid/waydroid/discussions/2437
- cage-kiosk/cage #441 (Nvidia+X11 socket/GL): https://github.com/cage-kiosk/cage/issues/441
- XDA Play Integrity 3 niveles en Waydroid (solo BASIC): https://xdaforums.com/t/closed-issue-with-google-play-integrity-3-levels-on-waydroid-ubuntu-22-04.4765590/
- XDA Magisk oficial en Waydroid (preguntas init/bootanim): https://xdaforums.com/t/question-installation-issues-of-official-magisk-on-waydroid.4752116/
- waydroid/waydroid #182 (Magisk/SafetyNet): https://github.com/waydroid/waydroid/issues/182
- MagiskOnWaydroid-Revived: https://github.com/Yuu-DevID/MagiskOnWaydroid-Revived
- nitanmarcel/waydroid-magisk: https://github.com/nitanmarcel/waydroid-magisk?tab=readme-ov-file
- mistrmochov/WaydroidSU: https://github.com/mistrmochov/WaydroidSU
- KillaKev/PlayIntegrityFix_KOWX712: https://github.com/KillaKev/PlayIntegrityFix_KOWX712
- DroidWin PIF Android 13+: https://droidwin.com/how-to-pass-play-integrity-in-new-android-13-checks/
- PrivSec banking-compat #342: https://github.com/PrivSec-dev/banking-apps-compat-report/issues/342
- stackademic root/emulator detect: https://blog.stackademic.com/root-jailbreak-emulator-how-to-detect-and-block-them-in-your-android-app-187c1aa9b134
- waydroid #1802 (app banking pantalla logo): https://github.com/waydroid/waydroid/issues/1802
- HN banking Anbox/Waydroid sin éxito: https://news.ycombinator.com/item?id=28619500
- factually bank-apps Waydroid/Anbox: https://factually.co/fact-checks/electronics-tech/consumer-bank-apps-compatible-with-waydroid-anbox-community-tested-fe29ad
- linuxtoday Waydroid reemplaza Anbox: https://www.linuxtoday.com/blog/with-waydroid-it-is-easy-to-run-android-apps-on-linux-now/
- Belo Help BNB Chain: https://help.belo.app/en/articles/8391652-bnb-chain-the-blockchain-created-by-binance
- telegra.ph FIX Strong Integrity: https://telegra.ph/FIX-Strong-Integrity-and-Certified-Device-09-03
- XDA Magisk+Tricky Device sin Basic: https://xdaforums.com/t/magisk-tricky-store-device-integrity-but-no-basic-integrity.4778168/

## Next step (not this file)

Flow `feat/waydroid` resuelve los 5 [UNDECIDED] de arriba en orden, con evidencias y sin mutar host hasta DECIDED. Si el usuario adelanta Bugs/features antes, este archivo espera sin bloquear.
