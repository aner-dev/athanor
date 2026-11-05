# feat/fetch-resilience — self-hosted agent fetch stack (L0→L4)

Status: Planned. Branch: `feat/fetch-resilience` (base `forgejo/main@c2445cad`).
Lane: operator workstation tooling (podman, rootless) — NOT cluster workloads. No Flux, no k3d, no cluster writes. Push/PR/merge stay human.

## Objective

Remove the single-path fragility of agent web-fetching (one provider per call, Exa 429 stalls, unkeyed providers dead, no fallback/cache/local-first) with an ordered zero-quota-first stack: L0 cache → L1 direct primary-source fetch → L2 local extraction (crawl4ai) → L3 self-hosted metasearch → L4 paid APIs last, guarded by a quota circuit-breaker. Every layer observable, tested, measured — observation is a requirement, not a garnish.

## Specs (operator's words, verbatim)

- S1: "no deberiamos tener un workaround para permitir que una vez alcanzado el rate limit el agente use un .md agentic skill y/o harness local para mejorar su internet fetching y SIN rate limiting?"
- S2: "hay que crear un 'docs/<dir>' especifico para los 'gaps funcionales' que encuentro en gentle-shell y CLI agentic workflow en general" (decided: single doc under `docs/research/`, promote to `docs/gaps/` only at 3+ gap docs — rule of three; lives in `docs/research/agentic-fetch-resilience.md`).
- S3 (Q1): "docker nunca se usa en el cluster, recordá eso que es estandar. Asi que cual recomendas? podman local?" → decided: podman rootless on workstation (see Constraints).
- S4 (Q2): Jina key with 10,000,000 free tokens, "la usamos?" → decided: YES, reader path only (see T1).
- S5 (Q4): "Todo esto tiene que tener observability, ser testeado, analizado y medido." → accepted as ODD requirement: every layer ships with its metrics + measurement plan (see Acceptance).
- S6 (Q5): "quiero que idealmente cuando apenas empiece una cuota paga se desactive/aborte completamente. Deberiamos planear un 'proxy' de free-tiers o algo asi para que el agente routee at runtime a la otra free-tier o local podman setup? ya esta en el plan eso?" → NOT in plan; added as quota-guard scope (see T5). Spending cents is fine; unbounded spend is not — paid quota hard-aborts, traffic reroutes to free-tier/local.
- S7 (Q3): "degoog vs. searxng. No tengo informacion suficiente para hacer el rationale aun, asi que quiero que re-analises tu recomendacion y expliques tu recomendacion final y su porque. Y que obviamente sea documentado." → decided below, this document is the record.

## Decision D1 (S7): L3 = SearXNG primary, Degoog documented fallback

Re-analysis against both scouts (mw3nmx62 findings + mw3nx10f verification). Dimensions:

- Agent API: Degoog has documented JSON + official MCP sidecar; SearXNG has proven `format=json` + third-party MCP servers already speaking `searxng` (e.g. `charley-forey/web-search-mcp` lists it). Tie for a skill that calls HTTP.
- Maturity/risk: SearXNG is a decade-old project with a large operator community and a decade of blocking-behavior knowledge; Degoog is months old (2026-03, single org, fast-star hype risk). SearXNG wins decisively — the blocker/IP-reputation problem is the core risk of L3, and lived knowledge beats packaging.
- Engine breadth: SearXNG ~261 services / 81 enabled by default; Degoog's engine count is unverified (gap noted, not assumed). Research quality scales with breadth. SearXNG wins.
- Future-proofing: SearXNG-compatible JSON is the de-facto agent-search API (SlopSearX clones it). Choosing SearXNG keeps a future swap to SlopSearX (watch-listed: infant, ~10★, Valkey + key-gated verticals) without changing the skill's call shape. Degoog's API is its own.
- Packaging/resource: Degoog wins (single container vs Python+Valkey), but packaging matters less when the consumer is a skill calling HTTP on localhost. Both run under podman rootless.
- Rejected: Websurfx (non-SearXNG JSON, self-declared missing images/categories, Redis-mandatory, x86_64-only), Blend/Navar (PyPI-only, no repo, Navar key path unverifiable — unauditable), Mojeek-as-replacement (architecture error: it is an upstream engine with paid-key API, complements a metasearcher, never replaces one).

Verdict: SearXNG primary; Degoog is the documented fallback if SearXNG presence/latency fails the T4 thresholds after the observation window (fallback criterion, not a second deployment). SlopSearX stays on watch-list; re-evaluate at maturity (maintainer count >1, 6+ months activity).

Addendum 2026-11-05 (cluster-vs-workstation, decided): SearXNG does NOT go to `apps/` — with one known consumer (operator agents + phone via tailnet), cluster deployment is negative ROI (full apps/ ceremony vs ~zero collectible benefit; tailnet access works identically from workstation via `tailscale serve` — uptime decides plane, not VPN). Workstation decision is REVERSIBLE via explicit promotion gate: second real consumer or availability requirement with workstation off → dedicated `apps/searxng` ODD (app-template, CNP, storage, ESO) using the k8s reference repo as migration pattern. Learning-driven cluster deploy budgets as hobby, never as infra.

## Constraints

- Podman rootless on the workstation ONLY (S3, cluster standard: docker never in cluster; these are operator tools, not cluster workloads — no Flux, no manifests). Autostart via quadlets; secrets via 600 env files, never in repo; image/container configs without secrets may live in repo.
- Secrets: names only in docs/code. Jina/Brave keys minted by the human (account ceremonies), stored via Teller/SOPS; agents use env-var names only, never print values.
- SIGNAL-first applies to the skill's L3/L4 usage: new layers start as fallback-only (never primary path) until their observation window closes green.
- Quota-guard (S6): no paid call without an explicit remaining-budget check; default paid budget is ZERO until a drill justifies spend; on budget breach, hard-abort paid path + reroute free/local + log the event. Cents are fine; unbounded is not.
- Commits `git commit -S -s`, Conventional Commits, no AI trailer.

## Tasks

- [x] T0 (S1): `fetch-strategy` skill — LANDED f17bfba4 (SKILL.md + references/engines.md). Validated manually against agentskills.io (name==dir, required fields only, description 303ch, body <5000w); `skills-ref` not installed — validation is manual until the runner exists. Route: inline (single doc + refs).
- [x] T1 (S4): Jina reader path — CLOSED 2026-11-05 as keyless-FINAL (not degraded-pending): copy-button paste → `len=65` + `probe:402`. 402 = key VALID, account unfunded (vs 401 = bad key — distinction that would have saved three rounds). New-key 65ch format obsoletes the 53-char assumption. Funding rejected per quota-guard (top-up minimums vs cents-only stance); keyless 20 RPM is the real free tier and suffices. `JINA_API_KEY` stays optional-for-if-funded.
- [ ] T2 (S5): crawl4ai on podman — rootless container, `--shm-size=1g`, `limits.memory 1.2–2G`, `max_concurrent=1–2`, memory dispatcher on. Post-deploy operator pastes: `free -h`, `nproc`, `docker/podman info`, `loadavg`, container stats at concurrency 1 vs 2. Evidence: stats + 2-green/... runs.
- [ ] T3 (S5+D1): SearXNG on podman — private instance, JSON enabled, conservative engine set (duckduckgo, mojeek, wikipedia/wikidata; brave ONLY if its free key exists per Q2; bing only if residential IP proves clean; google OUT day one). Limiter off (single-operator private instance). Evidence: `/health` + JSON query log.
- [ ] T4 (S5): observation window (REQUIRED, weeks) — per-engine presence vs searches/24h + /1h with kinorai budgets as starting thresholds (google ≤40/24h+≤15/h, brave ≤33/day stretched, wiki ≤10/min); SearXNG P50/P99 vs engine count (drivers: `request_timeout 2.0s`, `max_request_timeout 10.0s`); crawl4ai RSS/worker. Degoog-fallback criterion evaluated HERE against these numbers. Evidence: weekly presence curves, latency log.
- [ ] T5 (S6): quota-guard — skill-level rules first (paid-last order, budget-check-before-call, abort+rereoute+log on breach); optional tiny local counter-proxy ONLY if skill rules prove insufficient (no premature infra). Drill: simulate breach (budget=0), prove paid path aborts and traffic reroutes free/local. Evidence: drill log.
- [ ] T6 (S1+S5): graduation drill — Exa disabled, real research task, measure hit-rate per layer L0→L4 + freshness misses; paid trigger = freshness miss that hurts, approved against the number, not anxiety. Evidence: drill report with per-layer hits/misses. T6 green promotes L3 to primary path; L4 stays last under quota-guard.
- [ ] T7: close-out — skill + refs + decision records (D1 + engine set + budgets confirmed) committed; research doc updated with measured numbers; watch-list (SlopSearX, Degoog fallback) dated for re-evaluation.

## Acceptance

- Each layer observable: L0 hit-rate, L1 direct-fetch success, L2 worker RSS/concurrency, L3 per-engine presence + P50/P99, L4 spend (must read 0 until T6 justifies).
- T4 curves exist (weeks, not days) before L3 becomes primary path; Degoog-fallback criterion answered with numbers.
- T5 drill proves paid abort + reroute; T6 drill proves per-layer hit-rates.
- `git status` clean except committed slices; no secrets in repo (grep for key patterns before every commit touching skill/config).

## Checks

- `skills-ref validate fetch-strategy/` (or documented equivalent) on T0.
- Podman secret hygiene: `rg -i 'key|token|secret' <skill/config>` before each commit — names only.
- Base integrity per `scripts/check-base-integrity.sh --base forgejo/main --all` before any push request.

## Log

L1: 2026-11-05 — operator answered Q1–Q5 (podman rootless; Jina free key approved for reader path; weeks-long observation REQUIRED with per-layer observability; quota-guard with hard-abort on paid spend added as scope; Q3 delegated to re-analysis → D1 SearXNG-primary/Degoog-fallback, documented above). Branch `feat/fetch-resilience` created via `wt switch --create feat/fetch-resilience --base forgejo/main` (c2445cad); this plan is commit #1. Curated context: `docs/research/agentic-fetch-resilience.md` (stack L0–L4, scout mw3nmx62) + T1 scout mw3nvqx0 (ceilings, sizing, skill-spec, kinorai budgets) + alternatives scout mw3nx10f (Degoog-adopt-hybrid, SlopSearX-consider, Websurfx/Blend-reject, Mojeek-upstream-correction). Push/PR/merge human.
Commits: f47849a5 docs(odd): fetch-resilience execution plan with T0-T7 (plan as commit #1, +68).
