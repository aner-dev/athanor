# X402 RPC egress lane
Status: Active. Date: 2026-11-24 (last Status change).
Branch `fix/x402-rpc-egress` based on `forgejo/main`.
Lane: L2-L3 local (manifests; live reconcile after merge).
Risk: none

## Specs

- **S1** `EGRESS DENIED` from the facilitator to `172.64.147.103:443` / `104.18.40.153:443` for `sepolia.base.org` under a `toFQDNs` CNP.
- **S2** Use a namespace-local HTTP CONNECT proxy with the already pinned gost v3 image; facilitator egress only to the proxy, proxy egress to world 443.
- **S3** Keep all secrets and RPC config unchanged; no cluster-wide proxy and no CDN CIDRs.

## Tasks

- T1 (S1-S3) — Add finance-hub gost HelmRelease + CNP, wire kustomizations, point facilitator `HTTPS_PROXY` at the local proxy and replace the `toFQDNs` egress lane. Route: parent inline. Status: done. Commit: pending.
- T2 (S1-S3) — Validate all layers, PR, CI, merge and forced reconcile. Route: parent inline. Status: in progress. Commit: pending.
- T3 (S1-S3) — Live verify pod Ready and `/health`, `/api/supported`, `/metrics`. Route: parent inline. Status: in progress. Commit: pending.

## Log

- L1 (evidence, 2026-11-24): Hubble from `x402-facilitator-testnet-6f64547786-rgjnj` showed DNS forwarded but TCP SYN to Cloudflare IPs denied with `policy-verdict:none EGRESS DENIED`.
- L2 (evidence, 2026-11-24): Hubble showed DNS forwarded but `EGRESS DENIED` to Cloudflare IPs for `sepolia.base.org`; the `toFQDNs` lane carried no traffic. Added finance-hub-local gost v3 proxy and reciprocal CNP lanes; facilitator now uses `HTTPS_PROXY=http://x402-gost:8888`. `validate-kustomize` PASS 287/0; `validate-kubeconform` PASS 287/0 after one known intermittent Jellyfin ConfigMap parse error.
