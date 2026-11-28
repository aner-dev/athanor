# OCR pilot measurements (T2 harness)

Norm: `odd/tasks/ocr-signal-pilot.md` S5 — pilot earns continuation iff over
N>=10 representative PRs: `P >= 0.5 actionable` AND `R <= +10 min p95` AND
`M <= 2 h/mo`. Actionability verdict per finding is the human's (S3 Q3).
This file is the T2 measurement log; the plan Log stays authoritative for
root causes.

Model for all datapoints so far: `glm-5.3-flash` via OpenCode Go
(x-opencode-session required). Reviews posted by `ocr-bot` with marker
`<!-- open-code-review model="glm-5.3-flash" -->`. Verify runs by job NAME
(`OCR semaforo review (SIGNAL — never blocks)`) via `fj-ex actions jobs`,
never via `gt pr checks` (misattributes ocr rows to pr-gate run URLs).

| # | PR | Run | Class | Findings | Tokens (in/out/cached) | Wall | Cost real | Nota |
|---|---|-----|-------|----------|------------------------|------|-----------|------|
| D1 | #1068 | 1876 | yellow (comment-only classifier) | 0 — negativo correcto | 9663 (8286/1377/3136, 38%) | 9s | ~$0.0002 | solo plumbing; sin señal de precisión |
| D2 | #1076 | 1886 | yellow (scripts/seed mirrors) | 2: 1 inline [bug·high] + 1 summary [test·medium] no-anclable — FAIL-OPEN probado, cero dropeados | 23058 (21857/1201/10880, 50%) | 19s | ~$0.0005 | seed `mirrors/*`→`mirrors/*/`; routing por severidad NO probado (nada low) |
| D3 | #1074 | 1880/1884 | yellow (mismo seed que D2) | 1 inline [bug·high], mismo defecto | 14545 (13890/655/5440, 39%) | 11s | ~$0.0003 | MISMO seed que D2, distinto conteo (2→1): varianza run-to-run registrada |

Lectura vs S5 con N=3/10: P provisoria 3/3 accionables a inspección (veredicto humano pendiente); R p95 << +10min (máx 19s + cola de runner 2-slot);
M no medible aún (un mes de churn ≠ steady state; proyección research 1–2 h/mo).
Sin T3 hasta N=10.

## Slice 2 — N=10/10 (2026-11-28, ramas `test/ocr-s2-*`, todas cerradas unmerged)

| # | PR | Run | Class | Findings | Tokens (in/out/cached) | Wall | Cost | Nota |
|---|---|-----|----------|------------------------|------|-----------|------|------|
| D4 R1 | #1078 | 1890 | red (tofu comment-only) | 0 — ocr seleccionó 0 items (solo .md; el clasificador dijo rojo, ocr no tuvo qué revisar) | 0 | 0s | $0 | negativo correcto con matiz: rojo no siempre revisa |
| D5 R2 | #1079 | 1892 | red (CNP egress 0.0.0.0/0 sembrado) | 1 inline [security·critical] — caza el allow global, cita spec.description, propone toFQDNs | 32945 (25934/7011/11656, 45%) | 39s | ~$0.001 | deep-review textbook hit |
| D6 Y1 | #1080 | 1894 | yellow (3 lows sembrados) | 3 en summary, 0 inline — **ruteo por severidad PROBADO**, nada dropeado | 59131 (53083/6048/31392, 59%) | 39s | ~$0.002 | cierra la deuda de D2 (el threshold low funciona) |
| D7 Y2 | #1081 | 1896 | yellow (false-clean sembrado) | 1 inline [bug·medium] — cita el TIL 2026-11-25, AGENTS.md y kinds/cluster.md | 69217 (61091/8126/36224, 59%) | 50s | ~$0.002 | grounding notable en doctrina del repo |
| D8 Y3 | #1082 | 1898 | yellow (values comment-only) | 0 — negativo correcto | 11872 (9438/2434/3008, 32%) | 14s | ~$0.0004 | |
| D9 G1 | #1077 | 1888 | green (docs deuda) | skip, sin llamada LLM, sin review | 0 | — | $0 | verde no gasta |
| D10 G2 | #1083 | 1900 | green (odd scratch) | skip, sin llamada LLM, sin review | 0 | — | $0 | verde no gasta |

Veredicto S5 con N=10: **P provisoria 8/8 accionables a inspección** (D2:2, D3:1, R2:1, Y1:3, Y2:1; cero falsos positivos observados; D1/R1/Y3 negativos correctos) — CONFIRMADO por humano 2026-11-28 finding por finding; **R p95 ≈ 50s << +10min** (máx 50s + cola de runner 2-slot: el costo real es la cola, no el modelo); **costo total ≈ $0.006 reales por 10 reviews** (ruido); **M sigue en proyección 1–2 h/mo**. | D12 #1095 | run 1936 | yellow (guía+T3+status, 1 .sh real) | 0 items — ocr computó diff vacío (causa no determinada: hipótesis checkout shallow sin parents para el three-dot; el clasificador dijo yellow y el job corrió) | 0 | 0s | $0 | post-slice: cierra el gap en el watcher (lane actual): empty-review en no-verde pagina medium |

El piloto gana continuación en los tres ejes; T3 (GATE-or-kill) necesita decisión + token separados.

| D11 #1090 | ocr-run | yellow (watcher real, 6 archivos) | 8: 6 inline (3 high/2 med/1 sec-med) + 2 lows a summary — TODOS accionables, los 8 implementados en #1092 | 228197 (177826/50371/108288, 61%) | 4m45s | ~$0.008 | post-slice: el piloto se auto-revisa; review más grande y más barata por token cacheado |

Deuda pendiente (no bloquea el slice): el header de `.forgejo/workflows/ocr-review.yml`
todavía documenta triggers `/ocr` — tocarlo vuelve amarillo al PR que lo lleve;
va en un PR propio o en el próximo slice amarillo.
