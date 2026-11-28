# OCR T3 — GATE-or-kill decision artifact (2026-11-28)

Question: keep the ocr SIGNAL pilot running as-is, promote (parts of) it to
a blocking GATE, or kill it. Evidence: N=11 datapoints in
`docs/audits/OCR_PILOT_MEASUREMENTS.md` (P=1.0 human-confirmed, R p95≈50s
LLM + 2-slot runner queue, ~$0.014 total for 11 reviews, M projected 1–2 h/mo).

## Options

1. **Keep SIGNAL, extend N (recommended).** Cost is noise, precision is
   perfect on 11, the watcher + `ocr:status` + human guide already carry the
   loop without UI. Extend to N=30 mixed (more reds: only D5 covers red
   deeply) with a quarterly review; revisit T3 then. Zero workflow change.
2. **Promote red-only to GATE (conditional).** Block merge on ocr
   critical findings in red-class diffs. Requires: red precision evidence
   (today N=1: D5), a bypass label with human sign-off, and an explicit
   amendment of this file. NOT recommended yet — one red datapoint cannot
   carry a gate, and a gate that fires on model nondeterminism (D2 vs D3
   variance: 2 vs 1 findings on the same seed) blocks humans on dice.
3. **Kill.** Revert `.forgejo/workflows/ocr-review.yml`, keep the skill +
   guide for per-dev CLI use. Sensible iff: precision collapses on real
   (non-seeded) diffs, Go-key cost explodes, or maintenance exceeds 2 h/mo
   for two consecutive months.

## Standing rules either way

- Findings never auto-fix: report-only watcher, agent proposes, human merges.
- Lows stay in summary; the phone (ntfy) is redundant, never the source of truth.
- 90d `ocr-bot` PAT rotation stays human-owned.

Decisión tomada 2026-11-28 (delegada por el humano): OPCIÓN 1 — keep SIGNAL. Registrada en L27 del plan.

## Cadencia de revisión (decidida 2026-11-28, también delegada)
Cada 30 días, con mínimo 5 datapoints nuevos; si no hay 5, rueda al mes
siguiente. Por qué no N=30 puro: en este repo se llena en días con ráfagas
(las 8 sondas del slice 2 salieron en una tarde) y mediría sesgo, no deriva.
Por qué no trimestral: el upstream saca ~2 releases/semana y el catálogo Go
rota precios/modelos por mes; la deriva que importa es temporal.
`mise run ocr:status` muestra los días transcurridos y el N acumulado.
