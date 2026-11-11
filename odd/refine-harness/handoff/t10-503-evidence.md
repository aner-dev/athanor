# Handoff T10 — the 503 evidence lands in its owners

Date: 2026-11-11. Route: delegated writer (`gentle-ai-worker`), lane `L2-L3 local`.

## What landed

- `docs/til/2026-11-11-which-counter-proves-which-arc.md` (100 lines): one idea — the Envoy
  counter names which arc failed. `none_healthy` = EDS had no healthy host (no connection
  attempted); `connect_fail` = the pod socket path; `rq_timeout` = the pod→VIP hairpin. The
  load-bearing detail is that `rq_timeout=0` is *positive* evidence excluding the hairpin,
  and that pairing the app log with the counter separates "the app returned 5xx" from "no
  upstream existed". Plus the TCPRoute/HTTPRoute asymmetry (a passing SSH push is not
  evidence about HTTP) and the collection gap. Cites the 2026-11-02 colon-vs-underscore TIL
  rather than restating it. Index row added.
- `docs/research/gateway-envoy-postmortem.md`: a dated `## 2026-11-11 — a none_healthy
  recurrence, measured` section (points 1-7 + an explicit "Not established" line). It
  strengthens the upstream packet that a human has not posted yet.
- `.agents/skills/gateway-upstream-triage/SKILL.md`: step `1b`, a counter→mode→arc→next-probe
  table, as a decision step rather than a new rung (rungs 1-8 preserved).
- `.agents/skills/cilium-datapath-debug/SKILL.md`: the real `cilium-dbg envoy admin` surface
  (`certs`, `clusters`, `config`, `listeners`, `logging`, `metrics`, `serverinfo`; there is
  **no** `stats`), and one fingerprint row corrected additively — "503 immediate ⇒ policy
  drops" was refuted by the measured `none_healthy` mode.
- `.agents/skills/observability-query/SKILL.md`: ready-to-run MetricsQL for the three
  counters, with the note that an empty result today is the collection gap, never health.

## Defect found in HEAD and fixed here

`docs/research/gateway-envoy-postmortem.md` carried **committed merge-conflict markers**
(`<<<<<<< HEAD` at 130, `=======` at 131, `>>>>>>> forgejo/main` at 142, verified present in
`HEAD` before this task). The `HEAD` side was empty and the incoming side was the
"Follow-up 2026-11-07 — LANE-C" section, so the resolution keeps the content verbatim and
deletes the three marker lines. Nothing was lost, nothing was rewritten.

## Coordinates worth keeping

An eagle-eyed reader will ask why the counters live in skills while the rule references a
different family: `alerts-rules/cilium-rules.yaml` L83-L85 references
`envoy_http_downstream_rq_xx`, not the three `envoy_cluster_upstream_*` counters. Both facts
are stated precisely in the artifacts rather than blurred.

## Checks

`scripts/check-vocabulary.sh` exit 0, `0 NEW`. `rg` proves the counters appear only in the
three intended files. No manifest, scrape, VMRule or infrastructure file was touched — the
observability work is a separate lane.
