# Agentic fetch resilience — research

Status: Researched 2026-11-05 (scout mw3nmx62). No implementation yet.
Home decision: single doc under `docs/research/`; promote to `docs/gaps/` only when 3+ harness-gap docs with this shape exist (rule of three — no premature taxonomy).

## Necessity (operator's words)

- "Que sentido tiene que un agente tenga rate limits para fetchear internet? quiza es rate limit del 'tool usage' que hace para ese internet fetching especifico?"
- "no deberiamos tener un workaround para permitir que una vez alcanzado el rate limit el agente use un .md agentic skill y/o harness local para mejorar su internet fetching y SIN rate limiting?"
- "hay que crear un 'docs/<dir>' especifico para los 'gaps funcionales' que encuentro en gentle-shell y CLI agentic workflow en general"

Mechanism (established this session): limits are per-backend API quotas (provider-side, key/tier/window) — Exa HTTP 429 stalls the session; unkeyed providers are dead, not degraded; `web_search` has no automatic fallback. The fragility is architectural (single path, no cache, no local-first), not a permission problem. Fix = fallback chain, not entitlement.

## Findings (primary sources)

- **SearXNG** (`github.com/searxng/searxng`, `docs.searxng.org`): metasearch over ~261 services, no own index; agent API `GET /search?q=…&format=json` (must be enabled in `settings.yml`; public instances often disable JSON). Single-node cost: Python + Granian/uWSGI + Valkey, sub-GB idle, official Compose. Self-hosting does NOT remove upstream blocking: docs state SearXNG "is classified as a bot itself… receives a CAPTCHA or is blocked" (`admin/searx.limiter.html`); private instances get control but IP-reputation stays (`own-instance.html`); CAPTCHA-solving via SOCKS/SSH tunnel documented (`admin/answer-captcha.html`). Stable set from a homelab IP: Bing/Brave/Mojeek/DuckDuckGo HTML + verticals (Wikipedia/StackExchange/arXiv); Google unreliable. Scraping HTML endpoints is against upstream TOS — rotation/proxies the only lever, low ceiling on one residential IP.
- **YaCy** (`github.com/yacy/yacy_search_server`): true P2P index + crawler/Solr, Java, heavy for what it gives; independent 2025–26 assessments converge: tiny/stale index. Niche: scoped corpora (intranet, curated seeds), NOT open-web search. Rejected for this need.
- **Jina Reader** (`github.com/jina-ai/reader`): `GET r.jina.ai/<url>` → LLM markdown; `s.jina.ai/<query>` → search+top-5. Limits (`jina.ai/api-dashboard/rate-limit/`): reader 20 RPM keyless → 500 RPM free key → 5000 premium; search 100 RPM fixed. A free key (email) removes the practical reading ceiling. Self-host OSS exists (stateless or MinIO cache) but advanced paths (proxies, Cloudflare rendering, VLM) assume third-party keys.
- **Firecrawl** (`github.com/firecrawl/firecrawl`): self-host = API + workers + Playwright + Redis + RabbitMQ + Postgres (+optional FoundationDB); no minimum host size published; screenshots/page-actions/Agent/Browser are Cloud-only or separately operated (`#1028`, `#1222`). Heaviest option with capability gaps — skip unless its API shape is required.
- **crawl4ai** (`github.com/unclecode/crawl4ai`, Apache-2.0): library or Docker server, local Playwright rendering, `result.markdown`, no key for local use; cloud only adds managed browsers/proxies + search (1000 free credits/mo). Best zero-quota local story; cost = CPU/RAM, fine at agent rates (1–2 concurrent crawls).
- **MCP fallback harnesses**: `charley-forey/web-search-mcp` (multi-provider `tavily|brave|exa|serper|duckduckgo|searxng`, `SEARCH_PROVIDER_FALLBACK` chain + ensembling, SSRF-safe fetch, SQLite memory, injection-defense wrapping — exactly the requested pattern); `SK-DEV-AI/websearch` (parallel fan-out + consensus-merge + local rerank); `sailaoda/search-fusion-mcp` (priority routing + failover); `DmitriyOT/mcp-web-search` (fallback vs merge modes, stealth pool, proxy support). Reference servers (`modelcontextprotocol/servers:src/fetch`) are fetch-only — fallback/caching lives in third-party servers.
- **Skill packaging**: open standard `agentskills.io` (spec + Anthropic rationale): dir + `SKILL.md` (frontmatter `name` ≤64ch matching dir + `description` ≤1024ch what+when + optional `license|compatibility|metadata|allowed-tools`) + `scripts/|references/|assets/`; discovery preloads name+description (~100 tokens). No named "fetch-strategy" standard exists, but the mechanism fits exactly (crawl4ai already ships an AI-Assistant Skill); validate with `skills-ref validate`.

## Recommended stack (single node, privacy-sensitive, cost-aware)

- **L0 cache-then-network**: SQLite/KV keyed by normalized URL + TTLs; hits serve zero network.
- **L1 direct primary-source fetch**: `fetch_content`/curl with UA rotation against cited hosts (repos, docs, specs). Zero quota, freshest, TOS-cleanest. Local markdown extraction (trafilatura/readability-equivalent).
- **L2 local extraction**: crawl4ai library/server on-node for JS pages, PDFs, Office. CPU/RAM only. (Jina OSS container optional.)
- **L3 self-hosted SearXNG**: private Docker, JSON enabled, conservative engine set, Valkey limiter on. Keyless metasearch, no per-query $, no third-party profiling. Residual: upstream CAPTCHA/IP blocks.
- **L4 paid APIs last**: Jina free key (reader 500 RPM) first; metered search (Exa/Tavily/Brave) only on L0–L3 miss. Keys via SOPS/Teller, never printed.
- Self-host cache + SearXNG + crawl4ai; pay nothing initially; mint only Jina free tier early. Skip Firecrawl self-host and YaCy-for-open-web.

## Honest residual limits (no stack removes these)

Upstream blocking of datacenter/single IPs; JS/bot-wall pages needing residential proxies; index freshness (metasearch inherits it); site TOS on scraping; provider 429s without multi-key rotation.

## Roadmap (not authorized — decision pending)

1. L0+L1 as a `fetch-strategy` skill (ordered procedure + per-provider env keys + cache rule + robots/TOS note), spec-conformant, validated.
2. L2 crawl4ai on-node (library first, server if concurrent use justifies).
3. L3 private SearXNG with measured per-engine CAPTCHA/block rates over weeks (open question from scout).
4. L4 keys only on L0–L3 miss evidence; Jina free key first.

## Open questions

- Per-engine usability from a homelab IP over weeks (measured block rates)?
- SearXNG fan-out/latency budget keeping agent UX acceptable (3–5 engines)?
- crawl4ai concurrency ceiling on this node before RAM/PSI degrades?
- Does Pi skill discovery accept `allowed-tools`/fallback-order fields as written?
