# Pilot — GPU 16 GB: LLM local primero, ROI de videojuego segundo

Status: Pilot (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Spec: `odd/tasks/arr-stack-videogames.md` S8.
Insumo para una compra futura, no una recomendación de compra. La viabilidad del host *actual* está en `docs/research/games-hardware-viability.md`.

## 1. El marco de la decisión

El pedido fija la prioridad y hay que respetarla: **la GPU se compra por LLM local; el videojuego es ROI secundario.** Eso cambia qué se optimiza. En LLM, 16 GB no se compran para *entrar* — se compran para **ancho de banda**, porque los tokens por segundo son, en primera aproximación, `ancho de banda ÷ bytes del modelo × eficiencia (60–70 %)`. Comprar 16 GB sobre un bus de 128 bits y esperar velocidad es comprar capacidad y recibir lentitud.

**Corolario incómodo:** casi todas las 16 GB nuevas de 2026 son de 128 bits. Estás comprando el bus, no los GB.

## 2. Las opciones reales

Precios de calle en EE. UU. a agosto 2026 (agregador de baja autoridad); en Argentina el número absoluto es materialmente más alto. **Lo que viaja es el ranking, no el dólar.**

| Tarjeta | VRAM / bus | Ancho de banda | Estado | LLM medido (`gemma3:12b`) |
|---|---|---|---|---|
| **RTX 5060 Ti 16 GB** | 16 GB GDDR7, 128-bit | **448 GB/s** | vigente | **47,4 t/s** |
| **RX 9060 XT 16 GB** | 16 GB GDDR6, 128-bit | 322 GB/s | vigente | **30,5 t/s** |
| RX 7600 XT 16 GB | 16 GB GDDR6, 128-bit | 288 GB/s | fin de vida encaminado | ~25 t/s (clase) |
| RTX 4060 Ti 16 GB | 16 GB GDDR6, 128-bit | 288 GB/s | **descontinuada 2025-05** | ~28 t/s (clase) |
| Arc B580 | **12 GB** GDDR6, 192-bit | 456 GB/s | vigente | el más lento del trío en la suite llama.cpp-Vulkan de Phoronix |

**Corrección al planteo inicial: no existe una B580 de 16 GB.** Battlemage trae B570 10 GB y B580 12 GB; no hay 16 GB a la venta. 12 GB es un callejón para 2027.

Los dos t/s están medidos por el mismo tester, mismos modelos. La aritmética los reproduce, que es por qué se puede confiar en el orden: `448 / 14 ≈ 32 → 20–24 t/s` realizados; `322 / 14 ≈ 23 → 14–17 t/s`. Sobre un modelo más chico, sube a los 47 / 30 medidos.

## 3. Qué entra en 16 GB, con los GB en la mano

| Modelo (quant) | Tamaño | ¿Entra? |
|---|---|---|
| 14B Q6_K | ≈ 11,5 GB | sí, cómodo |
| Mistral-Small-24B Q4_K_M | ≈ 14,3 GB | sí |
| **Gemma3-27B Q4_K_M** | ≈ 16,5 GB | **no por poco** — necesita IQ4_XS (~15,2 GB) |
| Qwen3-30B-A3B Q4_K_M | ≈ 18,6 GB | no: sólo offload parcial a CPU |

Ese borde —"27B no entra, 24B sí"— es la línea práctica de 16 GB hoy. Y el host tiene 27 GiB de RAM: el offload parcial existe, pero cada capa en CPU arrastra el mismo déficit de ancho de banda que `games-hardware-viability.md` §1 documenta.

## 4. Las advertencias de Linux que sí muerden

- **CUDA es el único stack donde todo funciona el día uno**: vLLM, exllamav2, TensorRT-LLM, bitsandbytes, flash-attn. Exige el driver propietario de NVIDIA. **NVK/nouveau no da CUDA en absoluto** — es un driver de gaming, con gaps de reclocking y power, no un camino de cómputo.
- **AMD para gaming no es un problema** (RADV de Mesa es excelente). AMD para *cómputo* es ROCm o llama.cpp-Vulkan, y ROCm es una matriz de versiones: verificar `rocminfo` contra el target exacto antes de pagar. El 1,55× de déficit medido contra la 5060 Ti **es** el impuesto ROCm, cuantificado.
- **Intel**: el driver Xe es maduro para juegos; el mundo de cómputo (oneAPI/SYCL/IPEX) es otro camino, y Phoronix midió la B580 última en llama.cpp Vulkan.

## 5. Trampas nombradas

1. **RTX 4060 Ti 16 GB** — descontinuada. 16 GB sobre 288 GB/s es VRAM para *entrar*, no para ir rápido; la promesa mal etiquetada clásica.
2. **Cualquier 16 GB de 128 bits comprada esperando ancho de banda.** La 7600 XT es el caso puro.
3. **AMD cuando el LLM es el uso primario.** Si el LLM es primario, ROCm te va a cobrar el 1,55× de diferencia de las mediciones.
4. **Placa usada sin verificar procedencia de minado** — fuera del marco "nueva en 2026", pero es el elefante de la habitación: por aritmética, una **24 GB usada (clase RTX 3090, 936 GB/s)** le gana a toda 16 GB nueva de esta tabla en tokens-por-peso para LLM. Es inferencia por ancho de banda, no una cotización.

## 6. ROI de videojuego: lo que cada una compra

Para 1080p y 1440p, con el host actual descartado como cuello (la GPU dedicada lo reemplaza):

| Tarjeta | 1080p | 1440p | ¿Y RPCS3/PS4? |
|---|---|---|---|
| RTX 5060 Ti 16 GB | alto >60 fps en todo | con upscaling | PS3 sí; PS4 por título |
| RX 9060 XT 16 GB | alto >60 fps en todo | con upscaling | PS3 sí; PS4 por título |
| RTX 4060 Ti / RX 7600 XT | alto >60 fps | medio + FSR | PS3 sí |
| Arc B580 12 GB | competente | no | PS3 marginal |

**Nota de ROI honesta:** el techo de emulación no lo sube la tarjeta, lo sube RPCS3. Con cualquier tarjeta de esta tabla, **el catálogo de PS3 pasa a ser jugable** — eso es lo que compra el ROI de videojuego, y no es menor: es la generación entera que hoy está cerrada. PS4 sigue siendo experimental en el emulador, no en la placa.

## 7. Veredicto

- **Si el LLM es en serio: RTX 5060 Ti 16 GB.** Maximiza LLM-por-peso aun con el peor precio por GB, porque lo que se compra son tokens por segundo y CUDA no cobra impuesto de stack.
- **Si el gaming es lo primario y el LLM es hobby: RX 9060 XT 16 GB.** Gana gaming-por-peso y pierde la mitad LLM.
- **Nada de 16 GB de 128 bits esperando velocidad**, y nada de 12 GB en 2026.
- **Antes de comprar, arreglar lo gratis:** dual channel confirmado y carve-out UMA en 2 GB (`docs/research/games-hardware-viability.md` §1). Y si el streaming entra en el plan, fijar el dispositivo de encode antes de que exista una dGPU (issue #1660 de Sunshine: exactamente la forma de este host).

## 8. Gaps declarados

- Precios: agregador de EE. UU. de baja autoridad, sin cotización argentina. El ranking por ancho de banda es lo que sostiene el veredicto, no el precio.
- Los t/s son mediciones comunitarias en pares seleccionados, no un barrido exhaustivo.
- La opción 24 GB usada es aritmética de ancho de banda, no una verificación de mercado ni de riesgo de minado.
- ROCm por generación de tarjeta no fue verificado en este host; `rocminfo` es la comprobación previa a cualquier compra AMD para cómputo.
