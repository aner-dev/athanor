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

### crawl4ai (T2)

Image pinned by digest: `docker.io/unclecode/crawl4ai@sha256:0b05666882bfb67f45d559a5b827839c54127b74aedd723f8ab338a3571b5fc9` (never `:latest`). Deployed 2026-11-05 with `--shm-size=1g --network=host -e CRAWL4AI_API_TOKEN=...`. Auth via Bearer static token (AuthGateMiddleware).

Evidence (T2):
- 2-green crawls against `https://example.com` (success:true).
- Health: container up, application startup complete.
- RSS observed: ~11.3 GB without memory limit (container reports 11.33GB/29.31GB).
- Memory limit NOT applied: rootless podman lacks cgroup delegation in this environment (no crun, no user slice). Redeploy with `--memory=2g` once cgroup delegation is enabled.

### SearXNG (T3)

Image pinned by digest: `docker.io/searxng/searxng@sha256:ffad724acd87b8dd312328d18da88ddd42e5c4b1d23231594662620053c13cae` (never `:latest`). Config: `use_default_settings: true`, limiter off, json format enabled, google disabled day one. Deployed 2026-11-05 with `--network=host` and settings mount.

Evidence (T3):
- `/healthz` → 200.
- JSON query `?q=example&format=json` → 44 results.
- RSS observed: ~10.6 GB without memory limit.

## Observation (T4) — pending

Requires weeks of per-engine presence curves + P50/P99 latency. Not automatable in a single session.

## Quota-guard (T5) — pending

Skill-level rules landed in `fetch-strategy` SKILL.md. Drill (budget=0, prove paid abort + reroute) pending.

## Graduation drill (T6) — pending

Exa disabled, real research task, per-layer hit-rates. Pending.

## Watch-list (dated 2026-11-06)

- SlopSearX (infant, ~10★, Valkey + key-gated verticals) — re-evaluate at maturity (maintainer count >1, 6+ months activity).
- Degoog fallback — evaluate if SearXNG presence/latency fails T4 thresholds.
