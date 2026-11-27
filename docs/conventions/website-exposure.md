# Website Exposure Convention

Two halves, one file (composed 2026-10-28 on merge conflict of parallel tracks —
no content removed from either side):
- **The split** (headscale-access S2/T5): what may face the internet vs what must
  stay private. Read this first — it decides whether the checklist below applies.
- **Public-site checklist** (website-security-foundation T1): how a public site
  is built. Applies ONLY to the public class.
Companion to the `internal-app-exposure` skill, which is internal-ONLY by
contract — public sites follow the checklist instead, never that skill's mold.

## The split is absolute

| Class | Examples | Path | Why |
|-------|----------|------|-----|
| **Public read-only** | portfolio, status pages | Cloudflare Tunnel → external-gateway (`*.athanor.fyi`, LE wildcard, Full Strict) | Static or read-only content; no auth surfaces, no sessions, nothing to steal |
| **Private** | Navidrome, Jellyfin, *arr UIs, Headplane, any admin console | Tailnet ONLY (`tailscale up` → MagicDNS/service) — never a public route, never an external-gateway HTTPRoute | Media auth surfaces and CVE history (Jellyfin/Navidrome) stay off the internet; consoles hold bearer-equivalent sessions |

Rationale: the VPN exists so the phone reaches media from anywhere *without*
publishing the apps. Publishing a private app "temporarily" is how credentials
leak — the split has no temporary lane.

Rules:

1. A private app gets NO `external-gateway` parentRef, NO `*.athanor.fyi`
   hostname, NO tunnel ingress rule. Its only public-surface name, if any, is
   the control-plane edge clients enroll against (today: `vpn.athanor.fyi` —
   the control plane itself, not the apps behind it).
2. Internal (`.athanor.local`) routes may exist alongside for LAN convenience
   (dual routes, one backend — headscale precedent) but are never a substitute
   for tailnet enrollment off-LAN, and never a reason to skip the tailnet.
3. Consoles reachable over the tailnet (Headplane) need no OIDC-to-internet
   story to justify staying private; OIDC day changes auth, not exposure.
4. New public surface? It lands here first as an amendment with its threat
   sketch (what reads/writes, who authenticates, blast radius of a bypass),
   or it stays private. Retroactive justification is a finding, not a process.

Verification (per exposure change):

- [ ] `rg -l "external-gateway" apps/<app>/` empty for private apps (one external
      HTTPRoute is a merge-blocker).
- [ ] Public apps: LE Full Strict green from off-LAN, tunnel Healthy, no
      `noTLSVerify` anywhere on the path.
- [ ] This doc amended alongside the route (same PR), not after.

## Public-site checklist

Scope: public websites behind `external-gateway` + Cloudflare tunnel, multi-site long-term (S1).

Precedent: `apps/portfolio-site/` (first external site, live skeleton).
Second consumer: `apps/personal-site/` (apex hub, P0 manifests-only — not adopted).

### New-surface amendment: personal-site (P0, 2026-11-01)

Threat sketch: static read-only Zola hub, same class as portfolio. Reads:
Markdown + RSS over HTTPS. Writes: none (no auth surface, no sessions, no
backend, no embeds — video shelf is links-only, waitlist is a mailto stub).
Blast radius of a route bypass: identical to portfolio — attacker serves the
same public files. Verdict: public-class approved, same checklist rows apply
(namespace → CNP → route → tunnel → hardening). Adoption (aggregator entry +
DNS + tunnel) is a separate deploy decision, post writer-of-record confirmation.

1. **Namespace** — PSS `restricted` (`enforce` + `warn`, `latest`); labels
   `athanor.io/network-zone: apps`, `athanor.io/gateway: external`; annotation
   `athanor.io/owner`. Evidence: `apps/portfolio-site/base/namespace.yaml`.
2. **Network policy** — CNP default-deny; ingress ONLY from gateway Envoy
   (`fromEntities: ingress`) + `cloudflared` where a tunnel feeds the backend;
   egress denied except DNS inherited via `ccnp-global-dns-egress` (ADR-037).
   Namespace-prefixed `matchLabels` (ADR-040), lanes per ADR-061.
   Evidence: `apps/portfolio-site/base/networking/cnp.yaml`.
3. **Gateway + TLS** — `HTTPRoute` attached to `external-gateway` (`http` +
   `websecure`), owned-zone hostname; TLS terminates at the gateway via the
   wildcard secret (`athanor-public-wildcard-tls`); no redirect/TLS hacks in
   the route (HTTP serves until the secret lands, HTTPS follows automatically).
   Evidence: `apps/portfolio-site/base/networking/route-external.yaml`.
   Second consumer: `apps/headscale/base/networking/route-external.yaml`
   (`vpn.athanor.fyi` — control-plane edge, not an app).
4. **Edge (Cloudflare)** — tunnel + DNS as-code where possible; manual-by-design
   stays manual (bootstrap/NS/tunnel creation, Vault secrets, SSL Full Strict,
   Email Routing/billing). Baseline: Bot Fight Mode ON, Browser Integrity ON,
   managed ruleset core-only. Serve `/.well-known/security.txt` with `Contact`
   + `Expires`.
5. **Workload hardening** — image tag pinned exact (+ digest where supported),
   never `:latest`; dedicated ServiceAccount (never `default`); `runAsNonRoot`
   (`65532`), `readOnlyRootFS`, `drop: [ALL]`; liveness + readiness on real
   endpoints (kube-linter baseline: `default-service-account`,
   `no-liveness-probe`, `no-readiness-probe` — fix or accept with reason).
6. **CI lint** — kube-linter SIGNAL on the slice; every finding triaged
   (fix or accept with reason). Trivy / Kubescape / Prowler trials (T3–T5)
   produce findings tables + gate/cadence verdicts; no gate wired without
   a trial.
7. **Secrets** — none in code/logs; app secrets via ESO + OpenBao contract
   (`contracts/contract.yaml` declared first, `mise run bao:converge`); tunnel
   tokens via Vault/ESO only.

## Non-goals

No in-cluster policy engine (Kyverno/Gatekeeper deferred — single-node cost,
no multi-dev pressure; PSS + CI lint instead). Revisit only on trigger: 3+
dynamic workloads, 2 consecutive admitted-bad-deploys, or agents bypassing CI.
Re-evaluated 2026-10-31 (cosign gap-review G1, single-operator threat model):
discarded again, triggers unchanged — 2nd evaluation, no new trigger met.
No operators in this flow (trivy-operator / Tetragon are Phase 4, trigger-gated).

## Cadence (decided T6, 2026-10-28 — no periodic CronJob, no operator)

- Every PR: kube-linter SIGNAL (`lint-signal` job, pre-existing) — zero extra cost.
- Pre-exposure-change (new public site, CNP/route/tunnel edit): admin-run
  `trivy config` + `kubescape scan framework nsa` on the slice (recipes in
  ODD L9/L10); both clean baselines, minutes each, local-only.
- Prowler: on trigger only (workload with its own RBAC, or an RBAC incident);
  recipe: `mise exec -- uv tool install prowler --python 3.13`, then
  `prowler kubernetes --context athanor --namespace <site> \
  --output-directory /tmp/prowler-out --output-formats csv` (ODD L11).
- Revisit triggers: 2nd public site, 3+ dynamic workloads, 2 admitted-bad-deploys,
  or agents bypassing CI → re-evaluate SIGNAL wiring / operator.

## References

- `apps/portfolio-site/base/` — namespace, CNP, route, cloudflared deployment
- ADRs 037 (DNS), 040/061 (selectors/lanes), 032 (SOPS boundary), 047 (buckets)
- `docs/conventions/ci-workflow-standard.md` — SIGNAL job shape
- `docs/conventions/dns-subdomains.md` — public `.fyi` → external-gateway rule,
  tofu DNS, split-horizon
- ODD: `odd/tasks/website-security-foundation.md` (T1, S1/S3),
  `odd/tasks/headscale-access.md` (S2/T5 split, T1 external route)
