# ODD Deploy: Grafana backbone (own dir only, shared wiring deferred)

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/grafana`, base = current `main` HEAD at launch). Parallel-safe with `feat/headscale` + `chore/pr-gate`: owns ONLY `apps/observability/grafana/` (new dir). Touches NO shared files (see OUT).
**Authorized by:** user 2026-10-05 (backbone-now over standard-first verdict; Headscale + PR-gate already running).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (scoped-gate doctrine).
**TDD:** disabled (manifests). Verification = commands below, not tests.
**Delivery strategy:** 3 work-unit commits (A namespace+release+datasource, B route+CNP own files, C dashboards+probes). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (route mold, gateway parents, datasource endpoints, namespace labels), coordinator synthesizes. If no subagents available, execute A→C inline in order and record the fallback.
**Scope constraint:** `apps/observability/grafana/` ONLY (namespace, HelmRelease native chart via `helmrelease-baseline`, VictoriaMetrics datasource, internal HTTPRoute own file following atuin mold `atuin.homelab.local`, CNP own file following ntfy mold, admin ESO secret names only). Explicitly OUT: Blocky `customDNS` shared edits (defer to sync phase after Headscale merges — same-file collision), Gateway object edits (routes attach via labels/parentRefs, never edit the listener), Loki datasource/wiring (follow-up — Loki itself undecided per ADR-062), OIDC/SSO (no IdP), secret values (names only, never print), scrape-standardization library (pattern extraction after two consumers, not here). AGENTS.md + opencode.json untouched.
**Reference:** `apps/atuin/base/networking/route-http.yaml` (route mold: internal-gateway/kube-system/websecure, `<svc>.homelab.local`, PathPrefix /); `docs/conventions/dns-subdomains.md` (homelab.local wildcard — note Headscale `vpn.*` zones live outside it, do NOT reconcile here); skills `helmrelease-baseline` (native path + values-review) + `namespace-contract` (zone + peer intent) + `design-cilium-policy` (CNP Phase 0 needs cluster — signal, never gate).

## Step 0 — verify inputs (do NOT skip)

1. No Grafana in git yet: `ls apps/observability/` (expected: `ntfy` only); `rg -ln "grafana" --glob '*.yaml' apps/ infrastructure/ clusters/` (expected: references only — taxonomy/ADR/docs, zero manifests).
2. Route mold still present: `rg -n "internal-gateway" apps/atuin/base/networking/route-http.yaml` (expected: parentRefs hit); `rg -n "homelab.local" apps/atuin/base/networking/route-http.yaml` (expected: hostname hit).
3. Datasource endpoint resolvable from repo (no cluster): `rg -n "vmsingle|vmselect|victoriametrics" --glob '*.yaml' infrastructure/controllers/extended/observability/victoriametrics/ | head` (expected: service name + port for datasource URL — record exact values, never invent).
4. No other open worktree owns `apps/observability/grafana/` (`git branch -a`; if overlap found, STOP and report).

If step 0 shows Grafana manifests already present or the datasource unresolvable from repo, STOP and report instead of inventing.

## A — namespace + release + datasource

1. `apps/observability/grafana/base/namespace.yaml` (namespace-contract skill: `network-zone` mandatory + peer intent for gateway/vmagent).
2. Native HelmRelease via `helmrelease-baseline` (pinned version in sibling source, interval per skill, CRD class 1/2/3 with evidence — Grafana chart ships no CRDs → Class 3 omit, never omit from uncertainty).
3. VictoriaMetrics datasource ConfigMap/values (endpoint from Step 0.3; Loki explicitly OUT).
4. Admin credentials via ESO `ExternalSecret` (new file, follow forgejo/atuin pattern, names only).
5. Commit: `feat(grafana): deploy backbone with datasource`.

## B — route + policy (own files only)

1. Internal `HTTPRoute` `grafana.homelab.local` → service port (follow atuin mold exactly; NO external route in this phase).
2. CNP for grafana namespace (follow ntfy mold; do NOT invent zone semantics; cross-namespace peer updates are OUT — own file only).
3. Commit: `feat(grafana): expose via internal route with policy`.

## C — probes + dashboards seed

1. Liveness/readiness probes (real endpoints per helmrelease-baseline kube-linter defaults — no `enabled:true` theater).
2. Minimal dashboard seed (one VictoriaMetrics dashboard ConfigMap or values entry — no full library import here).
3. Commit: `feat(grafana): add probes and dashboard seed`.

## Acceptance criteria

- `kustomize build apps/observability/grafana/base/` succeeds; kubeconform 0 invalid on touched paths.
- `scripts/check-adr.sh` PASS; label verifiers PASS (namespace/labels comply).
- kube-linter: no new findings on touched files.
- Zero shared-file touches: `git status` shows ONLY `apps/observability/grafana/` (Blocky config, gateway objects, other apps untouched).
- 3 work-unit commits with the messages above.
- Follow-ups (NOT this task, require Headscale merged + live cluster): Blocky DNS record for `grafana.homelab.local` (sync phase), live datasource connectivity proof, Loki wiring per ADR-062, OIDC when issuer exists, HTTPRoute standard extraction (vpn + grafana + 4 existing routes as evidence).
