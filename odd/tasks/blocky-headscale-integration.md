# ODD Plan: Blocky–Headscale DNS integration (tailnet nameserver announcement)

**Status:** DRAFT — execution gated (see Launch gate). No branch, no source writes until all gates clear.
**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/blocky-headscale-dns`, base = current `main` HEAD at launch). Parallel-safe: no other track owns `apps/headscale/` DNS fields, tailnet route advertisements, or Blocky conditional DNS.
**Authorized by:** user 2026-10-11 (plan draft ONLY; execution requires gate clearance + explicit launch — not granted by this file).
**Launch gate (ALL must clear, in order):** G1 VPS active and `server_url` publicly reachable (remote enroll works); G2 deSEC track landed (real `base_domain`, zero `yourdomain` hits); G3 remote tailnet login proven (outside node enrolled, MagicDNS resolves); G4 operator CRD supports `dns.nameservers` (pinned chart 0.4.0 verified, or 0.5.0 bump landed).
**TDD:** disabled (manifests). Verification = kustomize build + kubeconform + L6 live DNS proof (needs kubeconfig, never blind).
**Delivery strategy:** up to 3 work-unit commits (H1 chart/CRD surface, H2 subnet router, H3 announcement + proof). Conventional commits only, no attribution, no push.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (CRD DNS fields per chart version, subnet-router options, Blocky conditional surface for tailnet clients), coordinator synthesizes. If no subagents available, execute inline in H-order and record the fallback.
**Scope constraint:** headscale `dns.nameservers` (+ optional `extra_records`) + subnet-route advertisement for `192.168.100.0/24` + minimal Blocky conditional/allowlist touch-ups for tailnet clients ONLY. Explicitly OUT: disabling MagicDNS, hand-copying tailnet A records into Blocky `customDNS`, DERP relay phase, OIDC, exposing Blocky `:53` to the internet, secret values (names only, never print). AGENTS.md + opencode.json untouched.
**Reference:** `apps/headscale/README.md` ("MagicDNS vs. Blocky" — the full rationale); `docs/guides/blocky-deployment.md` (clientLookup, conditional DNS, upstream groups); `odd/tasks/headscale-deployment.md` (parent track; this plan closes its "MagicDNS-vs-Blocky full reconciliation" follow-up); `odd/tasks/desec-io-integration.md` (G2); ADR-027 (DNS split: deSEC public / Blocky LAN / MagicDNS overlay), ADR-064/066/067.

## Step 0 — verify inputs (do NOT skip; any failure = STOP, gate still open)

1. Placeholders gone: `rg -n "yourdomain" apps/headscale/` (expected: zero hits — else STOP, G2 open).
2. Remote login proven: outside node enrolled and `ping <node>.<base_domain>` resolves via MagicDNS (else STOP, G1/G3 open).
3. CRD DNS surface confirmed: `kubectl explain headscale.spec.config.dns` (or chart schema) shows `nameservers`/`search_domains` (else STOP → H1 must land first).
4. No existing announcement: `rg -n "nameservers|extra_records" apps/headscale/` (expected: zero hits — else reconcile, do not duplicate).
5. Known-good anchors (do not modify, ground truth):
   - Blocky LB `192.168.100.242:53` UDP/TCP (`.../blocky/base/helm-release.yaml` service; `config.yaml:82-89` owns `*.athanor.local → .241`)
   - Tailnet `100.64.0.0/10` (`.../cilium/base/networking/cidr-groups/cidr-group-headscale.yaml:8`)
   - K3s pools `10.42.0.0/16` / `10.43.0.0/16`; internal-gateway `.241`

## H1 — operator DNS surface (repo-only, needs NO VPS)

1. Resolve the 0.4.0→0.5.0 skew (follow-up from headscale track): bump or confirm 0.4.0 CRD already exposes `dns.nameservers` (global vs split), `search_domains`, `extra_records`. Record exact fields + chart version as evidence.
2. Change manifests only for what the bump requires; nothing here alters live DNS behavior.
3. Verify L1→L4 green on touched overlays (kustomize build + kubeconform, scoped-gate doctrine).
4. Commit what changed: `feat(headscale): <extend|confirm> operator DNS surface for tailnet nameservers` (no empty commits — verification-only outcomes are recorded here, not committed).

## H2 — subnet router: tailnet→LAN path (repo-only, LAN-validable, needs NO VPS)

1. Scout options first, then deploy ONE: tailscale subnet router on LAN advertising `192.168.100.0/24` (preferred) or cluster-egress equivalent. Never expose Blocky `:53` to the internet.
2. Approve the route in headscale; verify from an enrolled LAN-side node through the tailnet: `dig @192.168.100.242 <svc>.athanor.local` returns `.241`.
3. Adjust CNP only if the existing `tailscale-overlay` group does not cover the path; keep the diff minimal.
4. Commit: `feat(headscale): advertise LAN route for tailnet DNS path`.

## H3 — announce Blocky as tailnet nameserver (GATED: G1–G4 ALL clear)

1. Set headscale `dns.nameservers` as split-DNS: `athanor.local → 192.168.100.242`; MagicDNS stays authoritative for `base_domain`; public resolution untouched.
2. Negative controls (all must hold): `base_domain` still resolves via MagicDNS; public names via deSEC/upstream; MagicDNS enabled; zero static tailnet records in Blocky `customDNS`.
3. L6 proof from OUTSIDE (remote client, never blind): resolve one tailnet name + one LAN name + one internet name; record latencies and which server answered each.
4. Commit: `feat(headscale): announce Blocky as split-DNS nameserver for tailnet`.

## Acceptance (all checked with observed proof)

- [ ] Remote client resolves `<node>.<base_domain>` (MagicDNS), `<svc>.athanor.local` (Blocky via tailnet), public name (deSEC/upstream).
- [ ] Blocky `:53` unreachable from the internet (scope guard re-verified post-H3).
- [ ] MagicDNS enabled; no tailnet records in Blocky `customDNS`.
- [ ] L1→L4 green on every work-unit commit + L6 proof recorded above.

## Next step after H3

Mark the "MagicDNS-vs-Blocky full reconciliation" follow-up CLOSED in `odd/tasks/headscale-deployment.md`; close the worktree per house rule (fresh session review, `tea` PR, never local `wt merge`).
