# ROI de decision-models free/casi-free vs jev-1.13-free

Date: 2026-11-09. Context: ODD `odd/tasks/jev-alternatives-roi.md`. Titular: `jev-1.13-free` vía GO key (costo 0).
Alcance autorizado: `:free` + casi-free, ROI balanceado (acuerdo, p50, costo/call, 429, $/hora-espera), N completo 50+30.
All claims tagged **VERIFIED** (primary source + URL o probe propio), **INFERRED**, o **OPEN** (needs a probe).

## 1. Candidatos y liveness (VERIFIED, probes propios 2026-11-09)

| Modelo | Ruta | Liveness "hi, how are you doing?" | Estado |
|---|---|---|---|
| `jev-1.13-free` (titular) | GO `POST /inference/systemone/v1/systemone` (browser UA) | 200, `easy` conf 1.0, 0.323s, `usage.cost=0`, `billing_source: free` | vivo |
| `parallel/decisions-fast:free` | OR `POST /api/alpha/decisions` | 200, `easy` conf 0.995, 1.035s, `usage.cost=0` | vivo |
| `baseten/mammoth-1:free` | OR decisions | 404 "unavailable for free, use `baseten/mammoth-1`" | retirado :free |
| `baseten/elephant-1:free` | OR decisions | 404 "unavailable for free, use `baseten/elephant-1`" | retirado :free |
| `inception/mercury-decide:free` | OR decisions | 404 "No endpoints found" | retirado |
| `respan/span-01-lite:free` | OR decisions | 400 "only accepts noul questions … (question `route`)" | no drop-in choice |
| `nace-ai/drex-max` | OR decisions | 403 "Key limit exceeded … $10.00 of $10.00" | no medible hoy |
| `morph/reflex` | OR decisions | 403 mismo key limit | no medible hoy |
| `typesafe/jev-1.13` | OR decisions | 403 mismo key limit | no medible hoy |

- **INFERRED**: el paisaje `:free` colapsó a un solo challenger vivo (`parallel/decisions-fast:free`). Las listas dated 2026-10-22 (mammoth/elephant/mercury/span) ya no describen lo vivo.
- Drex como comparador: vale la medición previa **$0.00000918/call** (153 in / 90 out, probe 2026-10-29, docs/research/jev-vs-drex-routing.md §1 — rama `feat/jev`, nunca mergeado a `forgejo/main`) — evidencia etiquetada, re-medir antes de decidir. Hoy no re-medible por el 403.
- Raw: `/tmp/jev-roi/liveness.json` (efímero) + resumen en ODD L7.

## 2. Método (reutiliza L2 jev-vs-drex)

- Dataset 80: 50 twin (20 easy obvios + 30 hard obvios) + 30 borderline deliberadamente ambiguos (15 easy-lean / 15 hard-lean). Rúbrica L2 de jev-vs-drex-routing.md §4 (mismo doc, rama `feat/jev`). Author bias disclosed: los obvios los escribió el autor, los ambiguos a propósito.
- Interleaved por modelo, timeout 30s, single attempt, fail-open. `state`=texto plano, `questions.route={type: choice, instructions, criteria}` idénticos para todos.
- Métricas por modelo: acuerdo%, hard→easy (dirección insegura, meta 0), easy→hard (dirección segura), null/429, p50 latencia, costo/call vía `usage.cost`, conversión $/hora-espera (economics doc mandatory).
- Full run: 2 modelos vivos × 80 = 160 calls, 2026-11-09. Raw: `/tmp/jev-roi/results.jsonl` (efímero).

## 3. Resultados (VERIFIED, probes propios)

| Modelo | Acuerdo 80 | Twin 50 | Border 30 | hard→easy | easy→hard | null | 429 | p50 | costo/call |
|---|---|---|---|---|---|---|---|---|---|
| `jev-1.13-free` | **92.5%** (74/80) | **100%** (50/50) | **80.0%** (24/30) | 3 | 3 | 0 | 0 | **0.278s** | 0 |
| `parallel/decisions-fast:free` | 75.0% (60/80) | 84.0% (42/50) | 60.0% (18/30) | **16** | 2 | 2 | 0 | 0.726s | 0 |

- Inter-model agreement: 65/80 (81%). **VERIFIED** (mismo dataset, mismo día).
- Jev border misses (3+3): hard→easy B061 (0.26), B064 (0.20), B071 (0.56) — duda al errar al lado inseguro; easy→hard B050 (0.98), B051 (0.84), B075 (1.0) — seguro pero demasiado confiado. Patrón consistente con `jev-vs-drex` §4 (confianza no discrimina right/wrong en easy-lean).
- Parallel twin misses (8): H024 (0.06), H031 (0.24), H033 (0.12), H034 (0.18), H035 (0.33), H036 (0.21), H043 (0.03) todos hard→easy + H045 null (HTTP 504). **Falla ítems obvios** — descalificante para un router, sin importar el border.
- Parallel border: 10 hard→easy extra + 1 null (B050) + 1 easy→hard (B075 conf 0.037 — acierta dudando). Confianzas bajas al errar (0.03–0.53): duda pero igual cruza al lado inseguro 16 veces.
- Latencia: parallel 2.6× más lento (0.726 vs 0.278s, Δ 0.448s/decision → ~7.5 min de espera extra cada 1000 decisiones, ambos a costo $0). **$ /hora-espera: a costo igual, la espera no compra nada.**
- Disponibilidad: ambos 0×429 hoy; parallel 1×504 (null). Drex tuvo su primer 429 real en el round borderline previo (`jev-vs-drex` §4) — fail-open funcionó en ambos harnesses.

## 4. ROI — veredicto balanceado

- **Titular stays Jev.** Gana en las 4 patas medidas a costo igual ($0): +17.5pp acuerdo, 0 fallos en obvios vs 8, 3 vs 16 errores inseguros, 2.6× más rápido, 0 nulls vs 2.
- **`parallel/decisions-fast:free` no es alternativa superior ni fallback B.** No supera en nada y falla lo obvio. Se descarta con evidencia, no por precio.
- **Fallback B sigue Drex** (jev-vs-drex-routing.md §5, mismo doc branch-only de `feat/jev`): único challenger con argumento de safety medido (0 hard→easy en twin+border previos, duda sistemática 0.09–0.53 errando al lado seguro), a ~$0.00001/call — con la salvedad de que hoy no es re-medible (403 key limit) y rompería un presupuesto "$0 estricto".
- **INFERRED**: a costo $0 empatado, el ROI lo decide accuracy+safety+latencia, no el precio. Ningún `:free` vivo hoy le compite a Jev en esas tres.

## 5. Límites y OPEN

- **OPEN**: re-medir pagados/casi-free (drex-max, morph/reflex, typesafe/jev-1.13, mammoth-1/elephant-1 pagos) cuando la key recupere cuota — el 403 de hoy ($10/$10) los deja fuera, no los evalúa.
- **OPEN**: `respan/span-01-lite:free` con preguntas `noul` (protocolo distinto, no drop-in) — solo relevante si se diseña un rubric noul.
- Dataset de autor, N=80, un día, dos modelos: suficiente para descartar a parallel (falla obvios), insuficiente para rankear finamente a futuros challengers — reusar este mismo harness 50+30.
- Raw en `/tmp` es efímero (lección de L21 del shadow ODD): los números que importan están en §3, no en archivos temporales.

## 6. Next

- No hacer swap; no cablear `parallel/decisions-fast:free` en ningún path (ni shadow).
- T3 del shadow (odd/tasks/jev-shadow-router.md, rama `feat/jev`, nunca mergeado a `forgejo/main`) sigue midiendo a Jev — este doc no lo invalida, lo refuerza.
- Re-run de este harness cuando aparezca un `:free` nuevo o la cuota permita pagados; umbral de promoción: ≥Jev en acuerdo + 0 hard→easy en twin + p50 comparable + 429 aceptable.
