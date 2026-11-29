# MICROSOFT-DECISION-1-1_AUDIT_2026-11-19

Model: `microsoft/microsoft-decision-1.1` (hermano `microsoft-decision-1`). Fecha: 2026-11-19. Método: `model-audit` v1.0.

## 1. Identidad

- IDs OR: `microsoft/microsoft-decision-1.1-20261117` y `microsoft-decision-1` (sin fecha) [ext: catálogo]. GA 2026-11-17 (el más nuevo de los 4).
- No existe en OpenCode (0 hits "microsoft" en `/inference/v1/models`) — solo vía OpenRouter hoy.

## 2. Procedencia / País

- Proveedor: Microsoft. País: US. [ext por regla]
- Dato distintivo: "construido sobre Gemma 4 26B-A4B de Google, post-entrenado por Microsoft" según catálogo Foundry [ext]: https://ai.azure.com/catalog/models/Microsoft-Decision-1.1, https://learn.microsoft.com/en-us/azure/foundry/foundry-models/how-to/use-foundry-models-microsoft-decision.

## 3. Modalidad

- 1.1: text + image, ctx 32768. 1.0: text solo, ctx 32768.
- El más chico en contexto (32k vs 262k/1M). Enfoque: decisión rápida, no grading de corpus.

## 4. Orientación

- Vendor: clasificación, routing, ranking, grading, decisión binaria. [ext: docs Foundry]
- Si el linaje Gemma 4 26B-A4B se confirma, es el único con linaje open-weight parcial conocido — auditable por fuera.

## 5. Contexto técnico

- Ctx 32768 (ambos). Precio: $0.042/1M in (igual que Jev) — el más barato junto a Jev.
- Sin datos live de OpenCode (no listado); todo OR catálogo. [ext]

## 6. Benchmarks

- AA Decision Index v2: 1.1 = **67.8** (top de los 4 auditados: jev-1.14 66.2, gemini 66.0, gpt-6-luna 60.2); 1.0 = 62.1. [ext: snippet]
- Sin medición propia homelab. Candidato a desafiar al titular en la próxima medición.

## 7. Privacidad / Retención

- Términos Microsoft Foundry + OpenRouter. Nada verificado en vivo — fail-closed. [ext]

## 8. Límites / Región / Costo

- $0.042/1M in (barato). Sin `:free` hoy.
- Ctx 32k: no sirve para grading de contexto largo. Región no declarada. [ext]

## 9. Veredicto ODD

- Qué es: el recién llegado (GA 2026-11-17), barato, mejor score AA del grupo.
- Sirve para: routing/ranking binario rápido y barato donde 32k alcanza; principal retador del titular Jev.
- Riesgo principal: cero medición propia + ausencia en OpenCode + linaje no confirmado en vivo.
- Usalo cuando: quieras el mejor score/price (67.8 a $0.042) y tu estado cabe en 32k.
- No lo uses cuando: necesitas 262k+/multimedia (Gemini), contexto gigante (GPT-Luna), o $0 (solo Jev-free en OpenCode).
- Next: incluirlo primero en la próxima ronda de probes (con autorización fresca) junto a jev-1.14.
