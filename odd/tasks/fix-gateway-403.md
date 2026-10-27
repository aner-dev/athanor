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

EXCEPTION (2026-10-17, user-authorized): the Cilium upgrade ban was lifted once, to test whether a patch release fixes the CEC ingestion failure. 1.20.2 → 1.20.3 was applied in-cluster, the hypothesis was REFUTED, and 1.20.3 was KEPT and landed on `main` (PR #43) because reverting would force a downgrade of a healthy release that exhibits the same failure.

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
- [x] F1 (P0) — Apply workaround: `world` next to `ingress` in backend CNP ingress rules, port-scoped to route ports (forgejo:3000, registry shares backend, longhorn:80, hubble:80, blocky:4000, flux-operator:9080, rustfs-console:9001 — confirm exact set live). Verify all hosts stop 403 + `podman login` works. Gated on user authorization. (MERGED #39 `2c54bc3`; live verdict INSUFFICIENT → F2)
- [x] F1-verdict (P0) — INSUFFICIENT (2026-10-16): both halves live + xDS-verified + Envoy restarted, identical 8->2 deny on all hosts. See F2.
> **SUPERSEDED BY F3 (`f31f3e44`) — read the F3 and F3-verified entries below.** The live lane
> is `protocol: TCP` plus a single `TCPRoute`; the `TLS`/`Passthrough` listener shape and both
> `TLSRoute`s no longer exist. Wherever this document still describes the `:9443` lane as "TLS
> passthrough" or "SNI-shared", read it as the chronological record of F2, not as current state.
- [x] F2 (P0) — TLS-passthrough bypass for Forgejo (UI+registry+runners) on dedicated `:9443`: Gateway `forgejo-tls` listener, `TLSRoute`s (SNI-shared), Forgejo `PROTOCOL=https` + mounted wildcard + `ROOT_URL` with `:9443`, CNP rule 3 pure-L4, CCNP `:9443` lane, runner daemon/labels on https/:9443. Verify: `curl -k https://forgejo.athanor.local:9443/`, `podman login/push registry.athanor.local:9443`, runner re-registration log. (MERGED #40 `a53d0e6` + #41 `1860332`; live + Flux-reconciled)
- [ ] F3 (P0) — Make the Forgejo lane **actually** pure-L4. The `forgejo-tls` Gateway listener
  becomes `protocol: TCP` (no `tls:` block) and the two `TLSRoute`s are replaced by one
  `TCPRoute` (`apps/forgejo/base/networking/route-tcp-ui-registry.yaml`). Why F2 failed:
  `protocol: TLS` + `tls.mode: Passthrough` is *not* pure L4 in Cilium — the connection is
  still handed to the host-networked `cilium-envoy` (`tls_inspector` + SNI `tcp_proxy`
  chains, both visible in the CEC), and that proxy is the component that denies the upstream
  hop. Symptom: TCP connects, ClientHello is sent, RST comes back, and `cilium-dbg monitor
  -t drop` shows **zero** datapath drops (the deny is above the datapath). Proof that
  `protocol: TCP` avoids Envoy entirely: the `ssh` listener on 2222 carries traffic end to
  end while having **no** CEC entries at all. Also adds `host` to CNP rule 3, required for
  node-local clients because this workstation IS `athanor-node-01`. Verify post-merge:
  `curl -k https://forgejo.athanor.local:9443/` from the node AND from a LAN device, plus
  `podman login registry.athanor.local:9443`.
- [x] F3-verified (P0) — MERGED (`f31f3e44`) + VERIFIED LIVE (2026-10-17). Flux applied all
  five layers at `main@f31f3e44` after a manual `flux reconcile` (the GitRepo webhook still
  does not fire on merges). Evidence:
  - `internal-gateway` listener `forgejo-tls` is now `protocol: TCP`, port 9443,
    `attachedRoutes: 1`, with `ResolvedRefs` / `Accepted` / `Programmed` all `True`.
  - **Node-local client, the case that used to fail:** `curl -k
    https://forgejo.athanor.local:9443/` → `HTTP/2 200` with real Forgejo HTML, 3.4 ms.
  - Registry lane: `https://registry.athanor.local:9443/v2/` → `HTTP/2 401` (the healthy
    anonymous answer) instead of the old TCP reset.
  - Cert end-to-end: Forgejo serves `CN=athanor.local`, issuer `Athanor Homelab Intermediate
    CA`, valid 2026-10-17 → 2026-11-16 (no Envoy termination involved).
  - **Structural proof that Envoy left the path:** the CEC now has **9 Clusters** (was 10 —
    `forgejo:forgejo-tls-passthrough:3000` is gone) and its listeners carry only two
    `http_connection_manager` chains with **empty `serverNames`**; the two SNI-matched
    `tcp_proxy` chains of F2 no longer exist. The duplicate-Cluster class of bug is now
    structurally impossible for this lane.
  - In-cluster consumer control: a pod carrying the runner's labels (so `forgejo-runner-cnp`
    applies) reaches the VIP:9443 → `200`. No egress gap: Cilium evaluates the DNAT'ed
    backend port (3000), which that policy already allows.
  - Unchanged, as expected: `:443` still `403` and a non-matching host still `404` — the L7
    path is untouched and the remaining fix is upstream.
  - ssh lane survived the Gateway rewrite: `Programmed=True`, `attachedRoutes: 2`, and a real
    `ssh -p 2222 git@…` still completes the handshake (`Permission denied (publickey)`).
- [ ] NTFY-1 (P0) — ntfy TCP-bypass lane (`:9444`, same pure-L4 class as F3). State
  pre-merge 2026-10-24, branch `feat/ntfy-cilium-workaround` (base `forgejo/main@a01ff94b`,
  commits: T0 evidence + T1 lane + T1 close): Gateway `ntfy-tls` listener (`protocol: TCP`,
  port 9444), `TCPRoute ntfy-tcp-ui` → `svc/ntfy:8443` (different port from the `:8080`
  HTTPRoute backend — no duplicate-Cluster CEC risk), CNP rule 6 for `:8443` (same entity
  set as rule 5 — new port, not a widening), backend serves TLS itself (`listen-https
  :8443` + `key-file`/`cert-file`, app-namespace wildcard `Certificate
  ntfy-server-wildcard` in `production/` per overlay §3 — deliberately WITHOUT the
  in-cluster Service FQDN Forgejo carries, because ntfy's in-cluster consumers stay on
  plain-HTTP `:8080`; `helm-release.yaml` service `https: 8443` + `server-tls` secret
  mount; `base-url` carries `:9444`). The `:443` HTTPRoute is untouched (stays
  broken-harmless). Pre-merge checks observed: kustomize base+prod+gateways green,
  kubeconform zero NEW findings vs the `a01ff94b` baseline (SOPS-strict + missing-CRD
  classes identical; the +1 error is the new TCPRoute's missing schema, same class as the
  existing routes), server dry-run green, base-integrity PASS, ADR checks PASS. Full
  evidence: `odd/tasks/ntfy-cilium-workaround.md` (that track owns the lane; this tracker
  stays SSOT for live state + revert). Pending (post-merge): manual `flux reconcile` of
  layers 02+05, node-local AND LAN `curl -k https://ntfy.athanor.local:9444/` → ntfy UI,
  controls `:443` still `403` + bogus host `404`, CEC with no SNI/`tcp_proxy` chains for
  the lane, `attachedRoutes: 1`, scrape/probe unaffected. Revert per the standing order
  (ntfy bullets).
- [ ] RUN-1 (P0, separate defect — NOT caused by F2/F3) — `forgejo-runner` has been in
  `CrashLoopBackOff` for ~7h41m (92 restarts): `fail to invoke Declare: internal: 400 Bad
  Request`. Root cause VERIFIED and it is a protocol mismatch, not networking: F2 made Forgejo
  serve **TLS on :3000**, while the live runner asks for `--url=http://…:3000/`. Probes from a
  pod in that namespace: `http://<clusterIP>:3000/api/healthz` → `400` with body `Client sent
  an HTTP request to an HTTPS server.`; `https://<clusterIP>:3000/…` → `200`; through the new
  lane → `200`. The runner uses the ClusterIP (not the gateway), so it was never a victim of
  #49297.
  Config surface is inconsistent and needs a proper look before anything is touched: git's
  `apps/forgejo-runner/base/helm-release.yaml` already declares the working
  `--url=https://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/` (since `a53d0e6`), the
  live HelmRelease declares `--url=https://forgejo.athanor.local/` (no port → that would hit
  the still-broken `:443`), and the live Deployment still runs the pre-F2
  `--url=http://…:3000/`. Helm release `v14` dates from 2026-10-10 while `forgejo-runner-hr`
  reports `Ready=True / Released=True`, so the runner's Helm path has not produced an upgrade
  since before F2. Investigate the Helm/Flux side (patch source, revision, drift) before
  editing any value. CLOSING FACT for the "why no upgrade since 2026-10-10" question: the runner
  is **not adopted by Flux** — `apps/kustomization.yaml` keeps `./forgejo-runner/production/`
  commented out (already recorded in the "Other pending" paragraph above), so no reconcile can
  ever converge it and the F2 change to its HelmRelease never reached the cluster. Its live
  config is human-managed and its live shape is still pre-F2. Note also that the daemon reaches
  the API only at (re)registration, and Forgejo registration tokens are single-use/expiring, so a
  pod restart after F2 was enough to start this loop — it is a restarted runner hitting a TLS
  port over HTTP, not a gradual degradation.
  FIX LANDED IN-WORKTREE 2026-10-17 (`0aef3d4` + `c942886`, branch
  `fix/forgejo-runner-adoption`): layer-05-apps now adopts the component and the namespace PSS
  is corrected in git. Full evidence and the acceptance criteria live in "## RUN-1" below; live
  verification follows the merge. Do NOT re-investigate the diagnosis.
- [ ] DRIFT-1 (P2) — Cluster-only orphan: the `ssh` listener has **two** attached TCPRoutes,
  both pointing at `forgejo-forgejo-ssh:2222` — `forgejo-tcp-ssh` (5d, in git) and
  `forgejo-ssh` (40d, **not in the repo**). Harmless today but it is undetected declarative
  drift on a productive Gateway listener; confirm its origin (older chart release?) and retire
  it deliberately.
- [ ] CCNP-9443 (P2, dead config) — the `:9443` hunk in
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-entity-ingress-gateway-envoy.yaml`
  (`world → reserved:ingress :9443`, added as F2's downstream lane) became DEAD the moment F3
  landed: the lane is `protocol: TCP`, served by the datapath, so **nothing enters cilium-envoy
  on 9443 any more** (verified: the CEC's listeners carry only two `http_connection_manager`
  chains and no `tcp_proxy`/SNI chains). Keeping it only widens the ingress-entity allow surface
  — the opposite of what a pinned policy is for. Drop the hunk (a narrowing, so nothing can
  break) and update the file description. It must NOT be restored by the revert order.
- [ ] ADR-083 premise (P1, needs a human decision) — ADR-083 is `Proposed` and its load-bearing
  premise ("the node cannot reach the Gateway's L7 listeners by construction") was falsified on
  2026-10-17: from this node's host netns the `:443` listener answers `403` from Envoy in 2.5 ms,
  `:9443` answers `200` on the F3 lane, and `:2222` completes an SSH handshake. The earlier
  measurements were taken while the internal-gateway CEC was being dropped whole, when those
  listeners existed for every client, not just for the node. The decision (consume apps via
  ClusterIP) may well survive on its own merits — no hairpin, no VIP dependency — but it needs
  re-justification. ADR governance is not the agent's call: amend or supersede deliberately.
  See also the N1 update.
- [x] D1 (P1) — Durable workaround record: `docs/guides/gateway-49297-world-workaround.md` (world-only-because-upstream, per-workload risk table for all 9 CNPs, revert pointer). Done 2026-10-16 in-worktree. Tracker stays SSOT for live state; the guide is the record that survives the branch.
- [x] W1 (P1) — Upstream watcher: `scripts/check-upstream-49297.sh` + `mise run upstream:cilium-49297` reporting issue state AND local Cilium version. Done 2026-10-16, verified live (`state: open`, local `1.20.2`). Reports only — the revert decision stays human per the standing revert order (needs post-revert curl green). NOTE: `mise tasks ls` cannot load in sandboxed shells (pre-existing: `TF_VAR_age_private_key` reads an age key outside the sandbox XDG); TOML validity confirmed with python tomllib.
- [x] W2 (P1) — Cron automation: `--cron` mode (quiet unless open→closed transition or API error) + state file + weekly crontab line against the long-lived `~/workspaces/homelab` checkout (never a worktree). Done 2026-10-16, fixture-tested (alert-once on transition, silent steady weeks). Workstation cron, not in-cluster: the alert must survive the gateway being broken.
- [x] W3 (P1) — Mandatory push + written standard: `NTFY_URL` required in `--cron` mode (loud exit 2 if unset, so a misconfigured cron can never go quietly blind) + `docs/conventions/watcher-scripts.md` with the thin watcher standard. Done 2026-10-16, tested (missing-NTFY exit 2, failed-POST warns, real POST body verified, attended runs unaffected). Topic URL itself stays runtime config (env at install time, never in repo).
- [x] W4 (P1) — Generic host cron→ntfy wrapper: `scripts/cron-notify.sh` (`<name> -- <cmd>`, silent on success, POST with Title/Priority/Tags on failure, `NTFY_URL` mandatory, per-call `--topic-url` override). Done 2026-10-16, tested (missing-NTFY exit 2, success silent with output+code preserved, failure POST Title+exit+tail verified, original exit code kept). Upstream's own answer is thin chaining or `ntfy-run`; house wrapper wins (zero new deps, same standard as W1–W3).
- [ ] N1 (P1) — Node-local access standard (ADR-083, Proposed): keep Gateway on LB VIPs (reject hostNetwork mode); node consumes apps via ClusterIP with per-name resolution override + port alignment. For Forgejo: hosts entry `forgejo.athanor.local → 10.43.122.247` + optional Service port `9443 → targetPort http`. CNP host-allowance verified (HTTP 200 from node→ClusterIP:3000). Implementation can ship independently of the Flux deadlock fix. **PREMISE UPDATE 2026-10-17 (after F3):** the node *does* reach the Gateway's L7 VIP — measured from this same host netns that `:443` answers `403` (Envoy) in 2.5 ms and the F3 `:9443` lane answers `200`. The original premise came from measurements taken while the internal-gateway CEC was dropped whole, when those listeners existed for no client at all. ClusterIP consumption may still be the better standard on its own merits (no hairpin, no VIP dependency, no dependency on the gateway's health), but it must now be argued on those, and the `:9443` lane is a working node-local path today. See the ADR-083 premise task.
- [x] G1 (P0) — F2 Flux deadlock RESOLVED (2026-10-17): PR #42 `eb8bd89` (branch `fix/gateway-403`, single commit `31f9756`) landed the Forgejo readinessProbe `scheme: HTTPS` on `main`. Effect: `HelmRelease/forgejo/forgejo` → `Ready=True (UpgradeSucceeded)` and `layer-05-apps`, stalled on exactly that resource, caught up. The temporary live Deployment patch (declared drift) is now convergent with git. No fresh-session review ran — subagent spawning is denied in this runtime; declared openly in the PR body.
- [x] C1 (P0) — Cilium 1.20.3 in-cluster validation + landing (2026-10-17, under the scope exception above): PR #43 `cb118fc` (branch `chore/cilium-bump`, one line `tag: "1.20.2" → "1.20.3"`, diff-scoped so the bump never rode inside a `fix/` PR). Premise under test REFUTED — see the refutation section. `cilium-hr` `Ready=True (UpgradeSucceeded)`, agent/operator `v1.20.3`, `cilium-envoy` `v1.38.6`, pods 1/1.
- [x] CEC-1 (P0) — CEC ingestion root cause PROVEN live (2026-10-17): the agent's CEC
  reflector (`pkg/ciliumenvoyconfig/k8s_reflector.go:136`) parses `spec.resources` and
  drops the ENTIRE CEC with a warn when it finds duplicate xDS resource names
  (`Skipping CiliumEnvoyConfig due to malformed xDS resources`). The live
  `kube-system/cilium-gateway-internal-gateway` CEC carries `Cluster
  forgejo:forgejo-forgejo-http:3000` **twice** (byte-identical). Evidence + repro:
  `odd/tasks/fix-gateway-403-cec-ingestion.md`.
- [x] CEC-2 (P0) — Discriminators closed (2026-10-17): (a) a minimal scratch CEC is
  ingested in ~20 s → pipeline healthy, failure is object-specific; (b) a byte-faithful
  scratch copy of the real CEC is dropped with the duplicate-Cluster warn → content, not
  identity; (c) the same copy with the duplicate removed is ingested AND produces real
  Envoy listeners → dedupe is sufficient. Reproduced inside a reversible scratch
  namespace; zero productive objects touched.
- [x] CEC-3 (P0) — Fix direction DECIDED (2026-10-17, user-authorized): give the
  `forgejo-tls` passthrough lane its own Service so the operator stops emitting a duplicate
  Cluster. Chosen over reverting F2 and over waiting for upstream. Rationale: (a) reverting
  F2 restores ingestion but re-exposes the still-unfixed `8->2` deny, so the portless
  `https://forgejo.athanor.local` goes back to 403 — a net regression that also drops the
  only lane not subject to Envoy L7 (`:9443` is pure L4); (b) the passthrough lane is the
  temporary workaround, so it — not the durable `websecure` routes — is what gets the extra
  Service, keeping the F2 revert list self-contained; (c) the operator's cross-listener
  dedupe must not be relied on until upstream confirms it exists.
- [x] CEC-6 (P0) — Implement the CEC-3 fix (2026-10-17): new
  `apps/forgejo/base/networking/service-tls-passthrough.yaml` (same pod selector as
  `forgejo-forgejo-http`, port 3000 → `targetPort: http`) + both `TLSRoute`s repointed to it
  + kustomization resource line. The operator's Cluster name becomes
  `forgejo:forgejo-tls-passthrough:3000`, distinct from `forgejo:forgejo-forgejo-http:3000`
  — exactly the dedupe CEC-2 proved sufficient for the CEC to ingest and materialise real
  listeners. Checks: L2 `kustomize build apps/forgejo/base` green; targeted L3 on the
  rendered bundle `Valid: 3, Invalid: 0`; selector NOT mutated by the kustomize label
  injection (`includeSelectors: false`); CNP needs no change (same pods, same port 3000).
- [x] CEC-7 (P0) — DONE (2026-10-17, post-merge `7e8eacf`). Flux applied both owning layers
  (`layer-02-controllers-core` + `layer-05-apps` → `main@7e8eacf`); the GitRepo interval is
  10m and the `forgejo-receiver` webhook did NOT pick the merge up, so a manual
  `flux reconcile` was required. Verified: the regenerated CEC has **10 Clusters, 10
  distinct** (`forgejo:forgejo-forgejo-http:3000` and `forgejo:forgejo-tls-passthrough:3000`
  coexist); the agent ingested it (`statedb` hits 19); the `internal-gateway` listeners are
  back — `listener::127.0.0.1:10837` + `listener-443::127.0.0.1:10951` (before: none). The
  unnamed `listener` carries 3 filter chains: one `http_connection_manager` plus `tcp_proxy`
  chains keyed by SNI `forgejo.athanor.local` / `registry.athanor.local`. NOTE: the CEC has
  no `listener-9443` and never mentions 9443 at all — the F2 passthrough chains hang off the
  unnamed listener, so "does a per-port listener exist?" was never a valid check for that
  lane.
- [x] CEC-7-verdict (P0) — The deny is STILL LIVE on 1.20.3 and it is **NOT** a NetworkPolicy
  allow-list problem. `HTTP/2 403` + body `Access denied` reproduced from three identities:
  (a) this workstation (which IS a cluster node → `reserved:host`), (b) the Forgejo pod, and
  (c) a temporary pod in ns `forgejo-runner` — an identity the CNP **explicitly allows** to
  `:3000`. Adding `host` to the CNP's `:3000` allow-list changed nothing (patched live,
  re-probed, reverted). Control that isolates the fault: the gateway's SSH `:2222` lane
  carries a full SSH handshake from the node (`Permission denied (publickey)` = handshake
  completed), so L3/L4 `fromEntities` enforcement and gateway→backend delivery are healthy
  and only the Envoy-mediated path denies.
- [x] CEC-7-downgrade (P0) — Version downgrade RULED OUT as a fix, on the upstream issue's
  own evidence. `cilium/cilium#49297` (filed by the user, still open) states in its
  Regression section: *"the Cilium version did not change in that window (1.20.1 throughout)
  and no policy file changed either … Not a version regression that I can bisect"*, and
  *"First observed on v1.20.1"*. So 1.20.1 is already affected: reverting the chart pin buys
  nothing and costs a CNI rollback. The earlier timeline correlation (pin `1.20.1 → 1.20.2`
  at `765b0b8`) is therefore NOT the onset; it was a coincidence. The F1 `world`-next-to-
  `ingress` workaround documented in the issue was already applied and reported ineffective,
  so nothing new needs filing — but the evidence below is worth a comment on it.
- [ ] CEC-5 (P1) — File the upstream issue (draft ready in
  `odd/tasks/fix-gateway-403-cec-ingestion.md` §7): duplicate xDS resource name silently
  drops the whole CEC while `Gateway Programmed=True`. NOT published — user decides; the final
  source text for rewriting is draft B in `odd/tasks/fix-gateway-403-upstream-drafts.md`, which also
  carries draft A, a comment for #49297 with the identity-independence, the
  passthrough-does-not-bypass mechanism and the "denied above the datapath" signature. Both are
  unpasted: the human publishes, then records the URLs here.
  Also ask upstream to confirm the operator-side trigger (two listeners sharing one
  backend) with a scratch-Gateway repro.
- [ ] CEC-4 (P0) — Restore the internal front door. Blocked on the separate `8->2`
  ingress→world deny (F1-verdict, still open; CEC-3 is now closed by CEC-6). CEC ingestion
  alone yields a listener; if the deny is still live the portless `:443` still returns 403.
- [ ] CERT-1 (P0) — `renewBefore` >= the effective (issuer-capped) lifetime. Two live
  Certificates — `kube-system/athanor-internal-wildcard` (`revision: 10065`!) and
  `forgejo/forgejo-server-wildcard` (`revision: 329`) — are in PERPETUAL renewal. Both set
  `duration: 2160h` + `renewBefore: 720h`, but `openbao-pki-issuer`
  (`pki_int/sign/athanor-dot-local`) caps the issued lifetime at 720h, so
  `renewalTime = notAfter - 720h` lands on the issuance instant itself. Repo sources:
  `infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-internal.yaml`
  (pre-existing latent bug) and `apps/forgejo/base/security/certificate-forgejo-tls.yaml`
  (F2, copy-pasted from it). Fix: make `duration`/`renewBefore` respect the cap
  (e.g. `duration: 720h` + `renewBefore: 168h`), or raise the PKI role's `max_ttl`.
  Needs authorization — productive certificates.
- [x] CERT-1-fix (P0) — IMPLEMENTED + VERIFIED (2026-10-17, PR #44 `feca75b`):
  `duration: 720h` + `renewBefore: 168h` on both Certificates, each carrying a comment that
  ties the numbers to the issuer cap. Post-merge verification: cert-manager recomputed
  `renewalTime` to `2026-11-09` (future) **without re-issuing** — `status.revision` stayed at
  329 / 10065 — which is the best possible outcome (no Secret write, no Reloader roll).
- [x] CERT-2 (P0) — RESOLVED by CERT-1-fix: no re-issuance → no Secret write → no Reloader
  annotation change → no new ReplicaSet. Verified post-merge: Forgejo Deployment still at
  `revision 66`, pod `1/1 Running`, 1 ready endpoint. The flap is over.
- [ ] CERT-2 (P0) — Consequence on Forgejo: each re-issuance rewrites Secret
  `forgejo-server-tls`, and F2's `secretTemplate` sets `reloader.stakater.com/auto: "true"`,
  so Stakater Reloader rewrites the pod-template annotation `last-reloaded-from`, producing
  a new ReplicaSet per Secret write (`privateKey.rotationPolicy: Always` amplifies it).
  Observed 2026-10-17 19:22:32Z→19:23:13Z: 11 distinct Reloader hashes in ~18 s, Deployment
  reached `revision 66`, **Forgejo had zero Ready endpoints and `Available=False`** for ~40 s,
  then recovered. Expect the flap to recur on each issuance (~every few minutes).
- [ ] CERT-3 (P1) — Record the gotcha in `docs/til/` (cert-manager `renewBefore` must be
  compared against the ISSUER-CAPPED lifetime, not the requested `duration`; cert-manager's
  DEFAULT `renewBefore` is 2/3 of the real lifetime, which is why every other Certificate in
  the cluster is healthy and only the two that set it explicitly looped).

- [x] L1 (P0) — `layer-02-controllers-core` resumed after the bump landed. Resume raced the cached artifact (`eb8bd89`, still 1.20.2) before the source reconcile reached `cb118fc`, but no downgrade occurred: `OCIRepository/cilium-oci-chart` = `1.20.3@sha256:e84f73cc…` and the running images are `v1.20.3`. Downstream then auto-progressed: layers 01→05 all `Ready` at `cb118fc`.

## Evidence (pre-gathered, Step 0)

- Live 2026-10-15: `cilium-secrets` holds sync secret; operator logs `Syncing secret athanor-internal-wildcard-tls → cilium-secrets`; both Gateways `Programmed: True`; HTTPRoutes `Accepted + ResolvedRefs: True`; CEC `cilium-gateway-internal-gateway` has no RBAC/deny filters (HCM + router + TLS only).
- Probes: `https://forgejo.athanor.local/` → 403 `Access denied` (15B, `server: envoy`); bogus host → 404; `http://` → 404; `registry.athanor.local/v2/` → same 403; hubble/longhorn/blocky/flux → all 403. Direct `port-forward svc/forgejo-forgejo-http:3000` → 200 OK.
- Repo: zero L7 `rules:` in production CCNPs; only L7 in repo is `http: - {}` (forgejo rule 3, longhorn). `ccnp-global-zero-trust-baseline` is pure default-deny, no L7. `ccnp-entity-ingress-gateway-envoy` pins world→80/443/2222, egress open to cluster.
- History: 2026-10-11 L4-only probe (`dd50ed8`) + revert (`5cf8046`) on forgejo CNP — applicability unverified (may never have reconciled). Upstream `cilium/cilium#43130` (Gateway TLS secret-sync race) does NOT match: fixed in filet 1.20.x line, and live sync is healthy.
- Tooling: `athanor-reviewer` scout failed once (`opencode/nemotron-3-super-free` unavailable) — retry, else inline mapping. `hubble observe` unavailable (relay refused on :4245).

## Progress

- 2026-10-15: tracker drafted + committed to `main` as Step 0 (single-file, no push). All tasks pending; next: human creates `fix/gateway-403` worktree from this base, then S1–S3 scouts run inside that worktree session.
- 2026-10-16: F1-verdict INSUFFICIENT — both halves live + xDS-verified (EP894 egress world on route ports; backend EPs ingress from 8) + Envoy rolling restart, identical 8->2 deny on all 9 hosts. Live proof collected (monitor lines, Envoy debug: redirect-port 13042 DROP + backend-PodIP DENY). Follow-up drafted for upstream #49297 (user pastes manually, no gh auth here).
- 2026-10-16: F2 implemented in-worktree, no push: TLS-passthrough bypass for Forgejo on dedicated `:9443` (listener + 2 TLSRoutes + backend wildcard Certificate + Forgejo `PROTOCOL=https`/`ROOT_URL`-:9443 + CNP rule-3 pure-L4 + CCNP `:9443` lane + runner daemon/labels on https/:9443). Route: writer trigger fired (10 files), delegation unavailable in this runtime (subagent `permission.rejected` x3 this session) → inline fallback, recorded.
- 2026-10-17: Cilium 1.20.3 validated in-cluster and LANDED. Two PRs to `forgejo` `main`, both merged: #42 `eb8bd89` (Forgejo readinessProbe `scheme: HTTPS`; closed the Flux deadlock, `layer-05-apps` recovered) and #43 `cb118fc` (Cilium OCI tag `1.20.2 → 1.20.3`, diff-scoped `chore/cilium-bump`). `layer-02` resumed; layers 01→05 all `Ready` at `cb118fc`. The upgrade's premise (CEC ingestion fixed by the patch release) was REFUTED with fresh 1.20.3 evidence — see the refutation section. Repo convention deviation, declared: no fresh-session review ran for either PR (subagent spawning denied in this runtime) and CI could not run for either (runner CrashLoopBackOff, separate track) — both stated in the PR bodies instead of being silently ticked green.

- 2026-10-17 (2): CEC-ingestion investigation (authorized, read-only + reversible scratch
  experiments). Root cause proven: duplicate `Cluster` resource name in the CEC → agent
  skips the whole CEC. Bundled in `odd/tasks/fix-gateway-403-cec-ingestion.md`; new tasks
  CEC-1..CEC-5. No productive object touched; log level unchanged (agent already debug).
- 2026-10-17 (3): second CEC probe round + CEC-3 decision + CEC-6 implementation. Verified
  `cilium/cilium#43130` does NOT match (operator `secret-sync registrations` DO list
  `*v1.Gateway -> "cilium-secrets"`; the sync secret exists, 3 keys, 8d; zero CRD-discovery
  failures). Probed whether the `8->2` deny is still live on 1.20.3 using a deduped scratch
  copy of the real CEC: all 10 hosts answered `HTTP/2 500 server: envoy`, NOT the historical
  `403 Access denied` — recorded as a weak indicator, explicitly NOT proof (synthetic
  listener, no per-SNI chains, source identity `host` not `ingress`). Scratch namespace
  deleted; cluster back to the 2 productive CECs, Envoy external-only. Then implemented
  CEC-6 (own Service for the passthrough lane) and corrected the F2 revert order to delete
  it too. L1/L2/L3 repo-wide still carry PRE-EXISTING failures in overlays path-disjoint
  from this change (cert-manager, keda, trust-manager, velero, `infrastructure/sources`,
  linkding CNPG `retentionPolicy`, agent-observer ClusterRole); `apps/forgejo` is green.
- 2026-10-17 (4): third defect discovered live while diagnosing why the workstation could not
  open the Forgejo UI: a **cluster-wide certificate renewal loop**
  (`renewBefore: 720h` == the issuer-capped 720 h lifetime → `renewalTime` = the issuance
  instant). `kube-system/athanor-internal-wildcard` is at `revision 10065`;
  `forgejo/forgejo-server-wildcard` (F2) at `revision 329`, and via Reloader
  (`auto: "true"` in its `secretTemplate`) it rolled the Deployment to `revision 66` and left
  Forgejo with NO Ready endpoint for ~40 s (19:22:32Z→19:23:13Z) before self-recovering.
  Recorded as CERT-1..CERT-3; NOT caused by this session (RS churn starts 16:22Z) and
  pre-existing in `certificate-internal.yaml`. Forgejo itself was back up at 19:23:13Z with
  1 ready endpoint. Also noted: Forgejo now speaks HTTPS on port 3000 (F2 `PROTOCOL=https`),
  so a plain `http://localhost:3000` attempt returns 400 — a likely source of the "the UI
  does not open" report.

## Refutation: Cilium 1.20.3 does NOT fix CEC ingestion (2026-10-17)

Hypothesis under test (now superseded): the `internal-gateway` CEC never reaching Envoy would be fixed by a Cilium patch release (1.20.3 / upstream PR #48785 candidate). Tested DIRECTLY on the cluster: `layer-02-controllers-core` suspended, `OCIRepository` tag patched to `1.20.3`, source reconciled, `HelmRelease/cilium-hr` upgraded (helm revision 188, chart `cilium@1.20.3+e84f73cc9edc`). Result: **UNCHANGED**.

Fresh evidence on 1.20.3 (agent `cilium-9nggj`):
- `cilium-dbg envoy admin listeners` → `envoy-prometheus-metrics-listener`, `envoy-admin-listener`, `envoy-health-listener`, `cilium-http-ingress:14083`, `kube-system/cilium-gateway-external-gateway/listener`. **No `internal-gateway` listener at all.**
- xDS snapshot: `resource="2 listeners, 1 routes, 1 listeners, 54 networkpolicies"`; the only route update is `kube-system/cilium-gateway-external-gateway/listener-insecure`.
- Reflectors: `job-k8s-reflector-ciliumenvoyconfigs-cec [OK] 1 upserted, 0 deleted, 1 total objects` (and `…-ccec` 1 object) while the API serves 2 CECs: `cilium-gateway-external-gateway` (59d) and `cilium-gateway-internal-gateway` (90m).
- Full agent log: **0 matches** for the string `internal-gateway`.
- `Gateway/cilium-internal-gateway` reports `Programmed=True` — control plane green, data plane empty. Gateway status is NOT a usable signal for this defect.
- Not a warm-up artifact: the upgrade restarted agent + envoy, and annotating the CEC (watch event) had already failed to help in the prior session.

Consequence: the `403 Access denied` chain and this ingestion failure are NOT the same defect, and 1.20.3 is not its fix. CEC-ingestion diagnosis stays OPEN, unstarted, and needs its own authorization.

## CEC ingestion root cause (PROVEN live 2026-10-17)

The `internal-gateway` CEC never materialises because the agent **rejects the whole CEC**:

- `pkg/ciliumenvoyconfig/k8s_reflector.go:136` parses `spec.resources`; on a parse error it
  logs `Skipping CiliumEnvoyConfig due to malformed xDS resources` and never upserts the
  object. The error here is `duplicate Cluster name "<ns>/<cec>/forgejo:forgejo-forgejo-http:3000"`.
- The live CEC contains that Cluster resource **twice** (byte-identical). One duplicated
  name costs the Gateway every listener, not just that cluster.
- Confirmed live: `cilium-dbg statedb` `ciliumenvoyconfigs` lists only the external CEC;
  `cilium-dbg envoy admin config_dump` has zero `internal-gateway` references;
  `Gateway/cilium-internal-gateway` is still `Programmed=True` (operator status, not a signal).

Discriminators (all reversible, scratch namespace only): minimal scratch CEC ingested →
pipeline fine; faithful copy of the real CEC dropped with the duplicate warning → content;
same copy with the duplicate removed ingested AND materialising Envoy listeners → dedupe
suffices. Trigger (evidence-based inference, not isolated-reproduced): four routes on
`internal-gateway` resolve to the same backend across two listeners (`websecure` 443
terminate + the F2 `forgejo-tls` 9443 passthrough); the operator emits the Cluster once
per listener. The `forgejo-tls` listener is the F2 workaround (`a53d0e6`, 2026-10-16) and
the CEC was regenerated `2026-10-17T14:28:49Z`, consistent with F2 being the regression
that turned the earlier `8->2` deny (listener present) into a total blackout (no listener).
Full bundle + upstream issue draft: `odd/tasks/fix-gateway-403-cec-ingestion.md`.

Engram mirror: **PENDING** (2026-10-17). `mem_save` rejects the session project
`homelab` — the MCP resolves project from its own cwd and reports
`ambiguous_project` with only unrelated repos (`pkm`,
`sysadmin.feat-herdr-sessionizer-standard`). Same for a fresh `recovery_token`.
Local tracker is preserved and authoritative; resync the mirror once the MCP cwd
points at the repo or a repo-level `.engram/config.json` exists.

## Timeline: what actually broke, and when (2026-10-17)

Two distinct defects, two distinct onset dates. They must not be conflated.

1. **The `403 Access denied` (original break) — onset with the Cilium chart bump.**
   Evidence: the OCIRepository pin went `1.20.1 → 1.20.2` in `765b0b8` at
   **2026-10-11 14:50:57 -0300**, and the symptom's first recorded date is
   `>= 2026-10-11` (the L4-only probe `dd50ed8` + its revert `5cf8046` are the same
   afternoon). Before that the pin had been `1.20.1` since `2280ac1` (2026-08-18). So the
   user's "it worked a week ago" is consistent: the front door was serving until the
   1.20.2 rollout, i.e. **the original break IS the Cilium regression traced upstream
   (`cilium/cilium#49297`)** — the premise behind filing that issue holds. Caveat, stated
   honestly: this is a tight correlation, not a bisect. The `cilium-hr` HelmRelease history
   only retains 2 revisions (both 2026-10-17: `1.20.2` 15:55:29Z and `1.20.3` 15:57:19Z), so
   the exact cluster-side rollout timestamp of 1.20.2 is not independently recoverable.
2. **The total blackout (no listener at all) — a SECOND, later defect, onset with F2.**
   The `forgejo-tls` passthrough listener (`a53d0e6` + `1860332`, 2026-10-16) makes the
   operator emit `forgejo:forgejo-forgejo-http:3000` twice in one CEC; the agent then drops
   the WHOLE CEC. The CEC was regenerated `2026-10-17T14:28:49Z`. So the visible symptom
   mutated from "403 from Envoy" (listener present, deny) to "nothing answers" (no listener
   at all) — which is why the fix for one does not fix the other.

Cilium `1.20.3` (`5273475`, 2026-10-17) is confirmed NOT to fix defect 2 (see the refutation
section) and has never been tested against defect 1 with a live listener — the listener has
been absent the whole time. CEC-7 is exactly that test.

## Certificate renewal loop — cluster-wide, discovered live 2026-10-17 (third defect)

Found while chasing why Forgejo's web UI was unreachable from the workstation. NOT caused by
this session's work (the ReplicaSet churn starts at 16:22Z, hours earlier) and NOT specific
to Forgejo.

Mechanism, proven by arithmetic rather than inference:

- `Certificate/forgejo-server-wildcard` requests `duration: 2160h` (90 d) with
  `renewBefore: 720h` (30 d).
- `ClusterIssuer/openbao-pki-issuer` signs via `pki_int/sign/athanor-dot-local`, which
  **caps the issued lifetime at 720 h**: the live cert is
  `notBefore 2026-10-17T19:22:28Z` → `notAfter 2026-11-16T19:22:58Z` = 720.008 h, not the
  requested 2160 h.
- Therefore `renewalTime = notAfter − 720h = 2026-10-17T19:22:58Z` — **the issuance instant
  itself**. The certificate is born already due for renewal, so cert-manager re-issues
  forever (`status.revision: 329`). `privateKey.rotationPolicy: Always` means every
  re-issuance also writes a new key, so the Secret always actually changes.
- Each re-issuance rewrites Secret `forgejo-server-tls`; F2's `secretTemplate` adds
  `reloader.stakater.com/auto: "true"`, so Stakater Reloader rewrites the pod-template
  annotation `reloader.stakater.com/last-reloaded-from` → a NEW ReplicaSet per Secret write.
  Live capture: 11 distinct Reloader hashes in ~18 s, Deployment `revision 66`, and a
  ~40 s window (19:22:32Z→19:23:13Z) with **zero Ready endpoints and `Available=False`**,
  i.e. Forgejo genuinely unreachable from the workstation.

Why this is a latent pre-existing bug and not an F2 invention: the SAME `renewBefore: 720h`
lives in `.../certificates/certificate-internal.yaml`, and
`kube-system/athanor-internal-wildcard` is at **`revision: 10065`** — ten thousand
re-issuances of the very wildcard the Gateway serves `*.athanor.local` TLS from. F2 only
copy-pasted it into the `forgejo` namespace and added the Reloader annotation that turned
silent churn into visible rollouts.

Confirmation by elimination: a sweep of every Certificate in the cluster shows exactly two
with `renewalTime` in the past — those two — and they are exactly the two that set
`renewBefore` explicitly. Every Certificate that leaves it unset derives it from the REAL
issued lifetime (2/3), and all of those compute a renewal time in the future. The rule is
therefore precise: **`renewBefore` must be compared against the issuer-capped lifetime, not
the requested `duration`.**

Consequences worth tracking: constant OpenBao PKI signing load and constant Secret rewrites;
the Gateway's TLS secret is re-synced to `cilium-secrets` on every one of those rewrites; and
any workload that opts into Reloader on a secret fed by a looping Certificate will flap.

## RUN-1: forgejo-runner crashloop — diagnosis and fix (2026-10-17)

Diagnosis COMPLETE, read-only, with live evidence. This was never a networking problem, and it
was not caused by F2 alone: F2 changed Forgejo's scheme underneath a runner that had already
diverged from git.

Three different `--url` values existed at once:

| where | value | verdict |
| :--- | :--- | :--- |
| git `apps/forgejo-runner/base/helm-release.yaml` | `https://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/` | correct (ClusterIP, TLS port) |
| live HelmRelease `forgejo-runner-hr.spec.values` | `https://forgejo.athanor.local/` | wrong — no port, would hit the still-broken L7 `:443` |
| live Deployment (what actually ran) | `http://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/` | wrong — plaintext against the TLS port |

Who wrote what (`kubectl get … --show-managed-fields`, decisive):

- `forgejo-runner-hr.spec.values` — last writer `kubectl-client-side-apply`,
  2026-10-09T17:54:31Z. The live HelmRelease values are a hand-applied artifact, not git; that
  URL string exists in git only in revisions older than `fbe5e33`.
- Deployment container args — the writer list includes `kubectl-patch`, 2026-10-10T19:39:42Z,
  four minutes after `helm-controller` created the template at 19:35:18Z. The URL that ran came
  from an imperative patch, which is why no controller reverted it: still release `v14`
  (2026-10-10T19:35:17Z), no `v15`, `observedGeneration == generation == 21`, and
  `spec.driftDetection` unset.
- Namespace — `kubectl-label` moved `pod-security.kubernetes.io/enforce` from `restricted` to
  `privileged` at 2026-10-09T13:48:19Z, two minutes after the namespace was applied by hand.

Why nothing converged: the component is NOT adopted by Flux. `apps/kustomization.yaml` kept
`# - ./forgejo-runner/production/` commented and the live HelmRelease carries no
`kustomize.toolkit.fluxcd.io/name` label, so no reconcile could reach it. Git tried twice —
`fbe5e33` (2026-10-10 19:40 UTC, "route runner direct to Forgejo service") and `a53d0e6`
(2026-10-16, the https scheme) — and neither landed.

Crashloop evidence, from the pod's own log: `level=info msg="Starting runner daemon"` then
`level=error msg="fail to invoke Declare" error="internal: 400 Bad Request"` (104 restarts,
backoff 5m). The daemon reaches the API only at (re)registration and registration tokens are
single-use, so it cannot self-heal: it exits 1 and loops. Forgejo had no runner registered —
**CI was dead**, not degraded.

Measured deltas of the adoption (git-rendered overlay diffed against the live objects, spec
only, volatile metadata and server defaults ignored):

- `defaultPodOptions`, `global`, `persistence` — identical.
- `controllers` — URL, comments, and resources (git requests 300m/384Mi and limits 1000m/768Mi;
  live 200m/256Mi and 500m/512Mi, so adoption raises both).
- `configMaps` — live had `capacity: 1` and image labels with no port
  (`docker://forgejo.athanor.local/...`, i.e. the broken `:443`); git has `capacity: 2` and the
  F2 lane's `:9443` labels.
- `CiliumNetworkPolicy` — live carried an extra `toEntities: [ingress, world]` rule on `:443`
  that git deleted deliberately in `f0f8a3f` ("fix(review): narrow slice A to foundation").
  Adoption removes that widening. It is a convergence to the reviewed state, not a new policy
  decision: the pod's own egress needs are Forgejo `:3000` via the ClusterIP, DNS, and the
  `toFQDNs` allowlist, the endpointSelector does match the live pod
  (`app.kubernetes.io/name=forgejo-runner-forgejo-runner-hr`, so the policy is enforced rather
  than inert), and job containers reach registries through podman on the host, which no CNP ever
  governed. git's `k8s:`-prefixed namespace selector is also the ADR-040 form the live object
  lacks.
- `Namespace` — git said `restricted` while the pod mounts `/run/user/1000/podman` as a
  `hostPath` volume, which the Volume Types control rejects in baseline and restricted alike.
  Git was corrected to `privileged`, matching the live namespace, so adoption converges instead
  of starting to reject the pod.

The change:

- `0aef3d4` `apps/forgejo-runner/base/namespace.yaml` — PSS `enforce: privileged` with the
  hostPath rationale inline; `warn` stays `restricted`.
- `c942886` `apps/kustomization.yaml` — aggregator entry added. That is the adoption decision
  per `docs/conventions/kustomize-overlays.md` §4, kept in its own commit per §6.4.

Checks observed before landing: `kubectl kustomize apps/forgejo-runner/base` exit 0;
`apps/forgejo-runner/production` exit 0; the `./apps` aggregate now renders
`Namespace/forgejo-runner`, `ServiceAccount`, `Role`, `RoleBinding`,
`ExternalSecret/forgejo-runner-credentials` and `HelmRelease/forgejo-runner-hr`, with the PSS
label resolving to `privileged`; `scripts/validate-kustomize.sh` → `PASS: 133 | FAIL: 8`, the
identical 8 pre-existing failures (keda ×3, trust-manager, velero ×2, cert-manager,
`infrastructure`) and no new one.

Acceptance criteria, to be checked after the merge reconciles:

1. `flux get kustomizations` → `layer-05-apps` Ready at the new revision.
2. `forgejo-runner-hr` reaches `v15`, `Ready=True`, and the Deployment's `--url` reads
   `https://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/`.
3. The runner pod is `Running` with 0 restarts and its log shows a successful registration
   instead of `fail to invoke Declare`. This is the only real proof the token/CA path is intact;
   a `401` here would mean the OpenBao-held registration token is stale, which is a separate fix.
4. `kubectl -n forgejo-runner get cnp forgejo-runner-cnp -o json` no longer carries the
   `ingress`/`world` `:443` rule.
5. `ExternalSecret` stays `Ready=True/SecretSynced` and the `:9443` lane is untouched.

Observed status after #48 landed on `main` (`006b23b`) and the layers were reconciled
(2026-10-17, read-only, live evidence):

| # | Criterion | State |
| :-- | :--- | :--- |
| 1 | `layer-05-apps` Ready at the new revision | NOT MET — applied `006b23be`, but the health check fails on the runner HR (RUN-2) |
| 2 | HR `v15`, `Ready=True`, Deployment `--url` on the Service | PARTIAL — attempted `v15` and failed; the Deployment URL is the correct Service TLS URL and the HR carries the `layer-05-apps` label, i.e. it is Flux-managed now |
| 3 | Pod `Running`, 0 restarts, registration in the log | NOT MET — `CrashLoopBackOff`, 10 restarts, `x509` (RUN-2) |
| 4 | CNP without the `ingress`/`world` `:443` rule | MET — only `toFQDNs` and the forged `endpointSelector` remain |
| 5 | `ExternalSecret` `SecretSynced`, `:9443` lane untouched | MET — `Ready/SecretSynced` (29m ago), `:9443` UI `200` and `/v2/` `401` |

Layers 01→04 are `Ready` at `main@sha1:006b23be`; only layer-05 is red, and it is red for the
single reason below.

## RUN-2: the server cert never covered the runner's Service FQDN (2026-10-17)

Adopting RUN-1 into `layer-05-apps` did exactly what the long-term fix promised — and immediately
exposed a second, latent defect. layer-05 applied the new revision, the HelmRelease upgraded to
`v15`, the Deployment now runs the intended
`--url=https://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/`, and the daemon still exits 1:

    level=error msg="fail to invoke Declare" error="unavailable: tls: failed to verify certificate:
    x509: certificate is valid for athanor.local, *.athanor.local, not
    forgejo-forgejo-http.forgejo.svc.cluster.local"

F2 (`a53d0e6`) pointed the daemon at the in-cluster Service FQDN — the intended design is "Service
directly, not the Gateway" — but the certificate Forgejo presents on `:3000`,
`Certificate/forgejo-server-wildcard` (Secret `forgejo-server-tls`), carries only
`dnsNames: [athanor.local, *.athanor.local]`. The Service FQDN is not under `athanor.local`, so
verification could never pass. It stayed invisible because the component was never converged:
nothing ever dialed that URL, so nothing ever failed it.

The history, for the record: `32f1dad` ("add hostAliases ... to resolve DNS issue") mapped
`forgejo.athanor.local` to the ClusterIP; `a78dd58` (2026-10-09, after the CoreDNS stub domain)
removed those hostAliases and the URL moved to the Service name — the moment the mismatch was born.

Why layer-05 is red, and why it is the only red signal: helm's upgrade waits for the Deployment,
the pod never becomes Ready, so the release is recorded `v15/failed` with `Stalled: True /
RetriesExceeded`, and the layer health check reports
`health check failed ... [HelmRelease/forgejo-runner/forgejo-runner-hr status: 'Failed']`. There is
no cascade — layer-05 is the last layer — so this is a truthful signal rather than a broken
platform.

The fix — `92bba58`, landed as #50 (`6c294be`, branch `fix/forgejo-runner-adoption`):

- `dnsNames` gains `forgejo-forgejo-http.forgejo.svc.cluster.local`, so the URL git already declares
  verifies against the internal CA the runner already trusts through its mounted trust bundle.
- A `dnsNames` entry is a list value in the overlay's env-identity category, so per
  `docs/conventions/kustomize-overlays.md` §3/§6.2 the whole document moves to
  `apps/forgejo/production/security/` (the Cilium pattern), with its labels declared inline: no
  base label transformer reaches an overlay document, and §3 documents that residual drift risk.
- Rejected alternatives: restoring the `32f1dad` hostAliases (pins a ClusterIP that has already
  moved once, `10.43.174.174` → `10.43.122.247`); routing the daemon through the `:9443` lane
  (widens the CNP to `world:9443` and puts the Gateway back into the daemon's path).

Render-verified label-neutral: `kustomize build apps/forgejo/production` differs from the previous
output by exactly the added `dnsNames` line, so the live object keeps every label it has today.
Checks: `scripts/validate-kustomize.sh` → `PASS: 133 | FAIL: 8` (the identical pre-existing 8, all
under `infrastructure/`); `check-label-taxonomy.sh` → PASS (34 keys, 23 namespaces);
`check-namespaces.sh` → PASS (23 namespaces).

Operational sequence after this lands (none of it is safe before):

1. `flux reconcile source git flux-system`, then `flux reconcile kustomization flux-system
   --with-source` — the `forgejo-receiver` webhook does not fire on merges.
2. cert-manager reissues `forgejo-server-tls` (spec change); `secretTemplate` opts that Secret into
   Stakater Reloader, which rolls the Forgejo Deployment automatically. Forgejo serves the new cert
   after that roll — brief Forgejo downtime, the git remote included.
3. The runner's next restart (backoff up to 5m) should register instead of exiting. Registration
   tokens are single-use: a `401` at this point means the OpenBao-held token is stale, a separate
   fix.
4. The failed release is terminal (`RetriesExceeded`), so values alone will not clear it: run
   `flux reconcile helmrelease forgejo-runner-hr -n forgejo-runner --reset --force`. With the pod
   Ready the upgrade succeeds and `layer-05-apps` returns to `Ready`.
5. Re-run acceptance criteria 1–3 above and check RUN-1 off.

Verification, observed live 2026-10-18 after #50 landed on `main` (`6c294be`). This supersedes the
`#48` observation in RUN-1's table above; the runner track is closed.

| # | Criterion | State |
| :-- | :--- | :--- |
| 1 | `layer-05-apps` Ready at the new revision | MET — layers 01→05 all `Ready` at `main@sha1:6c294be` |
| 2 | HR `Ready=True`, Deployment `--url` on the Service | MET — `Ready=True/UpgradeSucceeded`, chart `3.7.3+8c66ed237ffe`; the Deployment's args carry `--url=https://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/` |
| 3 | Pod `Running`, registration in the log | MET — `1/1 Running`; `declared successfully` + `[poller] launched` at `15:32:32Z`, then task polling. The historical `restartCount` is 49, all from the pre-fix crashloop; no new restart after the certificate landed |
| 4 | CNP without the `ingress`/`world` `:443` rule | MET — only `toFQDNs` (ports `3000` + `443`) and the `endpointSelector` remain |
| 5 | `ExternalSecret` `SecretSynced`, `:9443` lane untouched | MET — `Ready=True/SecretSynced`; `:9443` UI `200` and `/v2/` `401` |

Sequence actually executed, in the order above:

1. `flux reconcile source git flux-system` fetched `main@sha1:6c294be`; `flux reconcile
   kustomization flux-system --with-source` applied it.
2. cert-manager reissued `Secret/forgejo-server-tls`: `Certificate/forgejo-server-wildcard`
   `Ready=True`, revision `330`, `notAfter 2026-11-17`. The leaf now presented on the handshake
   carries `DNS:athanor.local, DNS:*.athanor.local,
   DNS:forgejo-forgejo-http.forgejo.svc.cluster.local` (read from the handshake, not the Secret).
   The `secretTemplate` opt-in plus Stakater Reloader rolled the Forgejo Deployment.
3. The runner's next cold start (`15:32:32Z`) registered: the `x509` error is gone.
4. The stale release was cleared with `flux reconcile helmrelease forgejo-runner-hr -n
   forgejo-runner --reset --force` → `Ready=True/UpgradeSucceeded`.
5. `layer-05-apps` returned to `Ready` after an explicit `flux reconcile kustomization
   layer-05-apps`; its `failed early due to stalled resources` message is cached and does not
   clear on its own.

Bootstrap note: this fix could not be validated by CI before landing, because CI was the casualty
(no runner, so no workflow could execute at all). The gate evidence is therefore the local
baseline comparison recorded above, and CI resumed the moment the pod registered — the runner
picked up its first jobs (task 297 onward) at `15:32:32Z`.

## Next step (updated 2026-10-18)

IMMEDIATE (2026-10-17 late): CEC-6 is implemented in-worktree (`fix/gateway-403`) and
blocked only on landing — the change MUST reach `main` to be durable, because both
`TLSRoute`s are Flux-managed and any live-only edit is reverted on the next reconcile.
Landing is the open item: `tea` has **no usable login** in this runtime (`tea login list`
empty; `tea repos ls` → `no available login`), so the PR cannot be opened programmatically
and the `tea`-PR-before-merge convention cannot be honoured mechanically. After landing:
CEC-7 (confirm ingestion + listeners, then re-probe the real `:443` for the `8->2` verdict).

Update (2026-10-18): the landing blocker is GONE. A working `tea` path now exists in this
runtime — a port-forward wrapper that reaches the canonical Forgejo over the in-cluster Service
(the `:443` Gateway outage does not apply) — and it was used to open and merge #50. The wrapper
and its documentation are landing separately under `chore/tea-forgejo-access`, not here.

F1 + F2 are MERGED (#39 `2c54bc3`, #40 `a53d0e6`, #41 `1860332`) and Flux-reconciled; the F2 TLS-passthrough lane is live on `:9443`. The Flux deadlock is CLOSED: #42 `eb8bd89` (readinessProbe `scheme: HTTPS`) landed on `main`, the Forgejo HelmRelease is `Ready=True`, the temporary live-Deployment drift is convergent, `layer-02` is resumed and layers 01→05 are all `Ready` at `cb118fc` (which also carries the Cilium 1.20.3 bump, #43).

Still required for a real verdict on the Gateway: `:9443` end-to-end verification needs a LAN machine (path A) — the node host netns cannot reach Envoy L7 listeners on the VIP by construction. The CEC-ingestion failure above is the blocking unknown: until `internal-gateway` has a listener in Envoy, no LAN probe can succeed.

Node-local access: hostNetwork mode evaluated and rejected (ADR-083, Proposed) — upstream blockers (TCPRoute incompatibility, cilium#45913 passthrough-on-nonstandard-port on 1.19.x, VIP contract break). Adopted standard: node consumes apps via their ClusterIP (verified `curl -sk https://10.43.122.247:3000/` → 200 with SNI). Implementation (hosts entry + optional `9443 → 3000` Service port) is follow-up N1; CNP host-allowance verified working for Forgejo `:3000`.

Other pending (separate tracks, out of scope here): forgejo-runner CrashLoopBackOff — CLOSED
2026-10-18: adoption LANDED (#48) and surfaced RUN-2, whose fix landed as #50 (`6c294be`) and was
verified live (see the verification table above); `layer-05-apps` is `Ready` and the runner is
polling again. Still open on separate tracks: barman `HeadBucket` 400 vs rustfs (T3 S3 track),
crontab install (W2: points at main without script + `NTFY_URL`), stale
`docs/conventions/dns-subdomains.md`.

D1+W1+W2+W3+W4 implemented and committed in-worktree 2026-10-16 (guide + watcher + cron + wrapper, no push).

- 2026-10-17: Worktree documentation landed (in-worktree commits, NOT pushed): `b8668c0` ADR-083 + INDEX (domain row + `050 ↔ 083` related-only chain note; `scripts/check-adr.sh` → 6/6 PASS), `dacb7c4` TIL + `docs/til/README.md` index repair (7 rows added: 6 pre-existing files missing since 2026-07-31 plus the new one; index now 43 rows / 43 files), `db4cfa8` this tracker (G1/C1/L1 + the 1.20.3 refutation section). Publishing needs a new branch: the merged `fix/gateway-403` name must not be reused, so the range is pushed from this worktree without checkout (`git push forgejo fix/gateway-403:refs/heads/docs/...`).

## Standing revert order (execute when upstream fixes ingress-only)

TRIGGER (all must hold): upstream `cilium/cilium#49297` closed by a fix release AND that release running live here (check `kubectl get ocirepository cilium-oci-chart -n flux-system`) AND a `curl -k` probe still green AFTER the revert on a staging pass.

WHAT to revert — remove exactly the hunks tagged `WORKAROUND cilium/cilium#49297`, nothing else:
- `apps/forgejo/base/networking/cnp.yaml` rule 3: drop `- world`, keep `- ingress` + L7 block.
- `infrastructure/.../longhorn/.../cnp.yaml`, `.../rustfs/.../cnp.yaml`: drop `- world`, keep `- ingress`.
- `.../blocky/.../cnp.yaml` + `.../blocky-ui/.../cnp.yaml`: drop `- ingress` (restore world-without-ingress DNS shape).
- `.../cilium/.../cnp.yaml` (hubble rule), `.../flux-operator/.../cnp.yaml` (rule 2b), `apps/headscale/.../cnp.yaml` (rule 1b), `.../openbao/.../cnp.yaml` (parallel rule): delete the whole added rule block; pins and neighboring rules untouched.
- `apps/observability/ntfy/base/networking/cnp.yaml` rule 5 (`a01ff94b`, `ingress+world+host`
  on `:8080`): delete the whole added rule block — that commit added it whole, it was never
  a conversion of a pre-existing rule. ntfy rule 6 (`:8443` lane port) reverts with the
  NTFY-1 lane bullets below, not here.
- F2 → F3 lane (same trigger): the lane is pure L4 now. Delete
  `apps/forgejo/base/networking/route-tcp-ui-registry.yaml` (+ its kustomization line), drop
  the `forgejo-tls` listener from
  `infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml`,
  drop `- host` from CNP rule 3 (the F1 `world`/`ingress` handling above is unchanged), and
  delete `service-tls-passthrough.yaml` (+ line) if nothing else references it. **Do not look
  for the F2 shapes** — both `TLSRoute`s and the `TLS`/`Passthrough` listener were removed by
  F3 (`f31f3e44`); this bullet used to order their deletion. Then delete
  `security/certificate-forgejo-tls.yaml` (+ line), restore `PROTOCOL: "http"` + `ROOT_URL`
  without `:9443` + drop `CERT_FILE`/`KEY_FILE`/`extraVolumes`/`extraContainerVolumeMounts`,
  restore CNP rule-3 L7 `http: [{}]` block + comment, restore the runner's in-cluster URL and
  job image labels, and remove the guide's `:9443` sections (keep F1 rows until their own
  revert proves green).
- NTFY-1 lane (same trigger): delete `apps/observability/ntfy/base/networking/route-tcp-ui.yaml`
  (+ its `networking/kustomization.yaml` line), drop the `ntfy-tls` listener from
  `.../gateways/internal/gateway-internal.yaml`, delete CNP rule 6 (`:8443` — the whole
  added block), delete `apps/observability/ntfy/production/security/certificate-ntfy-tls.yaml`
  (+ the production kustomization line), and restore `server.yaml` (`listen-http: ":8080"`
  only, `base-url` without `:9444`, drop `listen-https`/`key-file`/`cert-file`) +
  `helm-release.yaml` (drop the `https: 8443` service port and the `server-tls` mount).
  ntfy rule 5 (`:8080`, `a01ff94b`) reverts with the F1 rows above. `:443` stays the only
  lane afterwards (still 403 until the upstream fix — same caveat as Forgejo).
- CCNP-9443 (same trigger, but it is dead config TODAY — see task CCNP-9443): the
  `world → reserved:ingress :9443` hunk in
  `infrastructure/.../cilium/production/network-policies/ccnp-entity-ingress-gateway-envoy.yaml`
  no longer protects anything, because after F3 nothing enters cilium-envoy on 9443 at all.
  It does not need to be *restored* on revert; it needs to be dropped.
- Verify post-revert: `git diff` shows only removals of those hunks; L1+L2 green; per-host curls green (proves upstream fix holds without the workaround); then commit `revert(gateway): drop #49297 workaround, upstream fixed`.

## Risk re-analysis: headscale/openbao (2026-10-15, against commit e1f4162)

Verified in the diff: both `fromEndpoints: cilium-envoy` pins are byte-identical and intact; the workaround is a PARALLEL rule, never a conversion. What the parallel rule technically concedes on :8080/:8200: any source carrying identity `world` (2) or `ingress` (8) passes L3 with L7 allow-all, where before only Envoy-pod endpoints passed. Practical exposure: pod IPs are not externally routable and the only exercisable path remains the Gateway itself — net-new risk LOW and bounded to 2 ports. Honest degradation: the pins' exclusivity ("ONLY envoy") is relaxed one layer on those ports for as long as the workaround lives, which is exactly why the revert order above exists and why these two files head the revert list. No secrets, vault data, or tailnet keys are exposed by the rule itself; it only admits HTTP to already-public UI/API ports.

## F4 (P0) — scheme flip: :443 green, :9443 lane retired (2026-10-27, branch `fix/gateway-f2-revert`)

Trigger: toPorts removal (`2221987c`, PR #133) proven live — L7 shows
`8->67462 Forwarded`, zero denies; `:443` now 400s with backend body
`Client sent an HTTP request to an HTTPS server` (F2 `PROTOCOL=https` vs
gateway-terminated plaintext). The policy deny is dead; the remaining 400
is app-layer scheme mismatch.

Scope slice A (one behavior: `:443` is the front door again):
- `apps/forgejo/base/helm-release.yaml`: `PROTOCOL: http`, drop
  `CERT_FILE`/`KEY_FILE` + `extraVolumes`/`extraContainerVolumeMounts` +
  F2 comments, `ROOT_URL: https://forgejo.athanor.local/`,
  `DEFAULT_ACTIONS_URL` same (no port), readinessProbe drops `scheme: HTTPS`.
- `apps/forgejo/base/networking/cnp.yaml` rule 3: restore L7 `http: [{}]`
  allow-all; `fromEntities` untouched (F1 world handling = slice B).
- Delete `route-tcp-ui-registry.yaml` + `service-tls-passthrough.yaml`
  (+ kustomization lines); refresh stale `# retained: still 403` comments.
- `gateway-internal.yaml`: drop `forgejo-tls` `:9443` listener.
  `ntfy-tls` `:9444` STAYS — separate lane, separate consumer.
- Delete `apps/forgejo/production/security/certificate-forgejo-tls.yaml`
  (+ `production/kustomization.yaml:8`). Only consumers are the volumes
  deleted in this same slice.
- `apps/forgejo-runner/base/helm-release.yaml`: `--url` +
  6 job image labels `:9443` → portless (gateway `:443`).
- `apps/portfolio-site`: image + `externalsecret-registry` → portless.

Out of scope: F1 world-removal (slice B, needs green staging curls AFTER
this slice proves green); docs guide deletion (full revert); `:9444` lane.
Other `:9443` hits (cnpg webhooks, blackbox) are coincident port numbers,
verified unrelated.

Acceptance: `curl -k https://forgejo.athanor.local/` → 200,
`/v2/` → 401; `podman login/push registry.athanor.local` end-to-end;
runner `Running` + registered; one CI job green on portless labels.
Human follow-ups (user shell, NOT this branch): host podman `certs.d`
for portless registry, git remotes `:9443`→plain, OAuth redirect URIs,
webhook URLs carrying `:9443`.

Checks: `kustomize build` per touched base, `validate-kustomize.sh`
no-new-fail, base-integrity before push; push `forgejo` + `tea` PR,
human merges. Work-unit commit on this branch.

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
