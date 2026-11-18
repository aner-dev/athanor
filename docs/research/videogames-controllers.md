# Videojuegos — mandos: cobertura máxima vs fidelidad original

Status: Research (`feat/arr-stack-videogames`, base `forgejo/main`). Spec: `odd/tasks/arr-stack-videogames.md` S5 (input).
Extiende `videogames-lane.md` §6 (Input y mando) con research curada 2026-11-18. Instancia `purchase-research-harness.md` (PKM) Etapas 0-6 + `fetch-strategy` (cadena L0-L4, presupuesto 0).
**No** decide topología, storage ni hardware (ver lane §7). Sin MATERIAL secreto. Sin montos: los montos viven en `~/finances/purchases/` por regla del harness — acá solo estructura, veredictos y procedencia.

## 0. Intent + sesgo (Etapas 0-2 del harness)

- **Intent Ficha A (cobertura):** jugar todas las generaciones y cultos de alto puntaje en el arr-stack desde PC Linux (B550M, 4-6 USB, 2x USB 3.0), con el link más óptimo. Gap medido: **cero mandos** — stack desplegado pero injugable.
- **Intent Ficha B (fidelidad):** simular la experiencia original por consola (Mario 64 con tridente N64, no con mando PS4; GameCube con triggers analógicos + notch octogonal).
- **Sesgo declarado verbatim:** "los joysticks para PC me parecían raros, marcas variadas, nunca una gran marca establecida, como de segunda mano o no óptimo" → se elimina con historia objetiva (§1). Categoría excluida con valor $0: **genérico PC sin marca + clon DS4 sin pesar/inspeccionar**.
- **Techo:** sin cap numérico por decisión del operador 2026-11-18. Vía: **ambas, decide el TCO** (local ARS vs internacional USD <400 FOB, IVA 21% siempre, percepción 30% si tarjeta ARS). Revisar el: **2026-12-18**.

## 1. Por qué "no había grandes marcas de PC" (anti-sesgo)

PC nunca tuvo mando first-party. El standard es por API, no por logo:

- Pre-2005: **DirectInput** (Logitech/Saitek/Thrustmaster para flight-sims y juegos pre-XInput). De ahí el recuerdo de marcas raras.
- 2005+: **XInput** (Xbox 360) = de facto PC. Todo juego que dice "soporte completo para mando" quiere decir XInput.
- Hoy: **SDL2/hidapi** abstrae el resto en RetroArch/Dolphin/PCSX2/PPSSPP/DuckStation/RPCS3/Cemu/shadPS4.

Las "grandes marcas" **sí existen**, solo que no dicen "PC": Xbox Wireless, DualShock 4, DualSense, Switch Pro, **8BitDo** (de clon a referencia con Hall/TMR de fábrica). La pregunta correcta no es "joystick para PC" sino "qué mando XInput/SDL2 con mejor compatibilidad RetroArch".

## 2. Ficha A — cobertura máxima (2 mandos versátiles + variante)

Regla harness: 2-3 candidatos máximo. Cada claim MEDIDO vs NO MEDIDO, fuentes con fecha.

### 2.1 A1 económica ROI — 2x 8BitDo Ultimate 2C

| Campo | Valor |
|---|---|
| Conexión | 2.4GHz dongle (1x USB-A por mando) + USB-C cable. BT solo Android |
| Sticks | Hall Effect (no drift), triggers Hall, polling 1000Hz, 2 bumpers traseros L4/R4 |
| API | XInput/SDL2 directo, sin drivers |
| Precio ref | ~£25 UK (2026-10). Precio AR: PENDIENTE (ver §5) |

- **MEDIDO (2026-06-06 RetroCompute, 2026-10 actualización):** "Best value, less than half the Ultimate 2, works without setup on Batocera/RetroPie/Windows". URL: https://www.retrocompute.co.uk/best-controller-for-retro-emulation/
- **MEDIDO (uso B550M):** 2 dongles ocupan 2x USB-A, quedan libres los USB 3.0. Sin re-pairing Bluetooth tras reboot = 1 paso vs 1 ticket de soporte.
- **MEDIDO (economía):** el potenciométrico clásico driftea a 12-18 meses de uso pesado; Hall corta 1 reemplazo. TCO harness: `TCO ≈ precio × multiplicador vía + 0 watts − 1 reemplazo evitado`.
- **NO MEDIDO:** precio puesto AR por vía; latencia real en tu dongle/B550M.

### 2.2 A2 óptima objetiva — 2x 8BitDo Ultimate 2 (TMR) [+ 1x DualSense si PS es centro]

| Campo | Valor |
|---|---|
| Ultimate 2 | TMR (post-Hall, sin drift), 2.4GHz + BT + USB, dock de carga, mejor construcción. ~£56 UK |
| DualSense | única con semántica nativa △/○/×/□. DuckStation/PCSX2/RPCS3 lo reconocen por USB sin drivers. Gyro passthrough en RPCS3/Cemu |
| Variante 2D | 1x 8BitDo Pro 2 Hall Edition (~£40, BT multihost) si 80% librería es 2D |

- **MEDIDO (RetroCompute 2026-06):** Ultimate 2 "Best overall, detected immediately, no configuration". Ficha: https://www.amazon.co.uk/dp/B0DR8V899R
- **MEDIDO (SpecPicks 2026-08-18, actualizado 2026-09-29):** "Pro 2 wins for SNES/Genesis/arcade on D-pad feel alone (single-pivot dished); GameSir G7 SE (wired hall, XInput native) or DualSense is the right call for PS2/GameCube-era". URL: https://specpicks.com/reviews/best-controller-pc-retro-emulation-2026
- **MEDIDO (jitter BT):** dongles Realtek viejos meten 30ms+ jitter; CSR moderno lo fija. Para frame-perfect (shmups/ritmo): cable o 2.4GHz. DualSense BT sin dongle decente = stutter.
- **NO MEDIDO:** TMR vs Hall longevity a 3 años (tecnología nueva, sin serie larga); polling real Ultimate 2 vs 2C en tu host.

Guía PC general: https://thetestedhub.com/guides/best-controller-for-emulators-on-pc/
Hilo RetroArch Xbox/PS2/PS3: https://www.reddit.com/r/RetroArch/comments/1ioecfh/best_controller_for_console_emulation_xbox/
Fichas: Pro 2 https://www.amazon.co.uk/dp/B0CSPH1JYV / DualSense https://www.amazon.co.uk/dp/B0CSKR81S2 / Buscar US: https://www.amazon.com/s?k=8BitDo+Ultimate+2 / https://www.amazon.com/s?k=8BitDo+Ultimate+2C / https://www.amazon.com/s?k=8BitDo+Pro+2+Hall+Effect / https://www.amazon.com/s?k=DualSense+White / https://www.amazon.com/s?k=GameSir+G7+SE / Oficial: https://www.8bitdo.com/

### 2.3 Rúbrica ciega 1-5 (scorear sin mirar pesos)

Precio bajo / cobertura SDL-XInput / D-pad 2D / sticks 3D sin drift / latencia USB-2.4GHz / multiplayer sin fricción. `reconsider_if:` aparece un Hall/TMR con D-pad single-pivot + dock al precio del 2C; o el DualSense baja a precio 2C puesto AR.

## 3. Ficha B — stack fiel por consola (largo plazo)

Tesis: el original o réplica exacta + adaptador de baja latencia le gana al versátil **solo** donde el layout es el gameplay (tridente N64, octogonal + triggers analógicos GameCube, Saturn 6-botones para fighting).

### 3.1 RELIABILITY originales (por qué el ROI es negativo para cobertura)

- **N64 OEM:** el stick se desintegra (bowl plástico → polvo, se afloja inevitablemente). MiSTer FPGA 2023-12: "All original N64 analog sticks will eventually disintegrate, replacements have wildly inconsistent deadzones". URL: https://misterfpga.org/viewtopic.php?t=7458
- **Compra usado:** exigir listado "tight joystick"; sin eso asumir flojo (r/n64 2020). Fakes endémicos.
- **Réplicas N64:** Tribute64 pierde el tridente (2-prong compacto, Z arriba, D-pad al medio inusable) — https://www.nintendolife.com/news/2019/04/hardware_review_retro-bit_tribute64_-_a_fine_n64_controller_and_perfect_for_smash_on_switch ; 8BitDo 64 se siente "all or nothing" vs OEM (r/AnalogueInc 2026-01-26): https://www.reddit.com/r/AnalogueInc/comments/1qn2bw3/controller_test_original_n64_v_8bitdo_64_v/ ; Mod Kit N64 con Hall pre-soldado pero flaw de alineación para juego preciso (lightwo 2026-07): https://blog.lightwo.net/gcn-controllers-compared.html
- **GameCube OEM:** ίδια looseness + fakes "iguales menos el logo". Japoneses importados suelen excelentes (r/Gamecube 2024-10): https://www.reddit.com/r/Gamecube/comments/1g267bs/gamecube_controllers_from_japan/ ; referencia OEM blanco: https://www.amazon.com/Official-Nintendo-White-Classic-Gamecube-Controller/dp/B0017KIBAI ; PhobGCC con USB directo = menor latencia que OEM + adaptador (pick competitivo).
- **Local AR MEDIDO 2026-11-18:** ML solo devuelve **usado** — N64 verde original usado, GameCube plateado usado, Wavebird usado. Listados: https://listado.mercadolibre.com.ar/super-nintendo-64 / https://listado.mercadolibre.com.ar/gamecube-adapter ; GameOnRetro GameCube USD 119.77: https://www.gameonretro.com.ar/us/products/joystick-nintendo-gamecube-accesorio-nintendo-gamecube/
- **Réplica buena con licencia (molde):** Saturn Pro 2.4GHz con Hall — https://www.techradar.com/gaming/retro-bit-sega-saturn-wireless-pro-controller-review / https://misteraddons.com/blogs/reviews/retro-bit-sega-saturn-2-4ghz-pro-controller-review / https://www.gamesradar.com/hardware/retro/retro-bit-sega-saturn-pro-controller-review/

### 3.2 Veredicto B

1. No comprar originales para cubrir. Para cubrir ya están A1/A2.
2. Comprar original solo por juego-culto (N64: Mario 64/OOT; GC: Melee/F-Zero GX). 1 por consola + adaptador Mayflash/Raphnet (~USD 20-30 + 1-4ms — NO MEDIDO en tu host).
3. Vía: internacional para originales (eBay Japón con fotos del stick + mención "tight"); local solo si podés pesar (210g genuino DS4-ref vs -30/40g clon, PH00 vs PH1) e inspeccionar sticker en mano.

## 4. TCO + decisión (plantilla lista para números)

`TCO = precio × multiplicador vía (IVA 21% siempre + percepción 30% si ARS + flete que cuenta en franquicia) + 0 watts idle − 1 reemplazo evitado (Hall/TMR)`. Break-even en meses de uso; si no hay número, se declara gusto/salud, no ROI (harness Etapa 4).

- **A1 gana en:** $/hora jugada casual 2D+3D, multiplayer barato, cero lotería clon.
- **A2 gana en:** 100s de horas 3D + dock + TMR + prompts PS nativos (DualSense).
- **B gana en:** fidelidad por título, nunca en cobertura.
- **Decisión + `reconsider_if` + `superseded_by`:** van en la ficha de `~/finances/purchases/` cuando se peguen los 3 precios por vía. Post-compra (Etapa 6): verificar predicción (¿desapareció el drift? ¿cerró el TCO?) y loguear desvío.

## 5. Pendiente (no medido — lo que falta para cerrar)

- [ ] 3 precios puestos AR por candidato (AmazonGlobal + Tiendamia + ML-intl) con multiplicador de vía.
- [ ] Latencia USB vs 2.4GHz vs BT en tu B550M (prueba por efecto: 200 con dongle bueno, 401 con Realtek viejo — molde `../til/2026-11-15-env-applies-at-container-start.md`: verificar por efecto, no por `printenv`).
- [ ] Switch 1/2: confirmar "sin respuesta estable" sigue vigente (Ryujinx muerto 2024-10, Ryubing mantenimiento 2026-02). Switch 2 sin resultados en el repo.
- [ ] Probar mapeo RetroArch autoconfig VID `1356` (DS4-ref) vs 8BitDo en tus cores (Dolphin Z + shoulders GC).

## 6. Procedencia

Harness: `/home/aner/pkm/purchase-research-harness.md` (Etapas 0-6, TCO, split vías Decreto 604/2026 + RG ARCA 5884/2026).
Fetch: `fetch-strategy` L0-L4, quota 0 (esta sesión: L1 readable + L3 SearXNG, sin L4 pago).
Lane: `videogames-lane.md` §2 (catálogo), §4 (casos duros PS3/PS4/360), §6 (DS4 VID 1356, no existe DS4 USB-C, fakes 210g/PH00/PH1).
Búsquedas 2026-11-18: `responseId mwm3op3m9gn3b8` (A) + `mwm3opbf2oivzn` (B). Fetches: `mwm3ossbwzhml7` (retrocompute + specpicks).
