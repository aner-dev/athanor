# portfolio-site — operator README (T4 deploy + external exposure)

Public static site for `portfolio.athanor.fyi` (odd/tasks/portfolio-site.md T4).
Stateless: content baked into the image, no PVC, no backup, no datastore.
Flux-blindness: Flux never references `src/` — only the pushed image
(`registry.athanor.local/athanor/portfolio-site:0.1.0` + digest pin).

## Layout

- `base/namespace.yaml` — FIRST namespace in the cluster carrying
  `athanor.io/gateway: external` (verified: no namespace carried it pre-T4;
  external-gateway `allowedRoutes` selects exactly this label).
- `base/helm-release.yaml` — app-template release (shared chartRef, pinned
  centrally at 5.3.0), SWS image, Nano resources, `/` probes, `SERVER_PORT=8080`.
- `base/networking/route-external.yaml` — HTTPRoute on external-gateway for
  `portfolio.athanor.fyi`, attached to BOTH listeners (`http` + `websecure`).
- `base/networking/cnp.yaml` — default-deny + envoy-only ingress, zero egress.
- `production/kustomization.yaml` — passthrough `../base` (NOT adopted yet;
  parent adds the line to `apps/kustomization.yaml`).

## TLS note (explicit, per plan)

TLS terminates at the gateway via its existing `certificateRef`
(`athanor-public-wildcard-tls`). That Secret is pending U2, so on merge:
**HTTP serves, HTTPS activates when the secret lands** — no route change
needed (`websecure` parentRef is already attached). Do NOT work around this
(no redirect hacks, no cert juggling in this app).

## Design 1 — artifact shared fate (T4-owned)

The Forgejo registry and the runners execute on the SAME single node that
serves this site. Losing the node loses the site AND the ability to rebuild
or redeploy it (S2 covers monitoring only — the external prober in T6 still
reports, but nothing can rebuild).

Recovery path (stated, NOT yet tested — residual gap until drilled):

1. Re-provision the node from committed state: ToFu (`tofu/`) for the base,
   Flux bootstrap for the platform layers, `src/portfolio-site/` rebuilds
   from git on ANY machine with podman + the pinned Zola image digest
   (digests recorded in `src/portfolio-site/README.md` — no registry read
   needed to rebuild byte-identical content).
2. Re-push `athanor/portfolio-site:0.1.0` to the fresh registry, record the
   new digest, update `helm-release.yaml`.
3. Flux reconciles; HTTPRoute reattaches (label survives in git).

What this assumes (honest): a fresh OS + network + the secrets needed for
bootstrap (OpenBao unseal, SOPS age key) available OUTSIDE the dead node.
If those live only on the node, recovery is re-installation, not recovery.
Gap: the rebuild-from-scratch drill has never been run — schedule it before
claiming the path works.

## Design 2 — edge and abuse (T4-owned)

Threat model: residential uplink, no CDN, static files. A trivial flood
saturates the uplink and takes down the whole household's internet, not just
the site. S3: public surface is read-only, no auth, no writes, no PII.

Decided mitigations (what SWS + CNP can actually do):

- Timeouts / response caps: SWS serves bounded static files — worst-case
  response size is the largest built asset (measured at T3 image build, not
  assumed). No dynamic endpoint exists to amplify (T8 API lands separately
  with its own rate limiting, S3).
- Keep-alive / connection reuse via gateway Envoy upstream pooling (default).
- CNP denies ALL egress, so a compromised server process cannot call out
  (no exfil, no C2, no reflection source beyond serving bytes).

Explicitly NOT mitigated in this slice (honest gaps):

- No edge rate limiting: SWS v2 ships no native rate limiter, and no L7
  rate-limit policy is authored here (Cilium L7 `http:` rules without Envoy
  in path silently degrade to L4 — and inventing one untested would be
  theater). Options for the follow-up: Cilium L7 rate-limit policy (needs
  L6 proof it enforces) or a CDN/WAF in front (cost + complexity, deferred).
- Uplink upload NOT measured: no measurement tooling in this environment
  (`iperf3`/`speedtest` absent). HUMAN STEP: run a speed test from the LAN
  (e.g. `speedtest-cli` or router UI stats) and record down/up Mbps here;
  the status page (T7) reports the real p95 against that number.

Honest failure statement: this site runs on a residential uplink with no CDN.
A sustained flood saturates the uplink and the whole household loses
internet until the flood stops or the ISP null-routes it. Availability risk
is accepted and shown on the status page (S4), never hidden.

## OUT (explicitly not now)

Hub/apex/`cv`-302 redirects (plan L12 follow-up): apex `athanor.fyi` hub,
`cv.athanor.fyi` 302, in-site `/status` + raw prober JSON. `RequestRedirect`
is first-in-repo use — owned by that follow-up, not this slice.

## Tunnel data-plane (T11, Cloudflare free tier)

Residential NAT/ISP path exhausted (L22): a remotely-managed Cloudflare Tunnel
carries the public edge. `cloudflared-deployment.yaml` (1 replica, official
image pinned by digest, `--no-autoupdate`) forwards `portfolio.athanor.fyi` to
the in-cluster external-gateway (`originServerName` set, Origin CA roots via
`caPool` — never `noTLSVerify`), so the Gateway keeps terminating TLS and zone
SSL stays Full Strict. `externalsecret-tunnel.yaml` syncs the token from Vault
(`k8s/cloudflared/tunnel-token`); `externalsecret-origin-tls.yaml` syncs the
Origin cert into `athanor-public-wildcard-tls` (the name the Gateway already
references). The ACME `certificate-public.yaml` is retired as `.standby` — the
deSEC zone went inactive with the NS move and DNS-01 can no longer renew.
`cnp-cloudflared.yaml` allows egress ONLY (TCP+UDP 7844 to `*.argotunnel.com`,
DNS via the global allow); nothing dials cloudflared, so there is no ingress.

Cost guardrail (SSOT allowlist, L23): this account runs DNS + Tunnel + Email
Routing ONLY. Enabling Workers / R2 / Stream / Argo / Load Balancing or any
paid product requires a plan amendment first. Human owns the billing/usage
notifications and a monthly glance at Billing — no meter runs on the free tier.
