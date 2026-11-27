# feat/fintech-observability — agentic observability Takenos/Wallbit + hardening fetch-stack

Status: In progress. Branch: `feat/fintech-observability` (base `forgejo/main`). Lane: operator workstation (podman, rootless) — NOT cluster workloads. No Flux, no k3d.
Parent tracks: `odd/tasks/fetch-resilience.md`, `odd/tasks/fetch-observation.md`.

## Objective

Watcher agéntico diario para nuevas features fintech (Takenos sin API pública, Wallbit con API pública) + hardening del fetch-stack (OTel filelog→OTLP + Steel como L2-bis). Un solo documento vivo en este branch.

## Specs (verbatim usuario)

- S1: "takenos añadio nuevas formas de inversion. Bitcoin, chips de AI, paquetes, acciones, bonos de EE.UU."
- S2: "podes fetchear en internet info? o no expone eso takenos? hay una forma agentica y automatizada de poder fetchear nuevas features de takenos y analizarlas con agentes en mi gentle-shell harness? misma pregunta con wallbit"
- S3: "lee containers/fetch-stack, nose si se relaciona con el web_search tool que mencionaste"
- S4: "existen agentic skills y data objetiva afuera en internet sobre web scraping? deberiamos quiza usar ciertos frameworks de web scraping para extender, refinar y mejorar el fetch-stack?"
- S5: "no es mejor darle un nombre artistico o en clave? todos los projectos de github tienen nombres unicos, no funcionales como este. analiza ese cambio de nombre tambien"
- S6: "si, crea todo" + "no podes tambien crear el ODD para los patterns OTel de netdata/skills, añadir steel para endurecer takenos/wallbit ?"
- S7: "entiendo a Exa como un MCP server publico y con una free tier que da tool calls que mejoran significativamente el 'internet searching' por agentes, es esto correcto? o no? porque, fetch-stack fue pensado como la solucion local para cuando Exa free tier llega rate limit, pero, no deberia ser un MCP server? creo que fetch-stack NO es lo que creo que es. Analiza su code y dame la sintesis funcional de lo que es ahora, quiza debemos refactorizalo"

## Decisions

- D1 (un-doc-por-branch): este doc cubre Track A (fintech watcher) + Track B (otel-steel) como secciones. No hay segundo `odd/tasks/*.md` vivo en este branch.
- D2 (nombre): sin rename de path. `containers/fetch-stack` se queda funcional (grepeable, ADR-007). Codename solo como alias en README si se quiere (ej. `Athanor Lens`). Renombrar path rompería quadlets, cron, openrc, skill `fetch-strategy`, docs. Costo > beneficio con un solo consumidor.
- D3 (Exa vs fetch-stack): parcialmente correcto. Exa existe como API + MCP público (`https://mcp.exa.ai/mcp`, tools `web_search_exa`, `web_fetch_exa`, keyless 2 QPS / 50-día por IP, con key propia se bypassea). En este harness Exa se usa como provider de `web_search`, no como MCP (0 MCP servers habilitados). fetch-stack NO es MCP server: es CLI (`scripts/fetch.sh search|scrape`) + 2 contenedores podman workstation (CRW L2 :3001 + SearXNG L3 :8080) + skill de doctrina, budget-zero en código (`exhausted()` sale 1, no hay rama pagada). TTL único 86400, sin L1/L4 en script. Refactor a MCP: no. Envoltorio MCP delgado opcional a futuro vía `save-script`, pero el contrato HTTP+CLI ya es la API. Política MCP vigente restringe bloat.
- D4 (Steel): L2-bis opcional, no reemplazo de CRW. Apache-2.0, browser real con sesiones/fingerprint/proxy por sesión, útil donde CRW da 403 (Takenos help, Wallbit docs). Costo ≥4GB RAM, ~200-500MB por sesión, beta pública, pin por digest obligatorio. Pilot separado.
- D5 (OTel): patrón `filelog` + `json_parser` sobre JSONL existente (`fetch.sh log_call`, `probe.sh`), derivados `fetch_calls_total{layer,cmd,exit}` + histograma `latency_ms`. Sink: VictoriaMetrics/VictoriaLogs ya existentes (`observability-query`), no Netdata como destino. netdata/skills aporta naming/mapping, no infra nueva.

## Síntesis funcional fetch-stack (actual)

1. Qué es: fetching local-first para agentes: L0 cache sha256 (`~/.cache/fetch-stack`, TTL 86400) → L2 CRW `POST /v1/scrape {url,formats:[markdown]}` → L3 SearXNG `GET /search?format=json`, log JSONL en `~/.local/state/fetch-stack/calls.log`, `probe.sh` 3 queries × 7 engines diario.
2. Qué no es: no es MCP server, no tiene L1 directo ni L4 pagado en código, no agrega métricas OTel, no hace TTL por host (skill dice docs 24h/news 1h, script usa uno solo).
3. Dónde vive: podman workstation, nunca cluster. Hoy rootful vía socket para que `--memory=2g` sea real; quadlets rootless como target.
4. Cómo se llama: `fetch.sh search "q"` → `{query,results:[{title,url,content}]}`; `fetch.sh scrape URL` → `{url,markdown}`.

## Tasks

- [x] T1 (S1-S7): este doc como commit #1. Route: inline. Acceptance: doc existe, S# verbatim, D1-D5 explícitas.
- [x] T2 (S2,S6): `scripts/fintech-watch.sh` skeleton `--cron quiet`, 5 URLs fijas, usa `fetch.sh` L0/L2/L3, snapshot sha256 en `~/.cache/fintech-watch`, diff, log JSONL en `~/.local/state/fintech-watch/calls.log`, `NTFY_URL` requerido sino exit 2 hacia `athanor-services`, nunca imprime secretos (`WALLBIT_API_KEY` solo nombre). Route: inline (1 archivo <150 líneas). Acceptance: `bash -n` verde + `--help` + `--dry-run` exit 0 sin red.
- [ ] T3 (Track B OTel): mapping filelog→OTLP + ejemplo de query `observability-query` (`fetch_calls_total`, p50/p99 `latency_ms`). No implementado en este slice. Siguiente PR.
- [ ] T4 (Track B Steel): pilot L2-bis con digest pin, compose podman, criterio `403-takenos-resuelto`. No implementado en este slice. Requiere decisión de RAM/host.
- [ ] T5: verificación L1-L4 en este slice + base-integrity + PR `gt` a `forgejo`. Push/PR los ejecuta el padre bajo sesión autorizada; merge queda humano.

## Acceptance (este slice)

- `odd/tasks/fintech-observability.md` existe con S1-S7 verbatim.
- `scripts/fintech-watch.sh` existe, ejecutable, `bash -n` verde, `--dry-run` verde sin red.
- Cero secretos en repo (solo nombres env).
- `git status` muestra solo estos 2 archivos nuevos en este worktree.

## Log

- L1 (2026-11-14): petición original verbatim S1+S2: "takenos añadio nuevas formas de inversion. Bitcoin, chips de AI, paquetes, acciones, bonos de EE.UU. podes fetchear en internet info? o no expone eso takenos? hay una forma agentica y automatizada de poder fetchear nuevas features de takenos y analizarlas con agentes en mi gentle-shell harness? misma pregunta con wallbit"
- L2 (2026-11-14): "si, crea todo. Pero, no podes tambien crear el ODD para los patterns OTel de netdata/skills, añadir steel para endurecer takenos/wallbit ?" + S3-S7. Decisión: un solo doc vivo (D1), sin rename (D2).
