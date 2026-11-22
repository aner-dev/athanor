# Handoff envelope — docs/gost-egress-plan (2026-11-22)

This envelope records the docs-only plan slice. No manifests, live cluster or host/VPS state were touched.

| Task | Result | Evidence |
|---|---|---|
| T1 | done | `docs/research/gost-egress-scope-decision.md` answers original intent, why cluster-wide is thinkable, and why it is not authorized |
| T2 | done | Media-only contract encoded in `odd/tasks/gost-egress-proxy.md` S5: stable DNS, CNP selector/ports, v2 pin, Nano class, observability gap |
| T3 | done | Derived implementation slices recorded in L7; cluster-wide stays gated |
| T4 | done | v3 migration gate recorded in S4 and report §8; "v3 deprecated" premise corrected |

## What this envelope does not prove

- No runtime validation was run for a cluster-wide proxy; none was deployed.
- No live CNP or Service was modified.
- Tor/SOCKS5 remains a separate, pending design (`rss-reader-selection.md:228,232-247`).

## Continuation

Pick one derived slice from L7 only after the human authorizes it. Cluster-wide requires a new ADR and a real consumer outside `media`.
