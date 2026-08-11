# ADR-041: Omission of `toPorts` Restrictions in Workload Telemetry Scraping Policies

## Status

Accepted

## Context

When defining outbound egress rules for telemetry collectors (`VMAgent`, `Prometheus`) and synthetic probers (`Blackbox Exporter`) using Cilium Network Policies, traffic can be constrained by endpoint identity (using `matchLabels`), transport protocol, and specific target ports (`toPorts`).

Historically, telemetry egress policies declared explicit `toPorts` lists (e.g., ports `80`, `443`, `8080`, `9090`, `9100`). However, across the `athanor` cluster:

1. Heterogeneous applications and third-party infrastructure components expose Prometheus metrics on diverse, non-standard HTTP/HTTPS ports.
    
2. Enforcing a hardcoded `toPorts` allowlist in the global `CiliumClusterwideNetworkPolicy` (`CCNP`) creates high administrative friction, requiring continuous policy modifications and `git commit` deployment cycles whenever a new application introduces a unique metrics port.
    
3. Forgotten or misconfigured ports in `toPorts` result in silent eBPF drop actions, causing intermittent telemetry collection gaps that are difficult to diagnose.
    

## Decision

I decide to **omit `toPorts` port-level restrictions** on outbound telemetry collection egress rules for `VMAgent`. Access control for scrape traffic will be governed **exclusively by endpoint identity selectors** via label taxonomy (`athanor.io/scrape-target`).

1. **Endpoint Identity as the Sole Isolation Boundary:** Outbound scrape egress from `VMAgent` to workloads is authorized strictly when target pods/services bear the `athanor.io/scrape-target: "pod"` or `athanor.io/scrape-target: "service"` labels.
    
2. **Exclusion of `toPorts` on Dynamic Scrape Rules:** Telemetry egress blocks targeting dynamic in-cluster workloads must not contain `toPorts` blocks:
    

```yaml
egress:
  - toEndpoints:
      - matchLabels:
          athanor.io/scrape-target: "pod"
```

3. **Retention of `toPorts` for Fixed Infrastructure Outlets:** Static, dedicated infrastructure destinations (e.g., `vmsingle` on `8428`, `blackbox-exporter` on `9115`, `node-exporter` on `9100`) retain explicit `toPorts` constraints to preserve strict boundary security for static services.
    

## Consequences

- **Zero Maintenance Friction for New Workloads:** Engineers onboarding new applications to `athanor` only need to apply `athanor.io/scrape-target: "pod"` to their workload metadata. `VMAgent` immediately gains scrape access regardless of whether the application uses port `3000`, `8080`, `9090`, or `9443`.
    
- **Elimination of Telemetry Drop Outages:** Prevents silent eBPF packet drops caused by missing port definitions in global network policies.
    
- **Acceptable Security Trade-off:** Because `VMAgent` is an unexposed, internal pull-only engine that cannot be triggered to initiate arbitrary network connections by external callers, omitting `toPorts` introduces no actionable lateral movement risk. Endpoint label matching provides sufficient defense-in-depth.
