# GPT-6-LUNA-DECISION_AUDIT_2026-11-19

Model: `openai/gpt-6-luna-decisions` (OpenCode ID `gpt-6-luna-decision`). Fecha: 2026-11-19. Método: `model-audit` v1.0.

## 1. Identidad

- OpenCode: `gpt-6-luna-decision`, `canonical_id: openai/gpt-6-luna`, `release_date 2026-09-22` (fecha del modelo base, no de la API). OR: `openai/gpt-6-luna-decisions-20261006` [ext].
- Decisions API: public beta 2026-10-06, GA 2026-10-22 con `gpt-6-luna`. Fuentes: https://openai.com/index/decisions-api/ (2026-10-22) [ext: snippet], guía https://developers.openai.com/api/docs/guides/decisions.

## 2. Procedencia / País

- Proveedor: OpenAI. País: US. [ext por regla] Modelo base `gpt-6-luna`.
- Servido por: OpenCode systemone + OpenRouter decisions.

## 3. Modalidad

- Input: text + imágenes (png/jpeg/webp/gif); JSON soportado según anuncio ("texto/imágenes/JSON") [ext].
- OpenCode: `tools/reasoning false/false`, `temperature/top_p true`, implicit cache `min_tokens: 1024`. Output: decision, billing $0 out.

## 4. Orientación

- Vendor: "~10x más rápido que Responses API", hasta 400 preguntas por llamada [ext: snippet]. Routing, clasificación, grading a escala.
- Menos preguntas por pass que Gemini (400 vs 1000) pero contexto mayor (ver §5).

## 5. Contexto técnico

- Ctx 1050000 (input 922000, output 128000). El más largo de los 4 auditados.
- Precio: $0.10/1M in (>$272k → $0.20 [ext]), cache read $0.01, write 30m $0.125 / 12h $0.25 (OpenCode) — OR dice cache r/w 0 según explorer (drift entre catálogos, verificar por efecto).

## 6. Benchmarks

- AA Decision Index v2: score 60.2 (ficha `openai/gpt-6-luna-decisions`) — por debajo de jev-1.14 (66.2/66), gemini (66.0) y microsoft-1.1 (67.8). [ext: snippet]
- Sin medición propia homelab.

## 7. Privacidad / Retención

- Términos OpenAI + gateway. Zero-retention posible en tiersEnterprise, no en este endpoint público — fail-closed. [ext]

## 8. Límites / Región / Costo

- $0.10/1M in, $0 out. Sin `:free`.
- Región: no declarada en catálogo. [ext]

## 9. Veredicto ODD

- Qué es: el decision de OpenAI sobre el modelo Luna, contexto gigante.
- Sirve para: batch de 400 preguntas con contexto enorme (1M) donde quepa todo el estado.
- Riesgo principal: peor score AA de los 4 (60.2) al mismo precio que Gemini; drift de pricing de caché entre catálogos.
- Usalo cuando: tu routing necesita >262k de contexto o estás en stack OpenAI.
- No lo uses cuando: te basta 262k (jev-1.14/Gemini rinden más por el mismo $0.10) o necesitas free.
