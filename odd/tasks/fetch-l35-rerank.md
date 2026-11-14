# feat/fetch-l35-rerank — L3.5 local + OpenRouter rerank (FOSS Tavily-like)

Status: In progress. Branch: `feat/fetch-l35-rerank` (base `forgejo/main`). Lane: operator workstation (podman, rootless) — NOT cluster workloads. No Flux, no k3d.
Parent tracks: `odd/tasks/fetch-resilience.md`, `odd/tasks/fetch-observation.md`, `odd/tasks/fintech-observability.md`.

## Objective

Medir primero (Track A: observability de L4/rate-limits/spend), construir después (Track B pilot: `SearXNG→CRW→rerank OpenRouter` como reemplazo FOSS de Tavily/Exa AI search con la sola API key que el dev ya paga). Sin medición no hay decisión de pago.

## Specs (verbatim usuario)

- S1: "si, me parece perfecto, pero seguro que no tenemos que hacer otro explore para projectos de github relacionados?"
- S2: "quizas es ROI negativo usar searxng? o al contrario? analiza eso."
- S3: "no es momento de darle un nombre artistico? busca si hay projectos como este."
- S4: "Quiza estoy construyendo un FOSS replacement a tavily AI web API keys donde la gente puede ahorrar mucho dinero y usarlo 'agenticamente' con solo una api key que todo dev moderno paga!"
- S5 (previo): "juntar ambas cosas en el mismo proyecto o expanding de fetch-stack: A: observability de rate limit de Exa y promedio y data exacta de cuantas queries hago, para medir las metrics. B: crear la infraestructura local necesaria, para que junto al openrouter model, poder replicar un brave/tavily AI web search functionality al 100% o al maximo que se pueda, de forma mucho mas barata."

## Decisions

- D1 (explore hecho): vecinos FOSS — Perplexica→Vane (MIT, answer engine, no es pipe), searxng-rank (MIT, retrieve+extract+rerank+iterate vía LLM OpenAI-compatible, prior art más cercano, vendoreable), butterscout (NOASSERTION, bloqueado para fork), SlopSearX (AGPL, reemplaza L3, rerank engine-side), Firecrawl (AGPL + peso Redis/Playwright, CRW 11MB gana), Crawl4AI+DIY rerank (dueño del glue = lo que L3.5 sería). Ninguno es `fetch.sh rerank` de un CLI call: el hueco existe.
- D2 (ROI SearXNG): gana cuando volumen/privacidad dominan (Tavily $8/1000 basic, Exa Lite $4/1000, Auto $7/1000, free tiers cubren cientos/mes; el ROI real es ausencia de techo 429, no plata). Pierde cuando recall neural manda (índice neural vs lexical; Google bloqueado single-IP, DDG CAPTCHA, Brave 429→180s). Costo oculto = mantenimiento de presencia por engine, no RAM (SearXNG ~119-150MB medido). Sin T-OBS/T4 (BLOCKED semanas) el rerank no es atribuible: primero medir L3.
- D3 (rerank metered): un rerank OpenRouter convierte capa cero-costo en metered; contradice "paid budget ZERO". Por eso es subcomando opt-in separado (`fetch.sh rerank` / `fetch-l4.sh`), nunca paso silencioso dentro de `search`.
- D4 (la key no se mueve): AGENTS.md + sysadmin ADR-009 — la inference API key vive solo en Pi `auth.json`, nunca se exporta/copia/seed en OpenBao ni en contenedores. El rerank corre in-process donde la key ya está (CLI/agente) o vía proxy que nunca la persiste. Un servicio containerizado con OPENROUTER_API_KEY propia viola ADR-009.
- D5 (contratos): airgap `fetch-airgap-tradeoff.md` (registry local, digest pin, upstream.yaml); envelope `{query,results[]}` de `fetch-cli.md` aditivo; fixtures `tests/scripts/test-fetch.sh` sobreviven.
- D6 (nombre): LOCKED **Nucifraga** (2026-11-14, decisión usuario). Path funcional se queda (`containers/fetch-stack`, `scripts/fetch*.sh`); Nucifraga es marca del producto FOSS, no rename de paths. GitHub name-search libre en este espacio; pendiente verificar crates.io/PyPI/npm/DNS antes de publicar. Descartados: Cotinga, Cucurbit (quedan como alternos), Winnow/Shrike (colisión).

## Tasks

- [x] T0 explore FOSS + ROI + nombres (este doc lo registra). Route: inline delegación explorer. Acceptance: 6 vecinos, veredicto ROI 3 bullets, 3 nombres con collision-check.
- [x] T1 este doc como commit #1 + `scripts/fetch-l4.sh` skeleton Track A. Route: inline (sin doc previo no hay writer). Acceptance: doc con S1-S5 verbatim, script ejecutable, `bash -n` verde, `--help`/`--dry-run` verdes sin red, cero secretos.
- [x] T2 Track A real: `fetch-l4.sh report` agrega los 3 JSONL → counts por provider/model/layer/exit + p50/p99. Verificado 2026-11-14: 45/45 + 11/11 + shellcheck limpio, RED observado antes (35 failed/10 passed). Route: writer delegado.
- [x] T3 Track B pilot: `fetch-smart.sh search` = SearXNG top-30 → CRW → rerank OpenRouter → top-5, guards (free default, paid exige RERANK_BUDGET_USD, techo 30/día, key solo de env) + seams CANDIDATES_FILE/file:// + suite hermética. Implementado y verde offline 2026-11-14. PENDIENTE-LIVE: request-shape sin verificar (default fail-closed a 127.0.0.1:1) + aceptación top-1 ≥90% requiere queries reales en shell del humano (key fuera del alcance del agente, ADR-009).
- [ ] T4 PR `gt` a `forgejo`. Push lo hace el padre bajo sesión autorizada; merge humano.

## Acceptance (este slice)

- `odd/tasks/fetch-l35-rerank.md` existe con S1-S5 verbatim.
- `scripts/fetch-l4.sh` existe, ejecutable, `bash -n` + `--dry-run` verdes sin red.
- `git status` en este worktree muestra solo estos 2 archivos nuevos.
- Cero secretos en repo (solo nombres env).

## Log

- L1 (2026-11-14): S5 origina el proyecto (A observability + B infra local + OpenRouter rerank).
- L2 (2026-11-14): "si, me parece perfecto, pero seguro que no tenemos que hacer otro explore para projectos de github relacionados? quizas es ROI negativo usar searxng? o al contrario? analiza eso." + "no es momento de darle un nombre artistico? busca si hay projectos como este." + S4 FOSS replacement. Explore delegado y registrado en D1-D3/D6.
- L3 (2026-11-14): "pero entonces, no deberiamos usar otra alternativa a searxng? o incluso cambiar de searxng a la otra alternativa on-demand? se puede hacer eso? y no seria ideal ?" + "nucifraga, elegido!" Decisión: Nucifraga LOCKED como marca (D6). Switch on-demand: sí se puede, como fallback, no como reemplazo todavía.
- L4 (2026-11-14): "OPENROUTER_API_KEY env varibale ya esta exportada. dsi, segui con el lane y todos los T* que puedas, ejecutemos." Key ausente en shells del agente por diseño (ADR-009 + aislamiento de sesión): worker implementó T2+T3 offline-verificable (RED 35/10 → GREEN 45/45, shellcheck limpio, suite previa 11/11 intacta); live queda en shell del humano. Wart posterior: `search "q"` imprimía usage y seguía (warn-and-continue) — endurecido a subcomando aceptado + duplicado exit 2, suite 54/54.
- L5 (2026-11-14): endpoint verificado por el padre en docs oficiales (POST https://openrouter.ai/api/v1/rerank, body {model,query,documents,top_n}) — el "printf operational demand" era del agente, no del humano. Script defaultea al endpoint real con guards intactos; suite 54/54 (51/51 + 3 del wart de parsing). Incidente: el humano mostró el valor de la key en su terminal (`echo $VAR`) — rotation event, ver tarea de rotación.
- L6 (2026-11-14): scouting Decodo (free = $5 crédito ≈ 3.3K-10K req según modo, endpoints /scrape/map/crawl/search no Firecrawl-compatibles, /search $0.75/1K): relevante solo como fallback L4 de anti-bot/SERP, no desplaza CRW ni SearXNG; sin cuenta ni llamada hecha. Eval: `scripts/fetch-eval.sh` + `tests/fixtures/eval-queries.txt` (20 queries), verificado en mock (top1/top5/log, exit 2 sin key); live de 20 en shell humano con Nemotron :free.
- L7 (2026-11-14): eval 20 queries corrido por el humano, todo exit 0, $0. Medición del padre: top-1 perfecto 11/20, aceptable 16/20 (80%) — criterio 90% NO alcanzado. Fallos típicos: developer.wallbit.io ausente de candidatos (docs con 403 al fetch directo) y queries de entidad (Ondo, Fireblocks, comisiones) → SearXNG devuelve tangenciales. Hallazgo: score <0.10 correlaciona con miss (4/4). Gaps abiertos: log de eval sin candidates/documents por query, sin baseline Exa, sin doc de metodología. T3 sigue open hasta eval v2.
- L8 (2026-11-14): eval v2 implementado y verde 64/64 (RED 6/58): JSONL con candidates/documents/score_min/max, eval con low_confidence (<0.10), doc de metodología nuevo. Re-run live pendiente en shell humano con RERANK_MAX_CALLS=50 (21 usadas hoy + 20 = 41 ≤ 50).
- L9 (2026-11-14): eval v2 corrido por el humano (20/20 exit 0, $0, ~4min). Medición del padre: perfecto 11/20, aceptable 16/20 (80%) — criterio ≥90% NO alcanzado (igual que v1, ahora con causa). Clases: retrieval-miss 2 (API docs con 403 nunca en candidatos; Ondo con candidates=2/thin), rerank-miss 2 (TakeCard oficial #2, T&C comisiones #2, ambos con 10 docs). low_confidence capturó 7/7 flojos pero no el miss de TakeCard (spread .166-.197 sin floor). Next: guard candidates<5 → thin + A/B free-vs-lite solo sobre los 4 misses.
- L10 (2026-11-14): guard thin implementado (`RERANK_MIN_DOCS`, default 5): documents < piso tras la extracción y antes de todo HTTP → rerank no se llama, stdout `{query,results:[],thin:true}`, JSONL exit=0 + `thin:true`, exit 0 (veredicto, no error; `thin` va siempre en envelope y log). Suite 71/71 (RED 8/63 → GREEN), shellcheck sin warnings. Diseño A/B siguiente (lo corre el humano, `EVAL_MAX` innecesario con archivo de 4): los 4 misses × 2 legs — free default (Nemotron :free) vs lite con `RERANK_MODEL=mongodb/rerank-2.5-lite RERANK_BUDGET_USD=1`, `EVAL_LOG`/`FETCH_SMART_LOG` distintos por leg, ~$0.001 el leg lite; caveat: un query thin no llega al rerank en ningún leg (Ondo esperado thin → $0 y sin señal A/B, la comparación real son los 2 rerank-miss con ≥5 docs).
- L11 (2026-11-14): A/B corrido por el humano: leg free reproduce v2 + thin dispara en Ondo (exit 0, $0); leg lite exit 1 en 3/4 SIN causa en el log → gap honesto: el JSONL no guardaba HTTP code. Fix: campo `http_code` + contrato rerank↔caller por stdout (a prueba de subshell `set -u`), suite 75/75 + 11/11 + shellcheck. Pendiente humano: mirar dashboard OpenRouter (¿402 sin créditos?) y re-correr el leg lite; el log dirá el código.
- L12 (2026-11-14): veredicto de viabilidad con $0 cargados (el humano confirma: sin créditos). Testing construido: DONE (75/75 + 11/11 + shellcheck, 44 llamadas free live exit 0, guards probados live —thin, techo—, cron instalado, metodología + v2 medido). Criterio ≥90%: NO alcanzado (16/20 aceptable). Veredicto honesto: viable como reemplazo $0 con scope documentado (Q&A fintech sobre web accesible, 80% + flag low_confidence), NO como reemplazo blanket de Tavily/Exa — los 4 misses son de retrieval (docs con 403, corpus thin), y ningún rerank, pago o no, rankea lo que no se extrajo. El lite A/B queda bloqueado hasta cargar crédito; el techo free (50/día) ya demostró que el guard frena antes de gastar.
