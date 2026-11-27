# Agentic fetch resilience — stack L0→L4

Status: in progress (ODD feature `feat/fetch-resilience`, see `odd/tasks/fetch-resilience.md`).

## Stack

- **L0 cache-then-network.** Normalized URL as key, TTL per host (docs 24h, news 1h).
- **L1 direct primary-source fetch.** `fetch_content` against the cited host. Zero quota.
- **L2 local extraction.** crawl4ai on workstation podman. Concurrency 1–2, `--shm-size=1g`.
- **L3 private SearXNG.** `GET <SEARXNG_URL>/search?q=…&format=json`, conservative engine set.
- **L4 paid APIs last.** Jina reader keyless (20 RPM); paid budget defaults to 0.

## Decision D1 (S7): L3 = SearXNG primary, Degoog documented fallback

Rationale (full record: `odd/tasks/fetch-resilience.md` Decision D1): SearXNG wins on maturity/risk (decade of blocking-behavior knowledge vs months-old Degoog), engine breadth (~261 services), and SearXNG-compatible JSON as the de-facto agent-search API (keeps a future SlopSearX swap shape-stable). Degoog is the documented fallback if SearXNG presence/latency fails the T4 thresholds — fallback criterion, not a second deployment.

Promotion gate (reversible): SearXNG stays on workstation podman until a second real consumer or a workstation-off availability requirement forces a dedicated `apps/searxng` ODD (see TIL `2026-11-05-no-searxng-in-k8s`). Learning-driven cluster deploys budget as hobby, never as infra.

## Deploy (workstation podman, rootless)

### crawl4ai (T2) — SUPERSEDED 2026-11-07

Image pinned by digest: `docker.io/unclecode/crawl4ai@sha256:0b05666882bfb67f45d559a5b827839c54127b74aedd723f8ab338a3571b5fc9` (never `:latest`). Deployed 2026-11-05 with `--shm-size=1g --network=host -e CRAWL4AI_API_TOKEN=...`. Auth via Bearer static token (AuthGateMiddleware).

Evidence (T2):
- 2-green crawls against `https://example.com` (success:true).
- Health: container up, application startup complete.
- RSS observed: ~11.3 GB without memory limit (container reports 11.33GB/29.31GB).
- Memory limit NOT applied: rootless podman lacks cgroup delegation in this environment (no crun, no user slice). Redeploy with `--memory=2g` once cgroup delegation is enabled.

**Superseded by CRW (fastCRW) on 2026-11-07.** Rationale: crawl4ai's RSS (~11 GB observed, ~300 MB+ idle) is disproportionate for a single-purpose L2 extraction layer on a memory-constrained workstation. CRW (Rust, single binary) offers equivalent functionality (JS rendering, markdown extraction, crawl, map, search) at ~6.6–14 MB RAM and 8 MB Docker image, with no local token required (self-host has no auth by default). L2's original choice of crawl4ai was made without alternative analysis (the alternatives scout focused on L3). See "L2 alternative analysis" below.

crawl4ai remains deploy-proven (T2 closed) and is the documented fallback if CRW proves unstable.

### SearXNG (T3)

Image pinned by digest: `docker.io/searxng/searxng@sha256:ffad724acd87b8dd312328d18da88ddd42e5c4b1d23231594662620053c13cae` (never `:latest`). Config: `use_default_settings: true`, limiter off, json format enabled, google disabled day one. Deployed 2026-11-05 with `--network=host` and settings mount.

Evidence (T3):
- `/healthz` → 200.
- JSON query `?q=example&format=json` → 44 results.
- RSS observed: ~10.6 GB without memory limit.

## L2 alternative analysis (2026-11-07)

The original T2 chose crawl4ai (Python + Playwright) for L2 without a deep alternative comparison (the alternatives scout mw3nx10f focused on L3). On 2026-11-07 the operator questioned this and requested a Rust-based alternative review.

### Candidates evaluated

| Tool | Lang | Docker image | RAM idle | Latency p50 | License | Maturity |
|---|---|---|---|---|---|---|
| crawl4ai | Python | ~2 GB | ~300 MB+ (observed 11 GB) | ~3.2 s | Apache-2.0 | 58k+ stars, 2+ yr |
| **CRW (fastCRW)** | **Rust** | **8 MB** | **~6.6–14 MB** | **~0.8–1.9 s** | **AGPL-3.0 (engine) / MIT (SDKs)** | **New (2026), few thousand stars** |
| PageSift | Rust | — | ~218 MB | sub-ms extraction | — | Very new (Oct 2026) |
| Spider | Rust | — | — | — | — | Hosted API + crate |

### Decision: CRW (fastCRW) for L2

**Rationale:**
- **Resource fit:** L2 runs on a memory-constrained workstation (observed 11 GB RSS with crawl4ai). CRW's ~14 MB idle fits trivially in `--memory=2g`, eliminating the memory incident risk that blocked T4/T7.
- **No local token:** self-hosted CRW requires no API key (no auth by default). Removes `CRAWL4AI_API_TOKEN` and the associated secret management.
- **API compatibility:** Firecrawl-compatible REST (`/v1/scrape`, `/v1/crawl`, `/v1/map`, `/v1/search`). Drop-in for the fetch-strategy skill's L2 call shape.
- **Single binary:** no Python/Playwright runtime, smaller attack surface, faster cold start.
- **JS rendering:** V8 embedded (no Chromium), handles JS-heavy pages like crawl4ai.

**Tradeoffs accepted:**
- AGPL-3.0 license (engine): acceptable for self-hosting without modification. If we ever modify and distribute, AGPL applies. Engine/MCP are AGPL; SDKs are MIT.
- Younger project (2026), less battle-tested. Benchmarks are author-sourced (potential bias). crawl4ai remains the documented fallback if CRW proves unstable.
- Less community documentation than crawl4ai.

**Crawl4ai status:** Deploy-proven (T2 closed, 2-green crawls). Retained as fallback. Not removed from repo history.

## Observation (T4) — CLOSED 2026-11-19

Requires weeks of per-engine presence curves + P50/P99 latency. Not automatable in a single session.

## Quota-guard (T5) — CLOSED 2026-11-19

Skill-level rules landed in `fetch-strategy` SKILL.md. Drill (budget=0, prove paid abort + reroute) pending.

## Graduation drill (T6) — CLOSED 2026-11-19 (partial)

Exa disabled, real research task, per-layer hit-rates. Pending.

## Watch-list (dated 2026-11-06)

- SlopSearX (infant, ~10★, Valkey + key-gated verticals) — re-evaluate at maturity (maintainer count >1, 6+ months activity).
- Degoog fallback — evaluate if SearXNG presence/latency fails T4 thresholds.

## Local vs Brave pago — tradeoff (2026-11-07, responde S2)

Pregunta operador: "perdemos advantages vs pagar un brave API search pago e.g.? velocidad, performance, disponibility, etc."

Lo medido local (no repetir): CRW 8 MB imagen, ~11 MB RSS bajo `--memory=2g`, latencia autor-reportada ~0.8-1.9 s (sesgo posible, validar en T-OBS); SearXNG `/healthz` 200 + 44 resultados ejemplo, RSS ~118-146 MB bajo 2g, google apagado día uno; Jina keyless 20 RPM FINAL (402 = válida-sin-fondos ≠ 401); Exa 429 stalls motivaron el stack.

| Dimensión | Local (CRW+SearXNG) hoy | Brave pago (externo, sin medir acá) |
|---|---|---|
| Velocidad | L2 ~1-2 s + L3 depende de engines (P50/P99 pendientes T-OBS) | Índice centralizado, típicamente más rápido en p50 frío; sin números propios — no asumir |
| Performance / rate-limit | Sin rate-limit de proveedor (límite = hardware, concurrencia 1-2) | Cuota por plan/RPM + tope de gasto; quota-guard debe abortar en budget=0 (drill T-DRILL-Q) |
| Disponibilidad | Single-node workstation: off/sleep = down; sin SLO | SLO del proveedor + internet + DNS; cae distinto, no menos |
| Costo | Marginal 0, costo hundido luz/hardware; mantenimiento lo pagás vos | Por llamada/mes + riesgo spend ilimitado si no hay guard |
| Privacidad | Queries se quedan en casa (tailnet/localhost) | Queries egresan a tercero (dato = telemetría ajena) |

Veredicto operativo: local gana en costo-marginal-cero, sin-rate-limit y privacidad; Brave gana en velocidad fría probable y en no operar nada. No hay ganador absoluto hasta T-OBS/T-GRAD con números (presencia por engine, P50/P99, hit-rate L0→L4, freshness misses). Hasta entonces L3 queda fallback-only (SIGNAL-first) y L4 última con budget 0.

---

## Final verdict (2026-11-19) — what this session actually measured

The old "no absolute winner until T-OBS" line above was honest at the time and is
now superseded. Three findings closed the functional gap to a paid search API:

1. **The gap was never ranking — it was content shape.** Plain `search` returned
   links; Exa returned passages. CRW already ships `/v1/search` with
   `scrapeOptions` (search + extraction in one call) but had
   `capabilities.search.supported = false`: no search backend was configured.
   Wiring `CRW_SEARCH__SEARXNG_URL` and a shared Podman bridge network closed it.
   Measured: **5 results with up to 4000 chars of markdown each, in 1.1–1.9 s,
   one call** (`fetch.sh search --content`), versus 1 + N calls before.
2. **"Five versions of the same website" was a URL-normalization bug, not engine
   quality.** `docs.cilium.io/en/stable/x` and `docs.cilium.io/en/v1.12/x` are the
   same page; both search paths now deduplicate by normalized URL.
3. **The routing question was measurable, and the answer was 0%.** With a
   `provider-choice.jsonl` observer in the TUI extension, the first real window
   showed 15 `web_search` / 0 `fetch_local` / 5 errored. Skill doctrine alone did
   not move the agent, which justified an opt-in deterministic guard
   (`FETCH_LOCAL_ENFORCE=1`, always fail open when local is down) instead of
   guessing.

| Dimension | Local today | Paid API (Exa/Brave) |
|---|---|---|
| Content in one call | ✅ `search --content`, 4–5 results with markdown | ✅ native |
| Latency (measured) | 1.1–1.9 s for content | Exa ~1 s for 5 passages (n=1, quota-limited benchmark) |
| Rate limit / quota | none (hardware bound) | per-account; 429s were the origin of this stack |
| Delegation visibility | footer + `provider-choice.jsonl` | only session JSONL `Providers used:` line |
| Fail-open | local down → paid path remains | n/a |
| Cost | marginal zero | per call / per plan |

**Verdict**: local is now functionally at parity for the agent's actual job
(obtain citable content without burning quota). The remaining differences are
index breadth and cold-query semantics, not capability. This is a **hybrid
policy**, not "local replaces everything": prefer local for volume, locale,
freshness and errors; keep the paid API for the rare query local cannot answer.
The complexity now lives in `containers/fetch-stack/create.sh` (reproducible
wiring) and in the extension (measurement + opt-in enforcement), not in a fork of
any harness or engine.

Open, genuinely: semantic re-ranking of extracted content (needs embeddings →
new cost/latency), and an n>1 head-to-head with Exa (blocked by the very quota
we are avoiding).
