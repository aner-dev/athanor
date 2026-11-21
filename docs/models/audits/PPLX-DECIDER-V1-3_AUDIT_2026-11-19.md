# PPLX-DECIDER-V1-3_AUDIT_2026-11-19

Model: `perplexity/pplx-decider-v1.3:free` (hermanos: `pplx-decider-flash-v1.3:free`, pagos `pplx-decider-v1.3` / `flash-v1.3`). Fecha: 2026-11-19. Método: `model-audit` v1.0. Cierra el gap "sin audit del challenger" (scout T8).

## 1. Identidad

- ID: `perplexity/pplx-decider-v1.3:free`, alias `~perplexity/pplx-decider-latest` [ext]. Release 2026-11-12 [ext: lumofyi]. Tipo `decision`, vía OpenRouter `/api/alpha/decisions` (no existe en OpenCode).
- Open weights: sí, Apache 2.0 [ext: inferencelist.theserverless.dev/providers/perplexity]; full ~27B (~49 GiB VRAM), flash ~8.5 GiB [ext].

## 2. Procedencia / País

- Proveedor: Perplexity. País: US [ext por regla]. Docs: https://docs.perplexity.ai/api-reference/decisions-post, https://openrouter.ai/perplexity.

## 3. Modalidad

- Lee `state` (text, JSON, images) y devuelve respuestas tipadas probabilísticas a 1+ preguntas nombradas en un request (probabilidad de yes en `noul`, etc.). Output: decision, $0.
- Ctx 262144, input text+image (flash idem). Sin audio/video (ahí gana Gemini).

## 4. Orientación

- Decisiones sobre documentos/extracción, tool calling, policy checks, agent security: el caso público son 14 security fixes de agentes con el tier free [ext: fourweekmba 2026-11-13].
- Competidor directo de Jev en routing/clasificación, con la ventaja de pesar 27B abiertos (auditable por fuera).

## 5. Contexto técnico

- Ctx 262144 (igual que jev-1.14). Precio free $0/$0; pago $0.02/1M in (v1.3) y $0.01 (flash), output $0 [ext: inferencelist + fourweekmba].
- Rate limit del free tier OpenRouter (20 rpm observado): 1×429/80 en pacing 3.2s — piso, no techo.

## 6. Benchmarks

- AA Decision Index v2.1: **#7/25, score 70, 289 ms, $68/1M tasks** [ext: https://artificialanalysis.ai/decision-models/pplx-decider-v1-3] — mejor score de todos los auditados (msft-1.1 68, jev-1.14 66, gemini 66, gpt-luna 60.2) y el más barato salvo $0.
- Jev Decision Index 0.4.1 Full 67.67 [ext: systemonemodels.org, otra versión del índice].
- Medición propia homelab (2026-11-19, `docs/research/decision-models-pplx-test.md` §5 — vive en rama `feat/jev` sin mergear, no resuelve en este árbol —, 160 calls $0): 93.8% acuerdo (twin 98.0%, border 86.7%), H→E 4, E→H 0, p50 0.438s/p95 1.051s. Único miss twin = 429, no error.

## 7. Privacidad / Retención

- Términos Perplexity API + OpenRouter. Nada verificado en vivo sobre retención/entrenamiento del free — fail-closed: asumir logueo, sin ZDR, no apto para sensible/secreto. [ext]

## 8. Límites / Región / Costo

- $0 vía `:free` (rate-limited, daily cap [ext]); pago $0.02/$0.01. Región no declarada. Sin presencia en OpenCode (solo OR + directo Perplexity).
- Riesgo operativo: a más volumen, más 429 — el 1.25% medido es piso con pacing.

## 9. Veredicto ODD

- Qué es: el challenger free más fuerte medido (93.8%, +18.8pp vs parallel L8, a 1 ítem del titular).
- Sirve para: routing/clasificación gratis donde Jev-free no llega (fuera de OpenCode) y como fallback-B candidato a re-test.
- Riesgo principal: 429 bajo presión + errores 100% lado unsafe (igual que el titular hoy).
- Usalo cuando: $0 obligatorio y latencia 2x tolerable, o para auditar pesos abiertos.
- No lo uses cuando: necesites 0 nulls (titular 0/0 vs 1/1) o enforcing sin piso de riesgo — umbral de promoción no superado (3/4 ramas).
