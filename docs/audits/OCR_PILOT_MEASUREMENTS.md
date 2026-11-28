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

Lectura vs S5 con N=3/10: P provisoria 3/3 accionables a inspección (veredicto
humano pendiente); R p95 << +10min (máx 19s + cola de runner 2-slot);
M no medible aún (un mes de churn ≠ steady state; proyección research 1–2 h/mo).
Sin T3 hasta N=10.

Deuda pendiente (no bloquea el slice): el header de `.forgejo/workflows/ocr-review.yml`
todavía documenta triggers `/ocr` — tocarlo vuelve amarillo al PR que lo lleve;
va en un PR propio o en el próximo slice amarillo.
