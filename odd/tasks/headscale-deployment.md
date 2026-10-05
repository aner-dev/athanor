# ODD Deploy: Headscale access plane (control plane first, relay later)

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/headscale`, base = current `main` HEAD at launch).
**Authorized by:** user 2026-10-05 (scout survey + ADR-064 Proposed with 5 locked decisions).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (scoped-gate doctrine — absolute green not required on known-red base).
**TDD:** disabled (manifests). Verification = commands below + live-cluster proof where marked (L6 needs kubeconfig, never blind).
**Delivery strategy:** 3 work-unit commits (A operator+CRDs, B server manifests, C exposure+DNS). Conventional commits only, no attribution.
**Scope constraint:** operator enablement + server/user/namespace + ESO secret + internal HTTPRoute + CNP + Blocky DNS entries ONLY. Explicitly OUT: OIDC integration (no IdP exists — pre-auth keys per ADR-064 §3), DERP/STUN UDP exposure + LB allocation (relay phase later), MagicDNS-vs-Blocky full reconciliation beyond `vpn.*` entries, secret values (names only, never print). AGENTS.md + opencode.json untouched.
**Reference:** ADR-064 (the 5 decisions); scout survey 2026-10-05 (placeholders, gaps, collisions, open questions); `docs/guides/homelab-networking.md` (subnets, LB pool `.192/29`); namespace-contract skill.

## Step 0 — verify inputs (do NOT skip)

1. Placeholders still present: `rg -n "yourdomain" apps/headscale/` (expected: `server_url` + MagicDNS `base_domain` hits).
2. Operator disabled: `rg -n "headscale-operator" infrastructure/controllers/extended/networking/kustomization.yaml` (expected: commented line).
3. No live Headscale in git: `rg -l "kind: (HTTPRoute|TCPRoute|UDPRoute)" apps/headscale/` (expected: zero hits); `rg -l "headscale" clusters/` (expected: zero hits — no Flux Kustomization yet).
4. Namespace contract: `apps/headscale/base/namespace.yaml` carries `network-zone` (label-taxonomy track); confirm + record value.
5. Known-good anchors (do not modify, ground truth):
   - Cilium group `tailscale-overlay: 100.64.0.0/10` (`.../cilium/base/networking/cidr-groups/cidr-group-headscale.yaml:8`)
   - K3s pools `10.42.0.0/16` (pods) / `10.43.0.0/16` (services) — prefixes must not overlap
   - Gateway listeners 80/443 only (`gateway-internal.yaml`, `gateway-external.yaml`)

If step 0 shows the operator already enabled or routes already present, STOP and report instead of duplicating.

## A — operator + CRDs + Flux wiring

1. Uncomment `headscale-operator/production` in the networking kustomization; verify operator HelmRelease (`0.4.0`) + namespace manifests sane (operator ns vs app ns `headscale-system` split is intentional — do not "unify").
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
