# Jev alternatives ROI — decision-models free/casi-free vs jev-1.13-free

Header: medir ROI objetivo (accuracy, costo, latencia, disponibilidad) de decision-models tipo jev en OpenRouter :free/casi-free vs titular jev-1.13-free (opencode GO), y decidir si hay alternativa superior. Termina en `docs/research/jev-alternatives-roi.md`.

## Specs

- S1: "jev es muy famoso, pero cada vez salen MAS decision models." — relevar candidatos jev-like actuales.
- S2: "tengo openrouter API key, lo que significa que tengo acceso a todos los 'jev-like' models que estan 100% free o no cuestan casi nada!" — usar solo :free o costo ~0 vía OpenRouter (+ titular GO).
- S3: "es posible hacer una reserach y measurement objetivo del ROI de cada uno y compararlo frente a jev free de opencode GO?" — medición objetiva con método fechado, no claims de catálogo.
- S4: "quiza debemos planear otras alternativas a el que son suiperiores, o no." — veredicto titular/fallback por evidencia, sin swap prematuro.
- S5: "esto tiene que terminar en docs/research/.md" — entrega: `docs/research/jev-alternatives-roi.md` con VERIFIED/INFERRED/OPEN.

## Tasks

- [ ] T1 — Relevamiento candidatos (route: delegated-explore ya hecho mw9il0lc + inline verificación). S1/S2. Evidencia: lista :free + pagados comparadores.
- [ ] T2 — Diseño método ROI (route: inline). S3. Define N, dataset (twin A/B + borderline), métricas (acuerdo, hard->easy=0 tolerancia, p50 latencia, costo/call vía usage.cost, 429 rate, $/hora-espera). Criterio: reutilizar L2 rubric de jev-vs-drex.
- [ ] T3 — Probes + medición (route: delegated-direct, requiere autorización remota explícita). S2/S3. Corre N calls por modelo vía POST /api/alpha/decisions, guarda en /tmp efímero + resume en research doc.
- [ ] T4 — Redacción `docs/research/jev-alternatives-roi.md` (route: inline, 1 archivo). S5. Formato heredado de jev-vs-drex-routing.md §§1-6 + tabla ROI + veredicto.
- [ ] T5 — Cierre ODD (route: inline). S4. Veredicto titular/fallback, next steps, log.

## Log

- L1 (request verbatim): "jev es muy famoso, pero cada vez salen MAS decision models. y tengo openrouter API key, lo que significa que tengo acceso a todos los 'jev-like' models que estan 100% free o no cuestan casi nada! es posible hacer una reserach y measurement objetivo del ROI de cada uno y compararlo frente a jev free de opencode GO? quiza debemos planear otras alternativas a el que son suiperiores, o no. esto tiene que terminar en docs/research/.md"
- L2: exploración delegada mw9il0lc (mapping trigger: >1 read batch). Hallazgos: jev-1.13-free es classifier SystemOne (opencode GO, browser UA, 5s timeout); costo repo usa cost=R*(c*cache_read+(1-c)*prompt)+completion con c=92.6% R=19:1 (llm-usage-tracking.md); shadow log 19 líneas degenerado (18 hard/1 easy); T4 target docs/research/jev-decision-models-analysis.md nunca existió; candidatos :free (parallel/decisions-fast:free $0 verificado hoy; resto dated 2026-10-22).
- L3: TDD off — research doc, sin runner. Checks: verificación funcional (probes con HTTP 200, costos medidos, sin secretos en repo), no RED/GREEN.
- L4: Delivery forecast <400 líneas authored (1 doc + este task file) → estrategia single-pr, ask-on-risk default. Riesgo: ninguno en tracking; T3 remoto requiere autorización explícita (destino/operación/credencial) — BLOQUEADO hasta autorización.

## Estado

- Progreso: T1 parcial (relevamiento inicial del explorer), T2-T5 pendientes.
- Bloqueador: autorización remota para T3 (ver preguntas al usuario). Sin probes hasta entonces.
- Next: responder preguntas → T2 método → T3 probes → T4 doc.
- L5 (autorización 2026-11-09): probes remotos SÍ autorizados (OpenRouter /api/alpha/decisions + GO systemone, keys existentes sin imprimir, ~100-200 calls/modelo); alcance :free + casi-free; ROI balanceado (acuerdo, p50, costo/call, 429, $/hora-espera); N completo 50+30.
- L6 (T2 método): dataset 50 twin (20 easy/30 hard, rúbrica L2 jev-vs-drex) + 30 borderline ambiguos; interleaved, timeout 30s, single attempt, fail-open; métricas por modelo: acuerdo%, hard->easy (meta 0), easy->hard, null/429, p50 latencia, costo/call vía usage.cost, conversión $/hora-espera (economics doc mandatory); liveness check primero, muertos excluidos con nota OPEN.
- L7 (T3 liveness 2026-11-09): GO jev-1.13-free 200 cost 0 billing_source free; parallel/decisions-fast:free 200 cost 0; baseten/mammoth-1:free + elephant-1:free 404 (free retirado, usar slug pago); inception/mercury-decide:free 404 sin endpoints (retirado); respan/span-01-lite:free 400 (solo acepta noul, no drop-in choice); nace-ai/drex-max + morph/reflex + typesafe/jev-1.13 403 (key limit $10/$10 excedido — casi-free no medible hoy, vale medición drex $0.00000918/call de jev-vs-drex). Full run vivo: 2 modelos x 80 ítems.
- L8 (T3 full 2026-11-09, 160 calls): jev 92.5% (50/50 twin, 24/30 border, 3H->E low-conf, 3E->H high-conf, p50 0.278s, $0, 0 null/429); parallel 75.0% (42/50 twin con 7H->E+1x504, 18/30 border, 16H->E, 2 null, p50 0.726s, $0). Inter-model 65/80. Veredicto: titular stays Jev; parallel descartado (falla obvios); fallback B sigue Drex ($0.00000918/call 2026-10-29, hoy 403 por key limit $10/$10). Raw /tmp/jev-roi/ efímero, números en docs/research/jev-alternatives-roi.md §§1-6.
- L9 (evidencia): work-unit commit 6b7aca72 (100 líneas: research 64 + task 36) en feat/jev. T5 cierra.
