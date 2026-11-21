# T9-T10 handoff — upstream issue verdict and proxy inventory

- Upstream verdict: NO new Miniflux issue. #2007 (opened 2023-08-08, still open, comment 2026-03-25) is the exact match for authenticated SOCKS5; duplicates #4364, #543, #1185, #1229, #343. The loopback HTTP_PROXY obstacle was already fixed in 2.3.4 via PR #4513. If upstream contact is ever authorized, comment on #2007 using the gh-issues skill with draft -> human confirm -> publish; no lane step to create a new issue was added.
- Research doc gained section 14 with the upstream verdict, a 9-artifact proxy inventory across homelab and sysadmin (gost DEPLOYED but no anonymity gain; gluetun/slskd/HAProxy PARKED; Forgejo PROXY_URL DANGLING; Envoy/Cilium PLATFORM; nginx reverse-only; tinyproxy/privoxy/squid ANALYSIS; Tor ANALYSIS/installed only on workstation) and the sidecar decision.
- Sidecar default for future feat/miniflux: Tor daemon + gost HTTP CONNECT front via HTTP_PROXY; fallback Tor + Privoxy; escalation gluetun + paid VPN; tinyproxy-only and HAProxy rejected. Eight-step live-proof checklist recorded in section 14.
- SSOT N14, derived decisions and Próximo paso aligned with the sidecar default.
- Parent checked diff --check and check-odd-plan PASS. No live proof, no cluster access, no secret values. No commit by the writer.
