# ADR-106: vmui CNP Lane Shape Refinement (`fromEntities: [ingress]` + `8428`/`8429`)

- **Status:** Accepted
- **Date:** 2026-10-31
- **Deciders:** Aner
- **Technical Domain:** Observability

## Context

ADR-105 §Decision-2 prescribed the vmui follow-up as "one `HTTPRoute` … plus one CNP ingress lane (envoy → `:8428` …)". Pre-execution reads in `feat/vmui-exposure` proved that lane shape dead on arrival, on two independent live-verified grounds:

1. **Wrong peer.** Gateway-originated traffic arrives with the reserved `ingress` identity — `cilium-envoy` runs hostNetwork with no endpoint identity, so a `fromEndpoints: {cilium-envoy}` selector never matches and Envoy gets `POLICY_DENIED` (grafana-cnp rule 1, T6 live-proven 2026-10-30 via Hubble identity 8 + `cilium-dbg`). Offline correction, same class as the forgejo lane.
2. **Wrong port set.** The vmsingle Service exposes `:8428` as an alias with `targetPort 8429` while the container listens ONLY on `8429` (live pod spec 2026-10-30); Cilium evaluates `toPorts` post-NAT, so the service port alone matches nothing (comment block on the cnp-victoriametrics-pipeline grafana lane; source-half mirror is grafana-cnp rule 2, same pair).

The implemented lane (`feat/vmui-exposure`, between the grafana and OTel rules) is therefore `fromEntities: [ingress]` → `8428`+`8429`/TCP — a mirror of the grafana lane, not of the ADR-105 sketch.

## Decision

1. The operative lane shape for gateway → VMSingle ingress is **`fromEntities: [ingress]` to container ports `8428`+`8429`/TCP**. ADR-105 §Decision-2's "envoy → `:8428`" phrasing is refined accordingly.
2. **All other ADR-105 clauses stand unchanged** — NO-vmanomaly deferral with falsifiable triggers, internal-only `HTTPRoute` (`vmui.athanor.local`).
3. This record **refines without superseding** (precedent: ADR-060 refinement verdict, related-only, no status flip). ADR-105 stays `Accepted`; neither file carries a supersession link; the bidirectional link is `Related` only.

## Consequences

### Positive

- The repo's newest gateway-lane evidence (grafana T6, 2026-10-30) becomes the standing norm instead of rotting as a comment: future lanes copy `fromEntities: [ingress]` + the POST-NAT port pair by default.
- ADR-105's intent (working internal vmui) survives its sketch error without a misleading whole-file supersession — readers landing on 105 see it refined, not retired.

### Negative / Trade-offs

- Two records to read instead of one for the full vmui story (105 for the verdict, 106 for the lane shape). Accepted: the alternative (rewriting an Accepted decision) violates ADR-053 §3.
- The `:8429`-alias fact itself (Service `:8428` → container `:8429`) is still only documented in CNP comments, not in a Service contract. Flagged, not fixed here.

## Related ADRs

- **Refines (related-only, no supersession):** [ADR-105](105-vmui-exposure-and-vmanomaly-deferral.md) §Decision-2 (lane shape only; all other clauses unchanged, 105 stays `Accepted`).
- **Constrained by:** [ADR-061](061-cilium-peer-selector-standard.md) + [ADR-081](081-cilium-selector-implementation-standard.md) (lane shape norms the correction follows).
- **Related:** [ADR-096](096-observability-logs-traces-victoria-stack.md) (one-UI rule context, unchanged).

## References

- Lane evidence: `apps/observability/grafana/base/networking/cnp.yaml` rule 1 (T6 live 2026-10-30); `infrastructure/controllers/extended/observability/victoriametrics/base/networking/cnp.yaml` grafana-lane comment block (live pod spec 2026-10-30).
- `:443` path health (the route is live-useful, not placeholder): `odd/tasks/fix-gateway-403.md` F4 (2026-10-27, `:443` green) + user live confirmation 2026-10-31.
- Implementation: `odd/tasks/vmui-exposure.md` (S2, L3); branch `feat/vmui-exposure`.
