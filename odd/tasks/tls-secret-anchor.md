# TLS Secret / Bundle — approach change
- Feature: migrate from duplicated secret workaround to dedicated openbao-PKI anchor
- Current: athanor-internal-wildcard-tls duplicated kube-system→cert-manager; Bundle points to copy; SourceNotFound risk; rotation risk
- Target: anchor athanor-root-ca (cert-manager) = CA openbao fingerprint A8:D6...; Bundle source = athanor-root-ca; remove duplicate
- Rationale: eliminates rotation gap, aligns with trust-manager trustNamespace, uses existing anchor
- Tasks: [1] verify Bundle spec points to correct source, [2] update Bundle to athanor-root-ca / verify Synced, [3] clean duplicate if safe
- Commit evidence: pending

