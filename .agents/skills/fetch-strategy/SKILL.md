---
name: fetch-strategy
description: >
  Ordered internet-fetch fallback for agents (cache → direct primary-source
  fetch → local CRW (fastCRW) → private SearXNG → paid APIs last) with quota-guard
  rules. Use when web_search hits a rate limit, a provider has no key, a task
  needs extracted content rather than links, or a research task needs resilient
  fetching without spending quota blindly.
license: Apache-2.0
---

# Fetch Strategy

You fetch through an ordered chain, cheapest-first. Never start at L3/L4 when
L0–L2 can answer. Each layer's env keys are names only — values live in the
operator's store (see Quota-guard), never in transcripts.

**Primary caller.** Prefer `scripts/fetch.sh search|scrape` from the repo root:
it implements L0/L2/L3 below with budget-zero enforced in code (cache → CRW →
SearXNG, paid path absent). Hand-rolled curl against the endpoints is the
fallback for when the script cannot run.

**Prefer `search --content` for anything you will read.** Plain `search` returns
links; `search --content` returns the same envelope with each result's extracted
markdown already inside, in one call (CRW `/v1/search` + `scrapeOptions`). It
costs about the same as a plain search and saves one request per result you would
otherwise have to scrape. Results are deduplicated by normalized URL, so
`docs.example.com/en/stable/x` and `docs.example.com/en/v1.12/x` arrive once, not
as two “different” pages. Both paths drop host-less URLs and fall back to links
when CRW has no search backend configured.

**Local-first, and say which one you used.** When a `fetch_local` tool is
available (the extension that wraps `scripts/fetch.sh`), call it *before*
`web_search`: the local stack has no per-account quota, so every search it
answers is one that cannot rate-limit you later. Reach for `web_search` when the
local stack is unavailable (no checkout in the cwd, containers down) or when it
returned nothing usable for a query you can name. Either way, name the layer in
your reply — "local (L3)" vs "Exa" — so the operator can see the routing without
reading logs. The choice is measured: `scripts/agent-fetch-report.sh` aggregates
`provider-choice.jsonl` into a local-vs-paid share, and a paid-first trend is the
signal to tighten this rule (or to intercept the tool outright), never a guess.

**Enforcement is opt-in and off by default.** When the operator sets
`FETCH_LOCAL_ENFORCE=1`, the extension blocks `web_search` *only* while the local
stack actually answers, and the block reason names `fetch_local` as the path to
use. With the variable unset — or with the stack down — the paid path is
untouched: the fallback must never disappear because a container is restarting.
If a `web_search` call comes back blocked, do not retry it; call `fetch_local`
with the same query.

## The chain

- **L0 cache-then-network.** Normalized URL as key, TTL per host (docs/til:
  24h; news: 1h). Serve hits without network. A miss is a fetch, not a failure.
- **L1 direct primary-source fetch.** `fetch_content` (or curl with rotated UA)
  against the cited host itself: repos, official docs, spec pages. Zero API
  quota, freshest, TOS-cleanest. Prefer the primary source over any search
  snippet — snippets are leads, not evidence.
- **L2 local extraction.** CRW (fastCRW, Rust) on the workstation podman host for JS pages,
  PDFs, Office docs. Self-hosted, no API key (auth off by default). Default
  `http://127.0.0.1:3001` (`CRW_URL`); `:3000` is reserved on the workstation
  (forgejo port-forward). `POST {CRW_URL}/v1/scrape`
  with `{"url":...,"formats":["markdown"]}`. ~14 MB RAM idle, 8 MB image, fits in
  `--memory=2g` trivially. crawl4ai retained as fallback (deploy-proven, Apache-2.0).
- **L3 private SearXNG.** Default `http://127.0.0.1:8080` (`SEARXNG_URL`):
  `GET {SEARXNG_URL}/search?q=…&format=json`, conservative
  engine set (see `references/engines.md`). Keyless, no per-query cost, no
  third-party profiling. SIGNAL-first: fallback-only until its observation
  window closes green.
- **L4 paid APIs last.** Jina reader keyless by default (`r.jina.ai`, 20 RPM, no key — enough at agent rates); `JINA_API_KEY` only if the operator ever funds the account (new keys ship inactive until top-up; funding is a quota-guard budget decision, never automatic). Metered search (Exa/Tavily/Brave) only on L0–L3 miss AND explicit remaining budget. Paid budget defaults to ZERO.

## Quota-guard (hard rules)

1. No L4 call without stating the remaining budget first. Default budget is 0.
2. On budget breach (or any 429 on a paid key): abort the paid path immediately,
   reroute to the cheapest layer that can answer (free-tier or local podman),
   log the event to the degradation sink (rule 5). Cents are fine; unbounded is not.
3. Free-tier keys (Jina, Brave ≤1000/mo) are budget-tracked too: check remaining
   before calling, never assume headroom.
4. A value pasted into a transcript is a rotation event. Env names only, always.
5. Every automatic downgrade that succeeds emits ONE event — the silent switch is
   the bug. The sink is the producer-agnostic JSONL
   `$XDG_STATE_HOME/agent-events/degradation.jsonl` (override `FETCH_EVENTS_SINK`),
   schema `{ts, producer, from, to, reason, latency_ms, exit[, context_hash]}`, and
   the helper is `scripts/fetch-events.sh`:
   `emit_degradation_event <producer> <from> <to> <reason> <latency_ms> <exit> [context_hash]`.
   Each event also prints one human line on stderr:
   `fetch: downgrade <from>-><to> (<reason>, <latency>ms)`.
   Re-run `scripts/fetch-diagnose.sh` / read the sink to see whether the local stack
   actually answered after the switch.
6. Event arguments are codes, numbers and hashes only — never query text, URLs,
   page content, PII, secrets or key material. Need correlation? Pass
   `context_hash` = sha256 of the context. The sink is append-only, its directory is
   created mode 700, and the helper drops anything that is not a short code, so prose
   cannot reach it even when a caller passes the wrong variable.
   Already wired: `fetch-smart.sh` emits `L3.5->L3` on `guard_budget`
   (`reason=budget_zero`) and `guard_calls` (`reason=max_calls`), and `L2->L3`
   (`reason=crw_miss`) once per call when CRW returns no markdown and the SearXNG
   snippet answers instead. A routine L0 cache miss is NOT a degradation and emits
   nothing; `fetch.sh` has no downgrade-and-continue path (its only failure path is the
   terminal `exhausted`), so a future fallback chain added there must call the same
   helper.

## Failure semantics per layer

| Layer | Fails as | Agent does |
| :--- | :--- | :--- |
| L0 miss | normal | fetch through, populate cache |
| L1 404/block | source-specific | try L2 extraction on the URL, else L3 |
| L2 OOM/timeout | local | drop concurrency to 1, retry once, else L3 |
| L3 CAPTCHA/empty | upstream block | log per-engine presence miss, narrow engines, else L4-if-budgeted |
| L4 429/budget 0 | quota | abort paid, reroute free/local, emit one degradation event |

## TOS note

Scraping HTML endpoints goes against most upstreams' terms; rotation/proxies are
the only lever and a single residential IP has a low ceiling. Prefer API-backed
engines and primary-source fetches. This skill routes around fragility, not
around consent: never defeat an explicit access control, only tolerate
rate limits via the next free layer.

## Pointers (doctrine, not duplication)

- Stack rationale + research: `docs/research/agentic-fetch-resilience.md`.
- Engine set + starting budgets: `references/engines.md`.
- Execution ODD: `odd/tasks/fetch-resilience.md` (T0 = this skill).
- Secret classes + who mints/holds/rotates:
  `docs/guides/human-vs-agentic-responsibility-matrix.md`.
