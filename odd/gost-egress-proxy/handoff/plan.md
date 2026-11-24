# Handoff envelope — docs/gost-egress-plan (2026-11-22)

This envelope records the docs-only plan slice. No manifests, live cluster or host/VPS state were touched.

| Task | Result | Evidence |
|---|---|---|
| T1 | done | `docs/research/gost-egress-scope-decision.md` answers original intent, why cluster-wide is thinkable, and why it is not authorized |
| T2 | done | Media-only contract encoded in `odd/tasks/gost-egress-proxy.md` S5: stable DNS, CNP selector/ports, v2 pin, Nano class, observability gap |
| T3 | done | Derived implementation slices recorded in L7; cluster-wide stays gated |
| T4 | done | v3 migration gate recorded in S4 and report §8; "v3 deprecated" premise corrected |
| T5 | done | L9: offline render + scoped kustomize/kubeconform all exit 0; 20/20 S3/S5 contract assertions pass, no cluster access |
| T6 | done | `docs/research/tor-http-connect-sidecar.md` design-only + `docs/research/INDEX.md` row; scoped `scripts/check-doc-links.sh` passes |

## What this envelope does not prove

- No runtime validation was run for a cluster-wide proxy; none was deployed.
- No live CNP or Service was modified.
- Tor/SOCKS5 is now design-only in `docs/research/tor-http-connect-sidecar.md`; no daemon, Service, manifest or deployment exists (`rss-reader-selection.md:228,232-247`).

## Continuation

Pick one derived slice from L7 only after the human authorizes it. Cluster-wide requires a new ADR and a real consumer outside `media`.
