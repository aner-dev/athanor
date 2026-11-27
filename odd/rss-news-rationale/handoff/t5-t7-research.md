# T5-T7 handoff — curated research round

- Writer unit applied S7, S8 and S9 with the explorer's primary-source evidence; no S# left unsatisfied.
- `docs/research/rss-reader-selection.md`: second-pass Origen; §1 chart-cost sentence and CommaFeed OIDC now reflect the new evidence; §4/§5/§7 rows updated; §9 residual unknowns replaced; §10 sources extended; new §11 (curated peripheral table), §12 (chart vehicle decision) and §13 (anonymity and HTTP GET pull transport).
- `docs/research/homelab-functional-necessities-rationale.md`: N2/N4 evidence extended, new N14, two derived decisions, and Próximo paso updated for app-template + proxy proof.
- Chart verdict: bjw-s app-template with the shared OCI digest pin; ADR-113 exception documented in §12 because the community chart is stale (2025-02), bundles Bitnami PostgreSQL, has no digest key and leaves secrets/CNP outside its contract.
- Transport verdict: HTTP GET pull stays; anonymous fetch needs an HTTP CONNECT sidecar in front of `HTTP_PROXY`; native SOCKS5 is unsupported by Miniflux. Tor/VPN is a design hypothesis, not a deployed capability.
- Parent verification: `git diff --check` clean; `scripts/check-odd-plan.sh` PASS for this plan. Residual evidence gaps preserved in §9/§13.
- No commit by the writer; parent owns the signed commits.
