# `apps/personal-site` — apex hub exposure (P0/T2)

Public static hub at `athanor.fyi` (+ `www.athanor.fyi`, P0 stretch) via
`external-gateway`. Copy of the portfolio exposure mold
(`apps/portfolio-site/`) with `s/portfolio-site/personal-site/` and apex
hostnames. No new gateway, no new cert infra.

## What is here

- `base/namespace.yaml` — PSS `restricted`, `athanor.io/network-zone: apps`,
  `athanor.io/gateway: external`, owner annotation.
- `base/helm-release.yaml` — app-template chart, Nano tier, probes on `/`,
  non-root 65532. Image tag `latest`, **no digest yet**: first
  `podman build+push` is a human step (registry auth), then pin the digest.
- `base/networking/` — external HTTPRoute (apex + www), internal preview
  route (`personal-site.athanor.local`), CNP default-deny (gateway-only
  ingress, empty egress allow-list; cloudflared rule inert until the tunnel
  lands).
- `production/` — passthrough, **NOT adopted**: no `apps/kustomization.yaml`
  entry (uncommenting IS the deploy decision — post-P0, post-DNS-confirmation).

## Deliberately NOT here (post-P0, each with a human step)

- Apex DNS record — writer-of-record unconfirmed (CF vs deSEC migration).
  No DNS mutation in P0. STOP item.
- `cloudflared` Deployment + tunnel `ExternalSecret` — tunnel creation and
  token paste are manual-by-design (Vault `k8s/cloudflared/tunnel-token`
  is portfolio-scoped; hub needs its own tunnel + ingress rule).
- Image-automation trio + registry `ExternalSecret` — needs OpenBao
  contract entry `k8s/personal-site/registry-pull` + `mise run bao:converge`
  first (secret-contract-proposal lane, human applies).
- `/.well-known/security.txt` — serve with `Contact` + `Expires` at tunnel
  wiring time (checklist item 4).
