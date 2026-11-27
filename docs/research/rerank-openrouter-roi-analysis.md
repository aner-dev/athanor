# Rerank models OpenRouter ROI analysis

Status: research — no spend authorized (budget today = **0 USD**).
Question: ¿qué modelo de rerank usa Nucifraga hoy, pagando $0, sin cerrarle la puerta a un default barato si el free tier no alcanza?
Scope: sólo los 10 puestos publicados de la leaderboard de rerank (semana del 2-nov-2026, usage hasta el 13-nov) + las tablas `/compare` de OpenRouter. Ningún secreto en este doc: sólo nombres de env (`OPENROUTER_API_KEY`, `NTFY_URL`), nunca valores.

## TL;DR

- **Ganador costo si hay que pagar: la familia mongodb rerank `2.5-lite` / `3-lite` a $0.02/M tokens** — el precio más bajo del panel con diferencia, y encima los modelos de mayor volumen de la categoría es de la misma familia (79.5% de la cuota por autor).
- **Default gratis: NVIDIA Nemotron 3.5 Rerank 8B `:free` ($0).** Límites: 20 req/min y 50 req/día con <10 créditos; 1000/día con ≥10 créditos. Con 900 q/mes (30/día) entra **sin** tocar el techo diario.
- **Los modelos per-search son más caros acá:** Cohere v3.5 / Rerank 4 Fast $0.002 y Rerank 4 Pro $0.0025 por *query* equivalen a **~$0.167/M y ~$0.208/M tokens** a 12k tokens/query — **8.3× y 10.4× el lite** ($0.02/M).
- **Qwen `qwen3-8b` a $0.20/M está en contradicción con los claims "free" de su propia página → no usar hasta verificar.** Es 10× el lite por token: un default accidental ahí cuesta más que todo lo demás junto.
- **La unidad de cobro no es uniforme:** Rerank 5 (Fast/Pro) y toda la familia mongodb se cobran **por token**; Rerank 4 (Pro/Fast) y v3.5 se cobran **por search**. Comparar listas de precios sin normalizar la unidad es el error caro de esta categoría.

## 1. Rankings de uso (semana 2-nov-2026, usage hasta 13-nov)

| # | modelo | requests | Δ semana |
|---|---|---|---|
| 1 | rerank 2.5 (mongodb) | 4.94M | +7% |
| 2 | rerank 2.5-lite (mongodb) | 4.54M | +23% |
| 3 | rerank 3 (mongodb) | 2.6M | +45% |
| 4 | rerank 3-lite (mongodb) | 1.41M | +6% |
| 5 | rerank v3.5 (Cohere) | 1.17M | −13% |
| 6 | qwen3-8b (Qwen) | 1.01M | +29% |
| 7 | rerank 4 Pro (Cohere) | 664K | +19% |
| 8 | rerank 4 Fast (Cohere) | 479K | 0% |
| 9 | rerank 5 Fast (Cohere) | 214K | +108% |
| 10 | rerank 5 Pro (Cohere) | 143K | +83% |

Cuota por autor: **mongodb 79.5%**, **Cohere 15.5%**, **Qwen 4.5%**, **NVIDIA 0.6%** (suma 100.1%: redondeo del panel, no un quinto autor oculto).

Lectura:

- **El mercado ya eligió el lite.** 2.5-lite es el segundo puesto y el que más crece entre los grandes (+23%); 3-lite es el más chico de la familia pero estable (+6%). El tier barato no es una apuesta: es donde está el volumen.
- **Los per-search de Cohere crecen pero son minoría** (4 Pro +19%, 4 Fast plano, 5 Fast +108% desde una base de 214K). El crecimiento de Rerank 5 es real y todavía dos órdenes de magnitud menor que el líder.
- **v3.5 cae (−13%)** mientras Rerank 4/5 suben: señal de migración dentro de Cohere, no de abandono de la categoría.
- **La página no publica los puestos 11-13.** Cualquier modelo fuera de esta tabla (incluido el `:free` de NVIDIA, que sostiene 0.6%) queda sin volumen observado: los free tiers no aparecen en el ranking aunque se usen.

## 2. Precios (tablas `/compare` + snippet de página de modelo)

Fuente: tablas `/compare` de OpenRouter y el snippet de precio de cada página de modelo. **Las páginas `/api` devuelven 404 al extractor**, así que no hay verificación machine-readable de estos números (§5-c).

| modelo | unidad | precio | costo por query @12k tok |
|---|---|---|---|
| rerank 2.5 (mongodb) | por token | $0.05/M | $0.0006 |
| rerank 2.5-lite (mongodb) | por token | $0.02/M | $0.00024 |
| rerank 3 (mongodb) | por token | $0.05/M | $0.0006 |
| rerank 3-lite (mongodb) | por token | $0.02/M | $0.00024 |
| rerank v3.5 (Cohere) | por search | $0.002 | $0.002 |
| rerank 4 Pro (Cohere) | por search | $0.0025 | $0.0025 |
| rerank 4 Fast (Cohere) | por search | $0.002 | $0.002 |
| rerank 5 Fast (Cohere) | por token | $0.02/M | $0.00024 |
| rerank 5 Pro (Cohere) | por token | $0.05/M | $0.0006 |
| Nemotron 3.5 Rerank 8B (NVIDIA) | free tier | $0 | $0 |

Dos observaciones que cambian la decisión:

1. **La unidad manda.** `$0.002/search` a 12k tokens/query es **~$0.167/M tokens** — el equivalente per-token de v3.5/4 Fast es **8.3× el de 2.5-lite** y el de 4 Pro **10.4×**. Si el payload promedio baja a 1k tokens, el per-search se vuelve ruinoso por token; si sube a 100k, se vuelve baratísimo. El per-token es predecible, el per-search apuesta al tamaño del chunk.
2. **Rerank 5 Fast cuesta lo mismo por token que 2.5-lite** ($0.02/M). El modelo más nuevo de Cohere empata en precio unitario con el tier barato de mongodb: la elección entre ellos es de calidad/latencia, no de costo.

## 3. Costo real a 12k tokens por query

Volumen de referencia: **900 q/mes** (≈30/día) y **10k q/mes**.

| precio | 900 q/mes | 10k q/mes |
|---|---|---|
| $0.05/M (2.5, 3, 5 Pro) | $0.54 | $6.00 |
| $0.02/M (2.5-lite, 3-lite, 5 Fast) | **$0.22** | **$2.40** |
| $0.20/M (qwen3-8b) | $2.16 | $24.00 |
| $0.002/search (v3.5, 4 Fast) | $1.80 | $20.00 |
| $0.0025/search (4 Pro) | $2.25 | $25.00 |
| free (Nemotron 8B) | **$0** | **$0** |

**Sensibilidad — a 6k tokens/query todo lo per-token se reduce a la mitad:** $0.05/M → $0.27 / $3.00; $0.02/M → $0.11 / $1.20; $0.20/M → $1.08 / $12.00. Los per-search **no** cambian: $1.80/$20.00 y $2.25/$25.00 siguen iguales, que es exactamente el motivo por el que la unidad pesa más que el número.

**Contraste con las APIs de búsqueda** (producto distinto — retrieval, no rerank — pero es el mismo "una query" en el mismo fetch-stack): **Exa Lite $4/1000 = $0.004/query** → $3.60 por 900 q y **$40** por 10k; **Tavily basic $8/1000 = $0.008/query** → $7.20 por 900 q y $80 por 10k. Aun así, el rerank per-token lite ($0.22 / $2.40) es 16× más barato que Exa Lite por query: **el gasto con sentido está en buscar menos, no en rerankear más barato**.

## 4. Recomendación (gasto hoy: $0)

1. **Default de costo: la familia mongodb `2.5-lite` / `3-lite` a $0.02/M (Voyage-lite en la jerga del stack).** Es el precio más bajo con volumen real detrás y el que el mercado ya validó (2.5-lite: 4.54M req, +23%). Es el default *pagado* que se activa sólo si el free tier no alcanza — a 900 q/mes son $0.22, ruido.
2. **Free mientras quepa: NVIDIA Nemotron 3.5 Rerank 8B `:free`.** 20 req/min y 50/día con <10 créditos cubren 30 q/día con margen; si el volumen sube, ≥10 créditos habilitan 1000/día sin cambiar de modelo. Poner el límite en el watcher, no en la memoria del operador: al agotarse, degradar a lite ($0.02/M), nunca a `qwen3-8b`.
3. **Qwen `qwen3-8b`: no usar sin verificar precio.** $0.20/M contradice los claims "free" de la página; 10× el lite. Cualquiera de los dos lectores está equivocado y el que paga es el operador si elige mal.
4. **No adoptar per-search por default.** v3.5/4 Fast/4 Pro sólo se justifican si el payload por query es grande (≥50k tokens) o si hay una razón de calidad medida; a 12k tokens son 8-10× el lite.
5. **Cero secretos, cero valores:** el doc y el watcher se refieren a `OPENROUTER_API_KEY` / `NTFY_URL` por nombre. Una key con crédito es la única pieza que hace falta para pasar de free a lite.

## 5. Open questions (no bloquean este doc)

- (a) **Puestos 11-13 no publicados.** La tabla de rerank corta en 10; no hay forma de ver el volumen de los modelos restantes (incluido el `:free` que recomendamos).
- (b) **Precio de Qwen contradictorio:** $0.20/M en la tabla vs claims "free" en su página. Sin resolver, el modelo queda excluido del default.
- (c) **`/api` 404 al extractor:** no se pudo validar ningún precio contra un endpoint; todo el §2 sale de `/compare` + snippet de página, sujeto a que OpenRouter cambie la tabla sin aviso.
- (d) **`.io` / `.dev` de Nucifraga sin verificar:** registro de dominios no comprobado; no afecta esta decisión de gasto.

## Sources

- Web: `https://openrouter.ai/rankings` (leaderboard de rerank, semana 2-nov-2026, usage hasta 13-nov: requests y % semanal, cuota por autor), `https://openrouter.ai/compare` (tablas de precio por modelo), páginas de modelo de OpenRouter (snippet de precio y claims de free tier de `qwen3-8b` y Nemotron 3.5 Rerank 8B). Las páginas `/api` de OpenRouter devolvieron 404 al extractor: sin verificación machine-readable.
- Repo: `scripts/fintech-watch.sh` (consumidor actual de fetch/rerank-adjacent, contrato `NTFY_URL` → exit 2), `docs/conventions/watcher-scripts.md` (watchers, topic y destino de log), `scripts/cron/gateway-martians.cron` (molde de entrada versionada), `docs/research/valkey-deployment-ROI-analysis.md` (formato de informe ROI).
