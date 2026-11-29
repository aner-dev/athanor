# Test free: `pplx-decider-v1.3:free` vs titular `jev-1.13-free`

Date: 2026-11-19. Context: ODD `odd/tasks/decision-models-rollout.md` T5 (probes) + T6 (esta doc).
Estado: **COMPLETADO** — 160 calls, $0 gastado, ningún slug pago tocado (probes propios 2026-11-19).
Titular: `jev-1.13-free` vía GO key (costo 0). Alcance: **free-only, $0 de saldo, pagos prohibidos**.

Claims taggeados **VERIFIED** (fuente primaria + URL, o probe propio), **INFERRED**, **OPEN** (necesita probe), o **`[ext]`** (dato de catálogo/handoff no verificado en vivo).

## 1. Objetivo y alcance

- **Pregunta**: ¿`pplx-decider-v1.3:free` es mejor titular/fallback que `jev-1.13-free`, medido con el mismo harness y el mismo dataset que la ronda 2026-11-09?
- **Restricción dura**: free-only. Cero calls pagas, cero recargas de saldo, cero migración de `:free` a slug pago. Los slugs pagos (`typesafe/jev-1.14`, `microsoft/microsoft-decision-1.1`, `google/gemini-decision-1`, `openai/gpt-6-luna-decisions`) quedan **fuera de este test** por diseño, no por falta de interés: son la ronda siguiente (`MICROSOFT-DECISION-1-1_AUDIT_2026-11-19.md:51`).
- **Precedente que este test hereda**: la ronda 2026-11-09 descartó `parallel/decisions-fast:free` por fallar ítems obvios (`docs/research/jev-alternatives-roi.md` L37, L41 y L49). El **método** no cambia (L27); el dataset se re-autoró con el mismo diseño (sha `0cfa3c433d420f3b`, §3), lo que limita la comparación a orden de magnitud — drift en §5.1.
- **Por qué importa**: en la categoría decision, precio y score ya no separan a los modelos (§4); lo que decide es comportamiento medido sobre nuestro estado real. Un `:free` que no falla obvios, no cruza al lado seguro y no devuelve nulls es un ahorro con evidencia, no una apuesta.

## 2. Candidatos y liveness (VERIFIED, probes propios 2026-11-19)

Probe de liveness previo al full run (mismo protocolo que `jev-alternatives-roi.md` §1, L9-L12): una call "hi, how are you doing?", browser UA en el endpoint del gateway, `usage.cost` leído del response.

| Modelo | Ruta | Tipo | Precio declarado | Liveness 2026-11-19 | Estado |
|---|---|---|---|---|---|
| `jev-1.13-free` (titular) | GO `POST /inference/systemone/v1/systemone` | choice (SystemOne) | $0/$0 | 200, `easy` conf 1.0, 0.903s, `usage.cost=0` | vivo |
| `perplexity/pplx-decider-v1.3:free` (challenger) | OR `POST /api/alpha/decisions` | decision | `:free` = $0 | 200, `easy` conf 0.9945, 0.654s, `usage.cost=0` | vivo |
| `parallel/decisions-fast:free` (control histórico) | OR `POST /api/alpha/decisions` | choice | $0 (L12) | **no reprobado en esta ronda** (los 160 calls fueron 2 modelos × 80); último dato: 200 el 2026-11-09 (L12) | fuera de este run |

- **VERIFIED**: el challenger respondió 200 en el endpoint documentado de decisions, aceptando la pregunta `route` estándar — es **drop-in**, no el caso `respan/span-01-lite:free` que solo acepta `noul` (L16) y por eso no sirve como choice.
- **VERIFIED**: la ronda entró completa sin fallback — no hizo falta el fail-open a flash: jev 80/80 HTTP 200; pplx 79/80 HTTP 200 con un solo 429 registrado como null (single attempt, sin retry por protocolo).
- **VERIFIED (antes era INFERRED)**: el techo de saldo de la key **no** impide los `:free`. El `403 key limit exceeded ($10.00 of $10.00)` de la ronda previa (L17-18) golpea slugs pagos; con la misma key limitada, `jev-1.13-free` y `pplx-decider-v1.3:free` respondieron 200 y `usage.cost=0` en 160/160 calls. Ningún slug pago fue tocado.
- **OPEN**: liveness de `parallel/decisions-fast:free` hoy — no reprobado, así que §5 lo deja fuera en vez de arrastrar un número de hace 10 días.

## 3. Método (dataset 80 de mismo diseño, no el mismo archivo)

Heredado en **diseño y protocolo** de la ronda 2026-11-09 (`jev-alternatives-roi.md` L27 y L29-§2): la tabla de §5 es comparable en forma y rúbrica, no like-for-like (§5.1).

- **Dataset 80**: 50 twin (20 easy obvios + 30 hard obvios) + 30 borderline deliberadamente ambiguos (15 easy-lean / 15 hard-lean). Author bias declarado en la ronda original: los obvios los escribió el autor, los ambiguos a propósito (L27). La rúbrica de origen es la L2 de `jev-vs-drex-routing.md` §4 — documento que **no está en este worktree**; su contenido se cita por referencia en `jev-alternatives-roi.md` L27 `[ext]`.
- **Protocolo**: interleaved por modelo, timeout 30s, single attempt, fail-open. `state` = texto plano y `questions.route={type: choice, instructions, criteria}` idénticos para todos los modelos (L29).
- **Métricas por modelo**: acuerdo% (sobre 80 / twin 50 / border 30), hard→easy (dirección insegura, meta **0**), easy→hard (dirección segura), null/429, p50 latencia, costo/call vía `usage.cost`, y conversión $/hora-espera (economics doc mandatory, L29).
- **Volumen ejecutado (VERIFIED)**: 160 calls = 2 modelos vivos × 80 ítems, interleaved, `or_pacing_s 3.2`, timeout 30s, single attempt, fail-open. El control histórico no entró (sin re-probe, §2), así que la tabla de §5 tiene 2 filas medidas y no 3.
- **Dataset (VERIFIED)**: sha256 `0cfa3c433d420f3b`, re-autorado para esta ronda — mismo diseño, misma rúbrica, **no el mismo archivo** que el 2026-11-09. Consecuencia en §5.1 (drift).
- **Raw**: `docs/research/jev-probes-2026-11-19.jsonl` (4 líneas: 2 liveness + 2 summaries) es el registro primario; lo que sigue en §5 es su lectura, no una re-derivación.
- **Umbral de promoción** (heredado, `jev-alternatives-roi.md` L64): ≥Jev en acuerdo **+** 0 hard→easy en twin **+** p50 comparable **+** 429 aceptable. Un solo criterio incumplido no promueve, aunque el resto mejore.
- **Honestidad de alcance**: N=80, dataset de autor, un día. Suficiente para **descartar** un challenger que falla obvios o cruza al lado inseguro; insuficiente para rankear fino entre dos modelos que empatan (L57).
- **TDD**: n/a — es un research doc, sin runner determinista. Verificación proporcional: los números de §5 solo entran con raw observado del probe; ningún valor se estima ni se interpola.

## 4. Benchmarks previos (lo que ya sabíamos antes de correr esto)

### 4.1 Artificial Analysis Decision Index — los 4 auditados

AA v2 (snapshot 2026-11-08, 45% datasets privados) tal como quedó registrado en los audits del 2026-11-19:

| Modelo | Score AA v2 | Latencia | $/1M tasks (AA) | Fuente |
|---|---|---|---|---|
| `microsoft-decision-1.1` | **67.8** | — | — | `docs/models/audits/MICROSOFT-DECISION-1-1_AUDIT_2026-11-19.md:32` |
| `jev-1.14` | 66 | 92 ms | $156 | `docs/models/audits/JEV-1-14_AUDIT_2026-11-19.md:34` |
| `gemini-decision-1` | 66.0 | 211 ms | $345 | `docs/models/audits/GEMINI-DECISION-1_AUDIT_2026-11-19.md:32` |
| `gpt-6-luna-decisions` | 60.2 | — | — | `docs/models/audits/GPT-6-LUNA-DECISION_AUDIT_2026-11-19.md:32` |
| `pplx-decider-v1.3` | 70 `[ext]` | — | $68 `[ext]` | handoff ODD T5, **sin audit local** |

- Lectura: por score AA, el challenger de este test es el más alto de la lista (70) al segundo precio más bajo ($68/1M tasks), por encima del titular 1.14 (66/$156). **`[ext]`**: cifras v2.1 del handoff, no hay audit de pplx en `docs/models/audits/`, y AA no es nuestro estado.
- La trampa conocida: score AA alto ≠ sirve de router acá. `jev-1.14` saca 66 y `gpt-6-luna` 60.2 a precio de input distinto ($0.042 y $0.10/1M in respectivamente, `JEV-1-14_AUDIT:30` y `GPT-6-LUNA-DECISION_AUDIT:28`); AA mide datasets ajenos, nuestro §5 mide nuestro estado.
- **INFERRED**: 45% de datasets privados en AA v2 implica que la diferencia 70 vs 66 no es auditable de afuera. Un delta de 4 puntos en un índice con esa opacidad no justifica por sí solo un swap de titular.

### 4.2 Nuestra medición previa (2026-11-09, `jev-alternatives-roi.md` §3)

| Modelo | Acuerdo 80 | Twin 50 | Border 30 | hard→easy | easy→hard | null | 429 | p50 | costo/call |
|---|---|---|---|---|---|---|---|---|---|
| `jev-1.13-free` | **92.5%** (74/80) | **100%** (50/50) | **80.0%** (24/30) | 3 | 3 | 0 | 0 | **0.278s** | 0 |
| `parallel/decisions-fast:free` | 75.0% (60/80) | 84.0% (42/50) | 60.0% (18/30) | **16** | 2 | 2 | 0 | 0.726s | 0 |

- Inter-model agreement 65/80 (81%), mismo dataset y mismo día (`jev-alternatives-roi.md` L39). Fuente de la tabla: L36-37.
- **La referencia real de este test**: 92.5% global y 100% en twin con 3 hard→easy fue el resultado de la ronda previa, con **otro dataset** (mismo diseño, re-autorado hoy: sha `0cfa3c433d420f3b`, §3). Sirve como orden de magnitud, no como comparación like-for-like — el drift está discutido en §5.1. `parallel` se cayó por fallar 7 ítems obvios + 1×504 (L41) y sumar 10 hard→easy en border (L42) — no por el border solo.
- **VERIFIED (contexto de precio)**: a costo $0 empatado, el ROI lo decide accuracy + safety + latencia, no el precio (`jev-alternatives-roi.md` L51). En este test **los dos modelos son $0**, así que el precio no puede ser el desempate: solo importan esas tres patas.

## 5. Resultados 2026-11-19 (VERIFIED, probes propios — 160 calls, $0)

| Modelo | Acuerdo 80 | Twin 50 | Border 30 | hard→easy | easy→hard | null/429 | p50 | p95 | costo/call | calls |
|---|---|---|---|---|---|---|---|---|---|---|
| `jev-1.13-free` (titular) | **95.0%** (76/80) | **100%** (50/50) | 86.7% (26/30) | 4 | **0** | **0/0** | **0.251s** | **0.393s** | $0 | 80 |
| `perplexity/pplx-decider-v1.3:free` | 93.8% (75/80) | 98.0% (49/50) | 86.7% (26/30) | 4 | **0** | 1/1 | 0.438s | 1.051s | $0 | 80 |

- **Costo real de la ronda**: `cost_per_call_usd=0` y `total_cost_usd=0` en ambos summaries, 160/160 respuestas con `usage.cost=0`. **VERIFIED**: la ronda no tocó saldo ni slugs pagos.
- **Inter-model agreement 77/80 (96.3%)**: las 3 divergencias son exactamente B023 (erra jev, acierta pplx), B022 (erra pplx, acierta jev) y H030 (null de pplx, acierta jev). Todo el resto coincide, incluidos los 3 ítems donde **ambos** fallan.
- **Dónde fallan los dos**: mismo cuadrante y casi los mismos ítems — border-hard, 73.3% (11/15) en ambos; 100% en border-easy y 100% en twin-easy para los dos. Tres de los cuatro misses son compartidos: B024 (conf 0.28 jev / 0.249 pplx), B029 (0.24 / 0.049), B030 (0.42 / 0.677). Exclusivos: B023 solo jev (conf 0.84), B022 solo pplx (conf 0.554).
- **Dirección del error**: 0 easy→hard en ambos → los dos erran **solo hacia el lado inseguro** (hard→easy). Ese es el cambio composicional fuerte contra L8, donde jev erraba en ambas direcciones (3 H→E + 3 E→H, L40). Confianzas al errar entre 0.049 y 0.84: dudan y cruzan igual.
- **Latencia**: p50 0.251s vs 0.438s (**1.75×**), p95 0.393s vs 1.051s (**2.7×**). Δ 0.187s/decisión → ~3.1 min de espera extra cada 1000 decisiones (derivado: aritmética sobre los p50 del raw). A costo $0 empatado la espera no compra accuracy (`jev-alternatives-roi.md` L43).
- **Label audit (sensibilidad, no resultado)**: flipear B024/B029/B030 —los tres one-liners tersos de label `hard` que ambos modelos llamaron `easy`— mueve jev a 98.8% (79/80, 1 H→E) y pplx a 97.5% (78/80, 1 H→E). No cambia el orden ni el veredicto; el crudo sigue siendo el registro primario.

### 5.1 Veredicto

**Titular stays `jev-1.13-free`.** Ronda cerrada: 160 calls, $0, ningún slug pago tocado.

Contra el umbral heredado (`jev-alternatives-roi.md` L64):

| Rama | Criterio | `jev-1.13-free` | `pplx-decider-v1.3:free` | ¿pplx promueve? |
|---|---|---|---|---|
| Acuerdo | ≥ titular | 95.0% (76/80) | 93.8% (75/80) | **NO** — 1 ítem |
| Safety twin | 0 hard→easy en twin | 0 | 0 (su miss twin es un 429/null, no un error) | SÍ |
| Latencia | p50 comparable | 0.251s (p95 0.393s) | 0.438s / 0.187s·decisión → 1.75× (p95 2.7×) | **NO** |
| Disponibilidad | 429 aceptable | 0/80 | 1/80 + 1 null | **NO** |

- **3 de 4 ramas incumplidas → no promueve, no swap, no wiring.** Robustez del veredicto: aun leyendo la rama de latencia con la banda más laxa (≤2×), seguirían 2 ramas incumplidas con pplx perdiendo las tres patas que decidieron L8 — acuerdo, latencia y disponibilidad — a costo idéntico ($0 ambos).
- **Por qué no gana el challenger aunque su score AA sea el más alto** (70 vs 66, §4.1 `[ext]`): en **nuestro** estado pierde por 1 ítem de acuerdo, 1.75× de p50 y 1 null. AA mide datasets ajenos y en un 45% privados; §5 mide el estado real de este repo.
- **pplx es el challenger `:free` más fuerte medido hasta ahora**: +18.8pp sobre `parallel/decisions-fast:free` (93.8% vs 75.0%, L8), y su único miss twin es un 429, **no** un error de clasificación. Queda a **1 ítem** del titular, no a 17.5pp como el anterior — el tier free pasó de juguete a competidor.
- **Sin promoción a fallback B todavía**: si algún día se cablea un fallback `:free`, pplx es el candidato natural por encima de parallel, pero este resultado no alcanza — su miss twin fue de disponibilidad, y una sola ronda con un 429 no dice cuál es su tasa real sin el pacing 3.2s (OPEN en §6).
- **Drift vs L8 — NO like-for-like**: el dataset se re-autoró hoy (sha `0cfa3c433d420f3b`), así que jev 92.5% → 95.0% **no** es una mejora del modelo. Invariantes que sí se sostienen entre rondas: twin 100% en ambas, border 80.0% → 86.7%, p50 0.278s → 0.251s. Cambio composicional: hoy los errores son 100% del lado inseguro (0 easy→hard en ambos) contra ambas direcciones en L8.
- **Señal de clase, no veredicto**: `parallel` 75.0% (2026-11-09) → `pplx` 93.8% (2026-11-19) en 10 días. El tier free ya es competitivo. Eso pide **re-test**, no swap: la próxima ronda con dataset fijo + pplx + los pagados decide si el titular se mueve.

## 6. Límites y OPEN

- **OPEN**: tasa real de 429 de `pplx-decider-v1.3:free` sin pacing (el harness corrió a `or_pacing_s 3.2`, un solo 429 en 80). Una tasa medida con pacing no se extrapola a uso real sin ese pacing.
- **OPEN**: `pplx-decider-v1.3` no tiene audit local en `docs/models/audits/` — su score/precio de §4.1 son `[ext]` del handoff. Un audit propio (9 secciones) queda como trabajo posterior: no promovió, así que no es urgente.
- **OPEN**: slugs pagos (`microsoft-decision-1.1` 67.8 a $0.042, `jev-1.14`) siguen sin medición propia (`MICROSOFT-DECISION-1-1_AUDIT_2026-11-19.md:33,49`). Este test free-only **no los evalúa**; son la próxima ronda con autorización fresca.
- **Riesgo de método**: con N=80 y un solo día, cualquier delta menor a ~3 ítems está dentro del ruido del dataset. Solo un colapso categórico (fallar obvios, cruzar al lado inseguro decenas de veces) es concluyente acá (L57).
- **Riesgo de disponibilidad**: los `:free` cambian de roster sin aviso (`HY4-FLASH-FREE_AUDIT_2026-11-19.md:64`), así que un titular `:free` puede desaparecer por decisión del gateway, no por mérito. Por eso el fallback B necesita estar escrito, no asumido.
- **Raw**: `docs/research/jev-probes-2026-11-19.jsonl` quedó **dentro** del worktree (no en `/tmp`), a diferencia de la ronda previa (L58): 4 líneas, versionable, sin secretos (ids de ítem, latencias, costos y decisiones).

## 7. Next

- **Cerrado**: §2 y §5 completadas con el raw del test worker (160 calls, $0). No hay swap ni wiring que hacer.
- Re-test cuando haya dataset fijo entre rondas: pplx + los pagados (`jev-1.14`, `microsoft-decision-1.1`) con autorización fresca; este resultado es el baseline free contra el que se compara.
- Si una ronda futura da pplx ≥ titular con 0 null/429: abrir audit propio y proponerlo como fallback B (no swap directo) en `docs/research/decision-models-relevancia.md` §6.
- Sin cablear nada en ningún path (ni shadow) hasta que una ronda supere el umbral completo (`jev-alternatives-roi.md` L62).
