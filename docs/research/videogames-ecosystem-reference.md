# Videojuegos — ecosystem research reference (fuentes sinceras)

Status: Research (`feat/arr-stack-videogames`, base `forgejo/main`). Spec: `odd/tasks/arr-stack-videogames.md` S5/S6.
Hermana de `videogames-controllers.md` (veredictos de compra) y de `videogames-sources-index.md` (compuerta R7 para datos/P0-P4). Esta file es **dónde investigar**: sitios y creadores indie perfil nerd-apasionado (retrocompute/specpicks), sin news corporativa con intereses políticos. Sin MATERIAL secreto. Precios en §4 son referencias 2026-11-18 — el monto final vive en `~/finances/purchases/` por regla del harness.

Perfil que entra: mide por sí mismo (latencia, sticks, DAT diffs), declara afiliados, no hostea/linkea ROMs/BIOS, cita fuente primaria. Perfil que no entra: granja SEO/IA, republicador de patch notes sin probar, listicle corporativo (§3).

## 1. Sitios semilla (los que dispararon esta reference)

- **retrocompute.co.uk** — best controllers Batocera/RetroPie 2026. Por qué: testeo propio, sin setup escondido. Ej: https://www.retrocompute.co.uk/best-controller-for-retro-emulation/ (2026-06/10) — Ultimate 2 best overall ~£56, Ultimate 2C best value ~£25, Pro 2 best BT ~£40.
- **specpicks.com** — comparativa 2D vs 3D. Por qué: separa eras (D-pad single-pivot para 16-bit vs hall-effect/XInput para PS2/GC). Ej: https://specpicks.com/reviews/best-controller-pc-retro-emulation-2026 (2026-08-18, upd 2026-09-29) — Pro 2 gana 2D, G7 SE o DualSense para PS2/GC.

## 2. Sitios indie (handoff explorer 2026-11-18, verificado por fetch salvo nota)

| # | Sitio | Cubre | Por qué confiable | Evidencia |
|---|---|---|---|---|
| 1 | retrorgb.com | hardware retro, escalers, MiSTer/FPGA, input lag | Bob publica mediciones propias + roundups semanales | https://retrorgb.com/mister-laggy-lag-tester-for-mister.html (2026-10-26) / week540.html (nov 2026) |
| 2 | gamepadla.com | latencia por mando (botón+stick × USB/dongle/BT) | DB cruda por SKU (Hall/TMR), no listicle | https://gamepadla.com/ (fichas ~2026-11) |
| 3 | retrogamecorps.com | handhelds, RetroArch/EmuDeck paso a paso | ética explícita: no ROMs/BIOS, afiliados declarados | https://www.retrogamecorps.com/about/ |
| 4 | retrohandhelds.gg | handhelds, news/reviews/guías + Discord | comunidad, settings concretos (ROCKNIX/Retroid 2026) | https://retrohandhelds.gg/ |
| 5 | misteraddons.com/blogs/news | MiSTer: SNAC/SNAX, light guns | blog de tienda pero de laboratorio, fija por versión | https://misteraddons.com/blogs/news/saturn-stunner (2026-10-12) |
| 6 | omni-games.info | diffs DAT No-Intro/Redump semana a semana | dice qué cambió ("no dumps removed") | https://omni-games.info/blog_post.php?slug=dat-update-nointro-private-2026-10-17 (2026-10-17) |
| 7 | hiddenpalace.org | protos/dumps, wiki por build date | preservacionistas con trazabilidad | https://hiddenpalace.org/ (releases 2026-11-17) |
| 8 | gamehistory.org (VGHF) | archivo revistas, historia, defensa legal | non-profit 501(c)3 | https://gamehistory.org/5k-magazines/ (2026-09-24) |
| 9 | gamingalexandria.com | scans revistas/manuales, design docs | preservación documental | https://www.gamingalexandria.com/wp/ (2026-10) |
| 10 | gekkio.fi | reverse engineering GB/GBA, d-pad y capacitores | mediciones eléctricas con método (Joonas Javanainen) | https://gekkio.fi/blog/2026/game-boy-advance-d-pad-capacitor-measurements/ (2026-02-07) |
| 11 | nicole.express | arcades raros, teardown propio | ensayo largo | https://nicole.express/2026/cutting-edge-technology.html (2026-11-08) |
| 12 | devblogs oficiales | emulación por core con PRs/benchmarks | escritos por los devs, cero prensa | https://blog.dolphin-emu.org/blog/2026/09/24/dolphin-progress-report-release-2609/ / https://pcsx2.net/blog/ (2.8.0 2026-08-28) / https://ares-emu.net/ (v148 2026-05-30) |

Guías extra citadas en la research: https://thetestedhub.com/guides/best-controller-for-emulators-on-pc/ + https://misteraddons.com/blogs/reviews/retro-bit-sega-saturn-2-4ghz-pro-controller-review + https://www.techradar.com/gaming/retro-bit-sega-saturn-wireless-pro-controller-review + https://www.gamesradar.com/hardware/retro/retro-bit-sega-saturn-pro-controller-review/

## 3. Creadores / cuentas (mismo perfil)

1. **Bob (RetroRGB)** — blog+YT+podcast, Weekly Roundup #540 nov 2026. Filtro MiSTer/escalers.
2. **Russ Crandall (Retro Game Corps)** — YT+blog desde 2020, ética anti-ROM.
3. **Modern Vintage Gamer** — técnica emulación/porting sin hype. Ej: https://www.youtube.com/watch?v=4f1-7c6WX10 (2026-06-01).
4. **WULFF DEN** — handhelds, tier propia (wulffdenhandheldtierlist.com). Ojo: sponsors/afiliados declarados. Ej: https://www.youtube.com/watch?v=rfZIABHvB2Y (2026-03-03).
5. **Nicole Express** — ej: "Composite Video on the NES: Why's it so wobbly?" (2026-07-05).
6. **bo & drx (Hidden Palace)** — podcast con devs de scene. Ej: hiddenpalace.org/Podcasts/Episode_7_-_The_year_of_Spore.
7. **Jotego** — cores arcade FPGA. Caveat: empresa desde 2022 (jotego.es), no hobby suelto.

## 4. Rechazar (no citar como fuente)

- **retroreloaded.net** — granja IA/press-release, reescribe VGHF/podcasts sin primaria (2026-10-05/23).
- **arcadepunks.com** — packs ROM con "News Desk" que republica patch notes sin probar (2026-11-08).
- **videocardz.com / overclock3d.net** — agregadores HW con tags RPCS3/PCSX2, cero medición propia.
- **thegamer.com (Valnet)** — preservación de segunda mano, listicle (2026-01-02).
- **androidauthority.com** — gadget news corporativo, sin profundidad (2026-09-24 netplay Dolphin).
- **divert.stream / simkl.com** — espejos YT con metadata TV: nunca citar como fuente.

## 5. Los 3 joysticks (tabla pegable — MEDIDO 2026-11-18, pendiente checkout)

Cómo leer: AmazonGlobal = USD + shipping + IVA 21% siempre; si pagás ARS con tarjeta sumá percepción 30% (recuperable, evitable en USD propios). Tiendamia = todo incluido ARS. ML = final ARS + garantía local. Lo marcado "patrón/abrir" va a Pendiente (no medido) hasta abrirlo vos con fecha+captura.

### 5.1 8BitDo Ultimate 2C (A1 económica ROI)

- AmazonGlobal (ASIN MEDIDO vía Tiendamia UY b0dnm3vggg): https://www.amazon.com/dp/B0DNM3VGGG
- Tiendamia UY ref: https://tiendamia.com.uy/p/amz/b0dnm3vggg/8bitdo-ultimate-2c-wireless-controller-for-windows-pc-and-android
- Tiendamia AR mismo ASIN (verificar que resuelva): https://tiendamia.com.ar/p/amz/B0DNM3VGGG/8bitdo-ultimate-2c-wireless-controller-for-windows-pc-and-android
- ML: https://www.mercadolibre.com.ar/controlador-inalambrico-8bitdo-verde/p/MLA2006229066 / https://www.mercadolibre.com.ar/8bitdo-ultimate-2c-wireless-color-violeta-controlador-inalambrico-24g-cable-usb-bluetooth/p/MLA46949012
- Locales (snippet 2026-11-18): https://hitgaming.com.ar/productos/8bitdo-ultimate-2c/ ($87.399, 3 cuotas, envío gratis >$80k) / https://soygamerargentina.com/productos/joystick-8bitdo-81hd03-ultimate-2c-mint-16zg2/ ($92.000 / $80.040 efectivo) / https://www.delmundo.ar/joysticks-c1208/8bitdo-ultimate-2c-wireless-controller-for-windows-pc-and-an-p621284 ($86.776 + $18.223 = ~$105k puesto)

### 5.2 8BitDo Ultimate 2 TMR + dock (A2 óptima)

- AmazonGlobal (MEDIDO $59.99 In Stock snippet 2026-11-18): Negro https://www.amazon.com/Ultimate-Wireless-Controller-Joysticks-Switchable-Smartphone/dp/B0DR8V899R / Blanco https://www.amazon.com/Ultimate-Controller-Wireless-Joysticks-Switchable-PC/dp/B0F9YL9FQJ / Clear Blue https://www.amazon.com/Ultimate-Wireless-Controller-Gaming-Joysticks-Console/dp/B0GTYV7BG5
- Tiendamia AR patrón (verificar): https://tiendamia.com.ar/p/amz/B0DR8V899R/8bitdo-ultimate-2-wireless-controller-black — fallback: https://tiendamia.com.ar/search/amazon/8bitdo%20ultimate%202
- ML: sin ficha firme hoy (rate-limit). Señal: https://www.reddit.com/r/Mercadoreddit/comments/1mcvf3k/busco_joystick_8bitdo_ultimate_2_con_base_de_carga/ — abrir: https://listado.mercadolibre.com.ar/8bitdo-ultimate-2

### 5.3 Sony DualSense (complemento PS1/PS2)

- AmazonGlobal (no invento ASIN, ~6 revisiones CFI-ZCT1W): https://www.amazon.com/s?k=Sony+DualSense+Wireless+Controller+White
- Tiendamia AR (existe, 403 al fetch — abrir): https://tiendamia.com.ar/p/mkt/2134156_eba2550b/playstation-5-dualsense-wireless-controller-blue / https://tiendamia.com.ar/search/amazon/playstation
- ML tracker (MEDIDO mediana $136.399, hoy $140.530): https://mejorescompras.com.ar/precio/MLA18010993--sony-playstation-dualsense-joystick-inalambrico-black-cf — fichas: https://listado.mercadolibre.com.ar/dualsense

Hilo decisión real: https://www.reddit.com/r/RetroArch/comments/1ioecfh/best_controller_for_console_emulation_xbox/

## 6. Gaps y fixes (del explorer, para no perder)

- **Redump mudó:** `redump.org` obsoleto → `redump.info` (foro forum.redump.info/viewtopic.php?p=117559, cobertura RetroRGB 2026-06-23). `videogames-sources-index.md:27` no lleva dominio — fix pendiente, no fuente nueva.
- **No verificado por fetch:** tcrf.net (403), misterfpga.org (403), obscurehandhelds.com (DNS), datomatic.no-intro.org (JS) — sí verificado por búsqueda (DATs 2026-10-28/29).
- **mamedev.org:** portada con "migración a Rust + revisión PRs por IA" sin fecha — tono de inocentada anual, no citar como hecho sin fechar.
- **Sin solape nuevo:** DAT/MAME ya están en `videogames-sources-index.md:26-28,78`; misteraddons/misterfpga ya citados en `videogames-controllers.md:69,74`; `videogames-lane.md` no contiene URLs (0 matches) — todo §2 es dominio distinto.
