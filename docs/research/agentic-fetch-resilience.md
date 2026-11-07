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

## Observation (T4) — pending

Requires weeks of per-engine presence curves + P50/P99 latency. Not automatable in a single session.

## Quota-guard (T5) — pending

Skill-level rules landed in `fetch-strategy` SKILL.md. Drill (budget=0, prove paid abort + reroute) pending.

## Graduation drill (T6) — pending

Exa disabled, real research task, per-layer hit-rates. Pending.

## Watch-list (dated 2026-11-06)

- SlopSearX (infant, ~10★, Valkey + key-gated verticals) — re-evaluate at maturity (maintainer count >1, 6+ months activity).
- Degoog fallback — evaluate if SearXNG presence/latency fails T4 thresholds.
