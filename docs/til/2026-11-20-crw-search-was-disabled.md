---
date: 2026-11-20
tags: [fetch, crw, searxng, exa, agentic-harness]
status: evergreen
---

# CRW search was disabled, not slower: the cause of the "local is worse" impression

## Symptom

A local fetch stack (SearXNG + CRW) appeared functionally inferior to Exa web
search: it returned links, Exa returned content. We nearly replaced the engine
and redesigned the stack to close the gap.

## Finding

`curl http://127.0.0.1:3001/v1/capabilities` showed `search.supported: false`.
CRW (Firecrawl-compatible) already exposes `POST /v1/search` **with
`scrapeOptions`** — search plus extraction in one call — but had no search
backend configured:

```text
Search is disabled. Set [search].search_backend_url in config
or define CRW_SEARCH__SEARXNG_URL to point at a search backend instance.
```

The backend we needed was already running: SearXNG on `:8080`.

## Gotchas that cost real time

1. **Loopback inside a container is not the host.** `CRW_SEARCH__SEARXNG_URL=http://127.0.0.1:8080`
   points at CRW's own netns. `host.containers.internal` also failed — SearXNG
   published only on the host loopback. Correct fix: a shared **bridge** network
   (`fetch-stack`) with DNS name `searxng`.
2. **Podman `pasta` cannot join a bridge network**: `podman network connect` fails
   with `"pasta" is not supported: invalid network mode`. Recreate both
   containers with `--network fetch-stack` (see `containers/fetch-stack/create.sh`).
3. **CRW probes its backend at boot.** If SearXNG starts after it, the log says
   `search backend unreachable`; it recovers on the next call. Start order is
   still worth fixing to avoid the false alarm.
4. **Dedup cannot live in `jq -r @tsv` + `awk`** when each record carries 4 KB of
   markdown: tabs and newlines break field boundaries. Do the URL normalization
   and dedup inside a single jq program (`JQ_DEDUPE` in `scripts/fetch.sh`).

## Measured result

`fetch.sh search --content "how does cilium egress gateway work"` → 5 results,
5 with markdown, ~1.1 s, one call. Before: links only, then N scrape calls.
Deduplication by normalized URL also removed the four versions of the same Cilium
docs page that made the result set look poor.

## Rule

Before replacing a component because it "lacks a feature", read its `/openapi.json`
and its `/capabilities`. A capability that is installed but **unconfigured** is
cheaper than a replacement — and looks identical from the outside.

See also: `docs/research/agentic-fetch-resilience.md` §Final verdict,
`docs/research/gentle-shell-search-observability.md` §Closure.
