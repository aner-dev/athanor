# Engine set + starting budgets (references for `fetch-strategy`)

Values below are STARTING thresholds (kinorai measurement, residential IPv4,
n=2623 searches, 2026-06→10), not this operator's numbers. Replace with
post-deploy curves (ODD T4) once measured.

## L3 engine set (conservative)

Enabled: `duckduckgo`, `mojeek`, `wikipedia`, `wikidata`.
Conditional: `brave` (needs `BRAVE_API_KEY`, free ≤1000/mo);
`bing` (only if residential IP proves clean post-deploy).
Out day one: `google` (highest block rate from single IPs).

## Starting budgets

| Engine | Threshold | On breach |
| :--- | :--- | :--- |
| Google CSE (if ever enabled) | ≤40 searches/24h + ≤15/h | disable engine, log |
| Brave API | ≤33/day (stretch 1000/mo) | stop calls, log remaining |
| Wikipedia | ≤10/min | back off, retry next window |
| Mojeek (as engine) | ~112/24h median onset | narrow to verticals |
| Jina reader (free key) | token balance, 500 RPM | check balance first (L4 rule 3) |

## SearXNG tunables (drivers of P50/P99)

`request_timeout: 2.0s` per engine, `max_request_timeout: 10.0s` hard ceiling,
`pool_connections: 100`, `enable_http2: true`. Slowest enabled engine sets tail
latency — disabling slow engines pulls in P99 (searxng#2445: ~1s avg / 2s P99).
Limiter off for a private single-operator instance (`server.limiter: false`
unless shared).
