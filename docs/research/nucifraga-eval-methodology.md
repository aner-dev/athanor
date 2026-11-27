# Nucifraga eval methodology (L3.5 smart search)

**Status:** research, 2026-11-14 — describes eval v2 (`scripts/fetch-eval.sh`). No spend:
the run below is `:free` tier only; no prices are (re)stated here (`rerank-openrouter-roi-analysis.md`).
**One-line verdict:** the eval measures **top-1 quality per query**, and it is only
explicable when the log line carries the retrieval shape and the score band — eval v2.

## TL;DR

- **Question:** ¿el pipeline devuelve la URL correcta como top-1, y cuando falla, en qué etapa?
- **Eval v1 (20 queries, 2026-11-14):** todos exit 0, $0. top-1 perfecto **11/20**,
  aceptable **16/20 (80%)** → criterio 90% **no** alcanzado.
- **Solo 4 misses, cero diagnóstico:** `eval.log` guardaba `top1`/`top5` y nada más — ni
  candidatos, ni documentos extraídos, ni banda de score.
- **Heurística que sí funciona:** top-1 `score < 0.10` ⇒ miss **4/4**. Eval v2 la emite como
  campo `low_confidence`, así que un miss se detecta con `jq`, sin ojo humano.

## 1. Cómo se corre

```bash
./scripts/fetch-eval.sh                 # 20 queries: tests/fixtures/eval-queries.txt
./scripts/fetch-eval.sh mi-set.txt      # set propio; EVAL_TOP=5, EVAL_MAX=20
```

Prerrequisitos (todos del lado humano, el agente nunca ve la key):

| Requisito | Por qué |
| --- | --- |
| Stack local arriba (SearXNG + CRW) | sin L3/L2 no hay candidatos ni documentos |
| `OPENROUTER_API_KEY` exportada en el shell humano | ADR-009: la key vive en el harness |
| Techo free `:free` = 50 req/día | un `EVAL_MAX > 50` se come el día y el set entero queda sin correr |

El set corre secuencial y **no aborta** en fallos: cada query emite una línea igual, con su
`exit`. Re-correr el set completo consume 20 de esas 50 → **se corre una vez por medición**.

## 2. Rúbrica (una etiqueta por query, decidida mirando `top1`)

| Etiqueta | Definición | Ejemplo real del eval v1 |
| --- | --- | --- |
| **perfecto** | top-1 es la página que responde la query | `takenos inversiones paquetes` → `takenos.com/inversiones` |
| **aceptable** | top-1 no es la fuente canónica pero es señal suficiente para seguir | `takenos vs wallbit freelancers Argentina` → hilo de `reddit.com/r/merval` en vez de la comparativa oficial |
| **miss** | top-1 no responde y la fuente correcta no está en `top5` | `wallbit for agents API pública` → ausencia de `github.com/Wallbit` / su doc de API |

Perfecto y aceptable se cuentan por separado: bajar el criterio sin decirlo es cómo un eval miente.

## 3. Heurística de score y `low_confidence`

En el eval v1 los 4 misses cayeron todos con top-1 `score < 0.10`; por eso eval v2 escribe
`low_confidence = true` si `top1.score < 0.10` **o** si no hay score (sin results, query
rechazada por guard). No es una predicción: es un filtro para mirar 4 líneas en vez de 20.
Un `low_confidence=false` fuera de la rúbrica sigue siendo miss: la heurística prioriza, no decide.

```bash
jq -c 'select(.low_confidence)' "$XDG_STATE_HOME/fetch-smart/eval.log"
```

## 4. Taxonomía de fallo (se elige con la línea de eval, sin re-correr la query)

| Clase | Firma en el log | Acción que habilita |
| --- | --- | --- |
| **retrieval-miss** | la fuente correcta **nunca** estuvo en candidatos (403 al fetch directo; caso v1: docs con 403) | atacar L3/CRW: profundidad, fallback de extracción |
| **rerank-miss** | la fuente **está** en candidatos pero quedó mal ordenada | atacar el modelo de rerank o el armado de documentos |
| **thin-candidates** | `documents < 5`: se extrajo poco texto | mirar CRW antes de culpar al rerank |

`candidates` y `documents` viajan en **ambos** logs: `calls.log` (por llamada) y `eval.log`
(por query). Sin esos números, retrieval-miss y rerank-miss son indistinguibles — el agujero v1.

## 5. Criterio de aceptación y cuándo re-correr

- **Aceptado:** top-1 perfecto ≥ 90% **o** aceptable ≥ 95% sobre el set de 20.
- **Se re-corre el set completo** después de un cambio en: recuperación (SearXNG engines,
  `RERANK_SEARCH_DEPTH`), extracción (CRW, `RERANK_DOC_DEPTH`), modelo de rerank, o el query
  set (`tests/fixtures/eval-queries.txt`). Cambios cosméticos no gastan 20 requests.
- Comparar corridas exige el mismo set: cambiar queries y modelo a la vez pierde la atribución.

## Sources

- `odd/tasks/fetch-l35-rerank.md` L6-L7 — corrida v1, medición 11/20 y 16/20, hallazgo 4/4.
- `scripts/fetch-smart.sh`, `scripts/fetch-eval.sh`, `tests/scripts/test-fetch-smart.sh` — campos
  de log y asserts herméticos (fixtures `file://` + `CANDIDATES_FILE`).
- `docs/research/rerank-openrouter-roi-analysis.md` — modelo `:free`, techo diario y precios.
