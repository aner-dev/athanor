# feat/fetch-resilience — self-hosted agent fetch stack (L0→L4)

Status: In progress. Branch: `feat/fetch-resilience` (base `forgejo/main@c2445cad`). T2+T3 deployed 2026-11-05; T4 blocked (weeks); T5/T6/T7 pending.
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
- [x] T2 (S5): crawl4ai on podman — deployed 2026-11-05 (DEPLOY-PROVEN, retained as fallback). Image pinned by digest `docker.io/unclecode/crawl4ai@sha256:0b05666882bfb67f45d559a5b827839c54127b74aedd723f8ab338a3571b5fc9`. Evidence: 2-green crawls against `https://example.com` (success:true). RSS observed ~11.3 GB without memory limit.
- [ ] T2b (S5, 2026-11-07): L2 switched to CRW (fastCRW, Rust) — see `docs/research/agentic-fetch-resilience.md` "L2 alternative analysis". Image pinned by digest `ghcr.io/fastcrw/crw@sha256:21d9f9d4f9cca98f4c2e2499e5c00e14034f7395db07fef49ac86ecdb139175d` (never `:latest`; digest resolved 2026-11-07 via rootful-socket `image inspect`). Endpoint: `POST /v1/scrape` with `{"url":...,"formats":["markdown"]}`. No local token (self-host auth off by default). Memory: ~14 MB idle, fits in `--memory=2g` trivially. Task: deploy rootful, smoke, update fetch-observation T-REDEPLOY. crawl4ai remains fallback.
- [x] T3 (S5+D1): SearXNG on podman — deployed 2026-11-05. Image pinned by digest `docker.io/searxng/searxng@sha256:ffad724acd87b8dd312328d18da88ddd42e5c4b1d23231594662620053c13cae` (never `:latest`), `use_default_settings: true`, limiter off, json format enabled, google disabled day one. Evidence: `/healthz` → 200; JSON query `?q=example&format=json` → 44 results. RSS observed ~10.6 GB without memory limit (same cgroup caveat as T2).
- [ ] T4 (S5): observation window (REQUIRED, weeks) — BLOCKED: requires weeks of per-engine presence curves + P50/P99 latency. Cannot be automated in a single session. Per-engine presence vs searches/24h + /1h with kinorai budgets as starting thresholds; SearXNG P50/P99 vs engine count; crawl4ai RSS/worker. Degoog-fallback criterion evaluated HERE. Evidence: weekly presence curves, latency log. Operator must run and collect over weeks.
- [ ] T5 (S6): quota-guard — skill-level rules landed in `fetch-strategy` SKILL.md. Drill (budget=0, prove paid path aborts and traffic reroutes free/local) pending operator execution. Evidence: drill log.
- [ ] T6 (S1+S5): graduation drill — Exa disabled, real research task, measure hit-rate per layer L0→L4 + freshness misses. Pending operator execution (requires T4 observation window closed). Evidence: drill report with per-layer hits/misses. T6 green promotes L3 to primary path; L4 stays last under quota-guard.
- [ ] T7: close-out — skill + refs + decision records (D1 + engine set + budgets confirmed) committed; research doc created at `docs/research/agentic-fetch-resilience.md` with measured numbers; watch-list dated. Redeploy debt (recorded 2026-11-06, blocks T7 close): quadlet per service, `.env.example` with names only, smoke one-liner — LANDED on main (d5f9e6d4 partial + 1d0ee56f/7dea086e/9e5612c8); this slice standardizes the CRW host port (3001), adds OpenRC service + README install matrix. T2/T3 stay closed as deploy-proven. Final close-out pending T4/T5/T6 completion.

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
L2: 2026-11-05 — T2+T3 deployed on workstation podman (rootless). T2 crawl4ai: 2-green crawls (example.com). T3 SearXNG: /healthz 200, JSON query 44 results, google disabled. Blocker: rootless podman lacks cgroup delegation → memory limits (--memory=2g) not applied; observed RSS ~11.3 GB (crawl4ai) and ~10.6 GB (searxng). Containers stopped to free RAM; operator must enable cgroup delegation (or install crun) and redeploy with --memory limits. Research doc created at docs/research/agentic-fetch-resilience.md. T4 blocked (weeks), T5/T6/T7 pending.
L3: 2026-11-06 — reviewer pass: T2/T3 confirmed deploy-proven; redeploy debt recorded in T7 (quadlet + env template + smoke). TIL `2026-11-06-podman-rootless-cgroup-delegation` (cgroupfs manager, no crun, no user.slice — `--memory` silently unenforced). Research doc: D1 rationale summarized + promotion gate + dated watch-list. Rebased onto forgejo/main clean.
L4: 2026-11-09 — reconcile: main landed d5f9e6d4 (quadlets+env+smoke, partial) + 1d0ee56f (L2->CRW) + 7dea086e (digest pin) + 9e5612c8 (registry air-gap) after this branch diverged; merged forgejo/main into feat/fetch-resilience (private, no upstream). This slice: runtime setup verified (searxng :8080 + crw :3001, smoke green, cron @reboot + unless-stopped), crw host port 3000->3001 (forgejo fwd conflict pid 10482, untouched), openrc/fetch-stack service (Artix), README install matrix (Arch quadlets), smoke.sh default 3001. Route: direct inline — single module containers/fetch-stack, all files already read (<=2 areas, no scouts).
