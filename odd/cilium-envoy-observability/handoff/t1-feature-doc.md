# Handoff T1 — feature doc as commit #1

Date: 2026-11-11. Branch `feat/cilium-envoy-observability` from `forgejo/main` `35ff18f0`.

Written before any manifest write. S1 and S4 quote the owner verbatim; S2 and S3 carry the
measurements that make this a defect rather than a preference (`svc/cilium-envoy` exists with
`envoy-metrics:9964`, no scrape selects it, zero series in VictoriaMetrics against a positive
control of eight).

Lane is `disposable-full` because the diff edits a CCNP: the vocabulary in
`check-odd-plan.sh` admits nothing else for that artifact, and the convention doc
(`docs/conventions/implementation-lanes.md`) routes CNP changes there.
