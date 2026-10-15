# fix/gateway-403 — ODD feature document (Step 0)

Objective: find the denier behind cluster-wide HTTPS `403 Access denied` (`server: envoy`, 15-byte body) on ALL Gateway API routes (forgejo, registry, hubble, longhorn, blocky, flux) and land the minimal fix. Work executes in a human-created `fix/gateway-403` worktree, never in this `main` worktree.

Problem: every `https://*.athanor.local` through `internal-gateway/websecure` returns `403 Access denied` from Envoy while direct port-forward to backends returns `200 OK`. Bogus hostname returns 404, so routes match and something denies in L7. Gateway control plane is healthy (Programmed, Accepted, secret sync working, Cilium 1.20.2 stable 61d). Symptom exists since >=2026-10-11. Podman registry pushes and all UI/API traffic via Gateway are blocked.

Why: Gateway is the single front door for UIs, APIs, and the OCI registry; with it returning 403, CI image pushes (`ci-image-node` N1/N2 verification) and daily ops are blocked.

Scope: Gateway API data path only — `internal-gateway` listeners/routes, Cilium Envoy DaemonSet + xDS-delivered L7 policy, CNP/CCNP objects selecting backends or Envoy, Flux reconciliation of the apps/networking layers.

Constraints:
- forgejo canonical; no pushes to github/origin mirrors; no PRs against them.
- No secret values in code or logs; SOPS/teller files untouched.
- Read-only research first: no manifest edits, no pod deletion, no restarts until the denier is proven. `kubectl exec`/`port-forward`/logs are allowed (read-only); `kubectl run` test pods stay in the user shell per `net-probe`.
- No cluster mutation from CI; L6 never runs in CI.
- Worktree rule: implementation commits happen in the `fix/gateway-403` worktree on its branch; this `main` worktree only carries this tracker (Step 0).

Authorized scope: this tracker; in worktree: Gateway/CEC/CNP manifests directly on the deny path. Out of scope: Cilium version upgrades (1.20.2 already carries upstream 43130 fixes), backend app changes (backends proven healthy), registry cert trust on workstations (separate track if needed).

Acceptance criteria:
- Root cause proven with live evidence (policy verdict / envoy access log / xDS dump naming the denying object), not inferred from static manifests.
- After fix: `curl -k https://forgejo.athanor.local/` and `https://registry.athanor.local/v2/` return backend responses (no 403); all 6 hosts verified.
- `podman login/push` to `registry.athanor.local` works end-to-end (unblocks `ci-image-node`).
- No new failures vs L2/L3 baseline; `git status` shows only intended files.

Applicable checks: `curl -ksS` per-host probes, `kubectl get/describe/logs`, `cilium monitor -t policy-verdict` paired with probes, `hubble observe --verdict DROPPED` once relay is reachable, L1→L4 locally on touched manifests. No L6 in CI.

TDD: off. Source: infra/networking investigation, no test runner configured. Ordinary functional checks only. Recurring asserts (if any) go to `tests/network/zero-trust-smoke.sh` per `net-probe`.

Delivery strategy: ask-on-risk (default). Forecast unknown until denier is found; slice fix separately from research notes.

Route declaration: full delegation with parallel scouts for research (3+ areas: gateway xDS, live L7 policy, flux/apps state); direct inline for the eventual fix if single-surface, delegated writer if multi-surface.

Delegation mandate: coordinator synthesizes, scouts explore. Hard gate: coordinator writes ZERO manifest edits before parallel scouts return file:line evidence — scouts return evidence only. Research stays read-only; findings alone never authorize scope expansion.

## Root cause (PROVEN live 2026-10-15, do not re-investigate)

`cilium monitor --type l7` paired with `curl -k https://forgejo.athanor.local/` captured the exact upstream signature:

`Request http from 0 ([reserved:ingress]) to 0 ([reserved:world]), identity 8->2, verdict Denied`

Mechanism per upstream `cilium/cilium#49297` (reproduced + root-caused by contributor `ankitaojha123` on 2026-10-15, labels `kind/bug + sig/policy`): Envoy evaluates EGRESS policy on the upstream hop as source `reserved:ingress` (8); the backend resolves via ipcache to `reserved:world` (2); no rule allows ingress→world egress, so Envoy's local filter returns 403 `Access denied` before proxying. (`cilium endpoint get` omitting identity 8 is a CLI display artifact — `getIdentities` skips `DestPort != 0` rules — not a BPF map loss.)

Fix direction (upstream-blessed workaround, reversible): add `world` alongside `ingress` in `fromEntities` on the route ports of the backend CNPs. Chosen over widening Envoy egress because backend pod IPs are not directly routable from outside — the only exercisable path stays via the Gateway. Revert when upstream ships the proper fix (`fromEntities: [ingress]` alone should suffice).

Prior-art reconciliation: Oct-11 session already proved L7-only (SSH L4 healthy), CNPs innocent, and filed #49297; Oct-10 decision PAUSED `ci-image-node` until the gateway fix is confirmed — that pause STANDS, and the earlier suggestion to open a `fix/ci-image-node` worktree is WITHDRAWN until F1 verifies green.

## Tasks

- [x] R1 (P0) — Live L7 proof. Done 2026-10-15: `policy-verdict` L3 all-allow + `--type l7` 8->2 Denied line above; repo CCNPs carry zero L7; backend allow-all union cannot explain an ingress-side deny (denial is Envoy-egress-side evaluation).
- [x] R2 (P0) — Gateway xDS path. Done 2026-10-15: CEC has no RBAC/deny filters; RDS delivers clean routes (bogus host → 404 proves matching works); upstream repro confirms mechanism; Envoy 12:28 restart is incidental (post-dates symptom onset 10-11).
- [x] R3 (P1) — Flux/apps staleness. Done 2026-10-15: live-only `forgejo-intra*` are manual `kubectl` legacy (2026-09-14, allow-only, harmless); `layer-05-apps` stuck on `forgejo-db Cluster InProgress` is a SEPARATE storage-plane issue (kube-system hubble 403s prove apps-staleness is not causal).
- [ ] F1 (P0) — Apply workaround: `world` next to `ingress` in backend CNP ingress rules, port-scoped to route ports (forgejo:3000, registry shares backend, longhorn:80, hubble:80, blocky:4000, flux-operator:9080, rustfs-console:9001 — confirm exact set live). Verify all hosts stop 403 + `podman login` works. Gated on user authorization.

## Evidence (pre-gathered, Step 0)

- Live 2026-10-15: `cilium-secrets` holds sync secret; operator logs `Syncing secret athanor-internal-wildcard-tls → cilium-secrets`; both Gateways `Programmed: True`; HTTPRoutes `Accepted + ResolvedRefs: True`; CEC `cilium-gateway-internal-gateway` has no RBAC/deny filters (HCM + router + TLS only).
- Probes: `https://forgejo.athanor.local/` → 403 `Access denied` (15B, `server: envoy`); bogus host → 404; `http://` → 404; `registry.athanor.local/v2/` → same 403; hubble/longhorn/blocky/flux → all 403. Direct `port-forward svc/forgejo-forgejo-http:3000` → 200 OK.
- Repo: zero L7 `rules:` in production CCNPs; only L7 in repo is `http: - {}` (forgejo rule 3, longhorn). `ccnp-global-zero-trust-baseline` is pure default-deny, no L7. `ccnp-entity-ingress-gateway-envoy` pins world→80/443/2222, egress open to cluster.
- History: 2026-10-11 L4-only probe (`dd50ed8`) + revert (`5cf8046`) on forgejo CNP — applicability unverified (may never have reconciled). Upstream `cilium/cilium#43130` (Gateway TLS secret-sync race) does NOT match: fixed in filet 1.20.x line, and live sync is healthy.
- Tooling: `athanor-reviewer` scout failed once (`opencode/nemotron-3-super-free` unavailable) — retry, else inline mapping. `hubble observe` unavailable (relay refused on :4245).

## Progress

- 2026-10-15: tracker drafted + committed to `main` as Step 0 (single-file, no push). All tasks pending; next: human creates `fix/gateway-403` worktree from this base, then S1–S3 scouts run inside that worktree session.

## Next step

Human runs `wt switch --create fix/gateway-403` from this commit, opens the execution session in that worktree, pastes the coordinator prompt (below), and scouts S1–S3 map the deny chain read-only.

## Coordinator prompt (paste in worktree session)

```markdown
Coordinate `odd/tasks/fix-gateway-403.md` in this worktree (branch `fix/gateway-403`, stay here). Research phase is READ-ONLY: zero manifest edits until R1–R3 close with live proof naming the denying object.

1. Read the tracker in full; it is SSOT. Reconcile with Engram topic `odd/fix-gateway-403/tasks` (mem_context + mem_search). Preserve both versions on conflict, never silently overwrite.
2. Spawn 3 parallel read-only scouts (evidence only, file:line + observed command output):
   - S1 live-L7: for each of the 6 backends, dump the effective ingress policy (`cilium endpoint get <id>`, live CNP/CCNP union incl. `forgejo-intra*` origin), capture `cilium monitor -t policy-verdict` paired with per-host curls, identify any L7 deny.
   - S2 gateway-xDS: RDS `listener-secure` route table (direct responses? per-route filters?), CEC-vs-live delta, cause of today's 12:28 Envoy restart, `BackendTLSPolicy`/route status deltas.
   - S3 flux-state: why `layer-05-apps` is stuck reconciling, reconcile timestamps vs the 2026-10-11 probe commits (did dd50ed8 ever go live?), what creates live-only `forgejo-intra*` CNPs.
3. Synthesize: ONE named denier with live proof, ranked alternatives killed with evidence lines. Then propose F1 (minimal fix) for user authorization — do NOT implement without it.
4. Constraints: forgejo remote only; no secrets in logs; no `wt`/worktree commands; `kubectl run` pods stay user-shell (emit exact commands); port-forwards/exec/logs allowed. Conventional commits, no attribution, no push/PR/merge (human decides).
```
