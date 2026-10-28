# Website Exposure Convention (public sites)

Scope: public websites behind `external-gateway` + Cloudflare tunnel, multi-site long-term (S1).
Companion to the `internal-app-exposure` skill, which is internal-ONLY by contract — public
sites follow this checklist instead, never that skill's mold.

Precedent: `apps/portfolio-site/` (first external site, live skeleton).

## Checklist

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
   (`secrets/contract.yaml` declared first, `mise run bao:converge`); tunnel
   tokens via Vault/ESO only.

## Non-goals

No in-cluster policy engine (Kyverno/Gatekeeper deferred — single-node cost,
no multi-dev pressure; PSS + CI lint instead). Revisit only on trigger: 3+
dynamic workloads, 2 consecutive admitted-bad-deploys, or agents bypassing CI.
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
- ODD: `odd/tasks/website-security-foundation.md` (T1, S1/S3)
