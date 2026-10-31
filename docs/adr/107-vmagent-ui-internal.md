# ADR-107: Expose Embedded vmagent UI Internal-Only (CORE Rationale)

- **Status:** Accepted
- **Date:** 2026-10-31
- **Deciders:** Aner
- **Technical Domain:** Observability

## Context

The VictoriaMetrics split in this cluster is asymmetric in ops visibility: vmagent scrapes (the collection half) while VMSingle stores (the storage half). VMSingle's vmui is already on the internal gateway (ADR-105, PR #235), but vmagent's scrape-debug UI (`/targets`, `/service-discovery`, `/api/v1/targets`) is reachable only via port-forward. When a target goes missing, the first question — "does vmagent see it, or did it never arrive?" — cannot be answered from inside the cluster network without a forwarded port.

Two candidate objections were raised and settled here because they recur every time an "expose the UI" proposal appears: (a) what does it cost on a single-node budget, and (b) is exposing a vendor console to the network good practice or a shortcut around building our own status UI.

## Decision

1. **SÍ vmagent UI — expose the embedded UI internal-only**: one `HTTPRoute` on the internal gateway (`vmagent.athanor.local`, backend `vmagent-vmagent:8429`) plus one CNP ingress lane (`fromEntities: [ingress]` → `:8429`/TCP, ADR-106 lane shape). No new pod, image, storage, or secret. Hostname user-confirmed 2026-10-31.
2. **Internal-only is the auth posture, not a placeholder.** Same verdict as vmui (ADR-105) and Headplane (ADR-077 §7): no auth story exists in front of these consoles, so they stay behind the internal gateway. Any future external exposure needs an auth story first (vmauth/OIDC noted as future, not built).
3. **No own-built UI for this.** The scrape-debug surface stays the vendor's embedded console; the portfolio-facing half is the official VictoriaMetrics playground plus screenshots, not a self-hosted demo.

## Consequences

### Positive

- **Embedded zero-cost.** The UI ships compiled into the vmagent binary that already runs (image `victoriametrics/vmagent:v1.139.0`, containerPort `8429/http`, live pod spec 2026-10-31). Exposure costs ~15 lines of route YAML plus one CNP lane and zero new workload — no Deployment, no Service to author (operator-owned `vmagent-vmagent`), no storage, no secret. This is the CORE ROI point: the deploy-vs-expose asymmetry (vmanomaly needs a whole new component; vmagent UI needs a route) is what makes this a yes while vmanomaly stays deferred.
- **Internal-ops-debug is production practice, not a shortcut.** Scraping is the half of the pipeline that fails silently (a dropped target looks identical to an absent one downstream); the `/targets` table is the instrument that distinguishes the two. Putting the instrument one DNS name away instead of one port-forward away is the same class of decision as exposing vmui: standard internal operations tooling.
- **The expensive part is queries, not consoles** (Evidence appendix: UIs die with `-httpListenAddr=''`; cost lives in query cardinality). Console exposure adds no query load by itself; load is gated separately by vmauth limits + `-search.max*` when that story is built.

### Negative / Trade-offs

- **Public-own-UI is the anti-pattern, explicitly rejected.** Building our own scrape-status UI (or exposing this one publicly as a portfolio piece) would leak scrape-target and relabel config to anyone with the URL and commit us to maintaining a console the vendor already ships. Internal-only gateway placement is the whole auth story today; anyone reading this as "no security needed" misreads it — it means "the network boundary IS the control until vmauth/OIDC lands."
- **Portfolio via playground + screenshots, not a live URL.** Hirers reading this repo get the rationale (this record) plus the official VictoriaMetrics playground links and screenshots in docs — a live public vmagent URL would be a config-leak liability, not a showcase.
- vmagent without auth in front follows the same deferred-OIDC shape as ADR-105/ADR-077 §7: internal-only today, auth story required before any external exposure.

## Related ADRs

- **Mirrors:** [ADR-105](105-vmui-exposure-and-vmanomaly-deferral.md) (embedded-UI exposure verdict) + [ADR-106](106-vmui-lane-shape-refinement.md) (lane shape norm this slice copies: `fromEntities: [ingress]` + POST-NAT container ports).
- **Constrained by:** [ADR-061](061-cilium-peer-selector-standard.md) + [ADR-081](081-cilium-selector-implementation-standard.md) (lane shape norms).
- **Related:** [ADR-091](091-single-writer-collection-and-target-resolution.md) (vmagent is the only collector — this UI is its instrument panel); [ADR-096](096-observability-logs-traces-victoria-stack.md) (one-UI rule context, unchanged).

## References

- Lane evidence: `apps/observability/grafana/base/networking/cnp.yaml` rule 1 (T6 live 2026-10-30); live svc + pod spec 2026-10-31 (`vmagent-vmagent:8429→8429`, `containerPort 8429/http`, probes `:8429 /health`).
- Implementation: `infrastructure/controllers/extended/observability/victoriametrics/base/networking/route-http.yaml` (`vmagent-http`); `cnp.yaml` (`cnp-vmagent-scraper` ingress lane); task doc `odd/tasks/vmagent-ui-skills.md` (T1, S1+S2).
