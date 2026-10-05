# ODD Deploy: Headscale access plane (control plane first, relay later)

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/headscale`, base = current `main` HEAD at launch). Parallel-safe: no other track owns `apps/headscale/`, `infrastructure/controllers/extended/networking/headscale-operator/`, or the Blocky `vpn.*` records.
**Authorized by:** user 2026-10-05 (scout survey + ADR-064 Proposed with 5 locked decisions; pre-headscale Gates A+B CLOSED via ADR-066/067 Accepted).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (scoped-gate doctrine — absolute green not required on known-red base).
**TDD:** disabled (manifests). Verification = commands below + live-cluster proof where marked (L6 needs kubeconfig, never blind).
**Delivery strategy:** 3 work-unit commits (A operator+CRDs, B server manifests, C exposure+DNS). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (placeholders, operator wiring, CRD kinds, route absence, namespace labels), coordinator synthesizes. If no subagents available, execute A→C inline in order and record the fallback.
**Scope constraint:** operator enablement + server/user/namespace + ESO secret + internal HTTPRoute + CNP + Blocky DNS entries ONLY. Explicitly OUT: OIDC integration (no IdP exists — pre-auth keys per ADR-064 §3), DERP/STUN UDP exposure + LB allocation (relay phase later), MagicDNS-vs-Blocky full reconciliation beyond `vpn.*` entries, operator version bump 0.4.0→0.5.0 (follow-up, not gate), secret values (names only, never print). AGENTS.md + opencode.json untouched.
**Reference:** ADR-064 (the 5 decisions); ADR-066 (CRD Class 1 already instantiated in operator HR) + ADR-067 (extended placement verdict); `odd/tasks/pre-headscale-gates.md` (Gates A+B CLOSED); `docs/guides/homelab-networking.md` (subnets, LB pool `.192/29`); skills `helmrelease-baseline` (envelope, 0.4.0 pin stays) + `namespace-contract` (labels) + `design-cilium-policy` (CNP Phase 0 needs cluster — signal, never gate).

## Step 0 — verify inputs (do NOT skip)

1. Placeholders still present: `rg -n "yourdomain" apps/headscale/` (expected: `server_url` + MagicDNS `base_domain` hits).
2. Operator disabled: `rg -n "headscale-operator" infrastructure/controllers/extended/networking/kustomization.yaml` (expected: commented line).
3. No live Headscale in git: `rg -l "kind: (HTTPRoute|TCPRoute|UDPRoute)" apps/headscale/` (expected: zero hits); `rg -l "headscale" clusters/` (expected: zero hits — no Flux Kustomization yet).
4. Namespace contract: `apps/headscale/base/namespace.yaml` carries `athanor.io/network-zone: infra` (expected: present — verified 2026-10-05; if missing, STOP as Gate D regression, do not invent the value).
5. Known-good anchors (do not modify, ground truth):
   - Cilium group `tailscale-overlay: 100.64.0.0/10` (`.../cilium/base/networking/cidr-groups/cidr-group-headscale.yaml:8`)
   - K3s pools `10.42.0.0/16` (pods) / `10.43.0.0/16` (services) — prefixes must not overlap
   - Gateway listeners 80/443 only (`gateway-internal.yaml`, `gateway-external.yaml`)

If step 0 shows the operator already enabled or routes already present, STOP and report instead of duplicating.

## A — operator + CRDs + Flux wiring

1. Uncomment `headscale-operator/production` in the networking kustomization; verify operator HelmRelease (`0.4.0` pinned, stays — bump is follow-up) + namespace manifests sane (operator ns vs app ns `headscale-system` split is intentional — do not "unify"). CRD policy `install.crds/createReplace + upgrade.crds/createReplace` already instantiates ADR-066 Class 1 — do NOT change it.
2. Confirm CRD kinds available for B (`Headscale`, `HeadscaleUser` from `headscale.infrado.cloud/v1beta1`); if the chart version lacks them, STOP and report (do not invent CRDs).
3. Add Flux Kustomization for `apps/headscale` (follow an existing app's entry shape; create `production` overlay patch only if needed, keep base clean).
4. Commit: `feat(headscale): enable operator and Flux wiring`.

## B — server manifests per ADR-064

1. `server_url` → `https://vpn.athanor.dedyn.io` (ADR-064 §1).
2. `prefixes` → pin `100.64.0.0/10` + `fd7a:115c:a1e0::/48` explicitly (ADR-064 §2).
3. Pre-auth key path (ADR-064 §3): `api_key.auto_manage` stays, backed by ESO `ExternalSecret` (new file, follow forgejo/atuin pattern); no OIDC block.
4. `HeadscaleUser`: replace dummy email with the real admin identity (ask-free default: keep `anerleon` user ref, set a real contact only if the user provides one — never invent personal data beyond what is in repo).
5. `production/kustomization.yaml`: TLS/SOPS patch only as needed; keep minimal.
6. Commit: `feat(headscale): configure server per ADR-064`.

## C — exposure (internal first) + DNS + policy

1. Internal `HTTPRoute` `vpn.athanor.local` → `:8080` (ADR-064 §4); NO external route, NO UDP routes in this phase.
2. CNP for `headscale-system` (follow ntfy mold; consume the `tailscale-overlay` CIDRGroup where selectors need it; do NOT invent new zone semantics).
3. Blocky `customDNS`: add `vpn.*` entries; reconcile the stale `.241` vs documented `.192` ONLY for the records touched (do not reaudit all of Blocky here).
4. Commit: `feat(headscale): expose via internal route with policy and DNS`.

## Acceptance criteria

- `kustomize build` of headscale base/production + operator overlay succeeds; kubeconform 0 invalid on touched paths.
- `scripts/check-adr.sh` PASS; label verifiers still PASS (new namespace/labels comply).
- kube-linter: no new findings on touched files.
- Placeholders gone: `rg -n "yourdomain" apps/headscale/` returns zero hits.
- 3 work-unit commits with the messages above.
- Follow-ups (NOT this task, require live cluster): `kubectl get headscale,headscaleuser -A`, tailnet login against the real URL, DERP relay phase (`:3478`/`:41641` + LB allocation), OIDC when an issuer exists, MagicDNS-vs-Blocky full reconciliation, VM self-probe lever proof (this access plane unblocks it).
