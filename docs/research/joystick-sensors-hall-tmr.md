# Sticks analógicos — potenciómetro vs Hall vs TMR (guía humana + learning)

Status: Research (`feat/arr-stack-videogames`). Spec: S5 (input).
Corrige y expande `videogames-controllers.md` §§2-3: donde decía "Hall Effect (no drift)" debe decir **resistente al drift por desgaste**; el "driftea a 12-18 meses" no tiene fuente — lo sostenible es mecanismo + 2 M ciclos ALPS. Sin MATERIAL secreto.

## 1. Física en 5 líneas

1. **Potenciómetro (ALPS RKJXV y familia):** un wiper arrastra sobre pista de carbón; el voltaje codifica el ángulo. Desgaste + polvo en el tramo central = el centro se corre → drift. Datasheet: 2.000.000 ciclos por dirección, 10 kΩ, 5 V, 23° por lado (https://tech.alpsalpine.com/e/products/detail/RKJXV122400R/).
2. **Hall:** imán en el eje + chip que mide el campo (fuerza de Lorentz); nada toca nada. Elimina desgaste de pista, **no** el mecánico.
3. **TMR:** sándwich magnético con aislante de pocos átomos; los electrones tunelan y la resistencia cambia con el ángulo. Más señal, menos ruido y menos consumo que Hall (0,1–0,3 mA vs 0,5–2 mA según GuliKit, vía Verge 2025-04-06).
4. Las tres salidas son **analógicas**: la resolución la fija ADC + MCU + firmware + formato del reporte ("depende del muestreo del MCU, no del stick" — GuliKit a Verge).
5. Ninguna arregla resorte, housing, gate, calibración ni la deadzone que aplican firmware/juego.

## 2. Timeline

| Año | Hecho |
|---|---|
| 1994/95 | Sega Saturn **3D Controller** ya usa Hall (stick + gatillos); heredado a Dreamcast 1998 (iFixit: https://www.ifixit.com/News/60702/...) |
| 1996 | N64: **encoder óptico** con engranajes, sin noción de centro (se toma al encender) |
| 1997–2013 | Era potenciómetro: DualShock → PS3/Xbox One/Switch Pro con módulos ALPS RKJXV |
| 2021–22 | GuliKit debuta stick electromagnético (E3 2021); **KingKong 2 Pro** ene-2022 (https://gbatemp.net/review/gulikit-kingkong-2-pro-controller.1976/) |
| 2024-06 | GuliKit anuncia **kits TMR** (Verge 2024-06-13); **PB Tails Crush Defender**, primer mando TMR de producción (claim fabricante, corrobora Neowin 2024-08-03) |
| 2024-10 | GameSir **Tarantula Pro** (TMR) |
| 2025-02 | **8BitDo Ultimate 2** con TMR + ADC 12-bit (Verge 2025-02-25) |
| 2025-04 | Nintendo confirma: Joy-Con 2 **no** es Hall (https://www.nintendolife.com/news/2025/04/...) |
| 2026 | TMR en terceras partes (Ultimate 3E, Wolverine V3 Pro 8K, SCUF TMR, G7 Pro, Cyclone 2); **los tres platform holders siguen en potenciómetro** (joy-stick.net, tablas 2026-10-30/11-05) |

## 3. Tabla comparativa (números medidos gamepadla, no marketing)

| | Potenciómetro | Hall | TMR |
|---|---|---|---|
| Falla que elimina | — | desgaste de pista | desgaste de pista |
| Vida publicada | ALPS 2 M ciclos/dir | nadie publica | nadie publica |
| Drift residual | progresivo (pista) | offset estable de centrado | idem Hall |
| Resolución medida | DualSense 8,0 bit/256 pasos; Edge 7,9 | 2C: 6,8–6,9 bit XInput (113–119) pero **12,0 bit/4096 en Switch-mode BT** | Ultimate 2: 10,5–10,6 bit (1.448–1.552) |
| Latencia medida (2C) | — | 2,5 ms cable / 6 ms dongle / 23,6 ms BT | — |
| Costo | 1× | +centavos | más caro en volúmenes chicos |

## 4. Cuatro mitos desarmados

1. **"Hall/TMR = nunca driftea."** Resorte, housing, imán desalineado, calibración y batería baja también producen drift (reportes r/Switch 2025-04-29, r/OdinHandheld 2023-04-15). Un vendedor TMR advierte que los **imanes del gatillo Xbox** afectan la lectura.
2. **"12-bit ADC = 12 bit de precisión."** XInput declara 16 bit; DualSense entrega **8 bit** por eje en su reporte HID. El mismo 2C da 6,9 bit por dongle y 12,0 en Switch-mode: **el protocolo manda**.
3. **"1000/8000 Hz = menos lag."** Polling ≠ report rate ≠ sampling ≠ latencia; 8K solo acorta la espera entre reportes. Y no arregla D-pad (digital), drift de gatillos (el Edge tiene gatillos Hall y sticks potenciómetro), ni deadzone/curva.
4. **"Más resolución = mejor feel."** Deadzone y curva del firmware pueden anular 3 bit; circularidad/asimetría 4–13 % en todos.

## 5. Recomendación atada al stack (Linux/B550M, SDL2)

- **Hall alcanza** para 2D/multi/cobertura: el 2C elimina el reemplazo por desgaste. Sensor y protocolo no cambian compatibilidad SDL2/XInput.
- **TMR vale la pena** para 3D de precisión (Mario 64/OOT, GC, aim): 6,9 vs 10,5 bit = ~3,5× pasos reales en el mismo XInput. Es LA diferencia comprable medida.
- **DualSense**: por semántica △○×□ y gyro, sabiendo que es potenciómetro de 8 bit.
- **TMR no compra fidelidad**: gates octogonales, triggers con click y tridente N64 son geometría — sigue siendo original/PhobGCC + adaptador (`videogames-controllers.md` §3.1).

## 6. Fuentes y huecos

Medición propia: gamepadla, iFixit, hidusbf (2026-10-30), joy-stick.net (2026-11-10). Claim de fabricante: pbtails, 8bitdo, gamesir, Razer. Sin verificar: serie de fallas de campo TMR (tecnología desde 2024); números gamepadla = unidad única + input manual (indicativos); "10,5 bit en tu host" no medido — testear por efecto con el mismo driver udev/hid de RetroArch. Interferencia del riel magnético Switch 2 con Hall = inferencia de Lumafield, no declaración de Nintendo.
