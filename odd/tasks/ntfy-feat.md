# ODD: ntfy feat — adopt to production (auth-plane Option A + reconcile to green)

**Route:** dedicated worktree (branch `feat/ntfy`, base = `main` HEAD at launch). Owns ONLY `apps/observability/ntfy/**` (CNP selector syntax stays with the Cilium track), `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml` (secretRef-only), `infrastructure/controllers/core/system/flux-operator/base/security/external-secret-ntfy.yaml` (DELETE under Option A), `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` (URL/auth-only), `mise/tasks/cluster/bao-seed-all` ntfy stanza (remove/scope), ADR-071 acceptance edit + placement clause. Bounded amendment 2026-10-16 (user-authorized): `clusters/athanor/02-controllers-core.yaml` — and later 03/05 alongside their secrets — for the 3-line `spec.decryption` stanza ONLY (verified missing repo-wide: zero `decryption:` in `clusters/`, live `sops-age` Secret unreferenced; without it ciphertext would apply as-is); no other `clusters/` edits. Zero overlap with ESO-diagnosis track, blackbox-lanes branch, gateway-403 watchers/cron.
**Authorized by:** user 2026-10-16 ("dale ... añadilo al ODD"; Option A leaning for ADR-071, SOPS for alerting). Implementation authorized in `feat/ntfy` worktree only; outside it stay read-only except this task file.
**Launch gate:** record `main` HEAD at launch (610aec2 at draft; c6ca646 at readiness review 2026-10-16 — PRs #38 blackbox + #39 gateway merged since; worktree branches from current HEAD, record it at launch); this task file committed single-file before worktree branches (ODD committed-base rule, commit hash in Engram mirror `odd/ntfy-feat/tasks`). L1→L4 green on touched kustomizations before any live apply; L6 never blind. No push/merge without explicit user order.
**TDD:** not applicable (declarative IaC, no unit runner). Verification = `kubectl kustomize`, `kubeconform`, `kubectl apply --dry-run=server` per touched kustomization + post-reconcile probe/scrape/alert proof. No invented RED.
**Delivery strategy:** ~7 work-unit commits (T0 evidence, T1 ADR-071 acceptance, **T1b ADR-085 acceptance + label migration**, **T1c ADR-086 acceptance + alert path fix**, T2a+b flux+receiver auth, T2c+d server users + ESO removal/seed, T3 adopt+verify + close-out). Conventional commits only, no attribution, no push (push/PR = user decision).
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (SOPS sibling precedent ADR-077 §5, VMAlertmanagerConfig auth field in operator CRD, declarative `auth-users/access/tokens` provisioning pattern), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** adopt ntfy = uncomment passthrough + declarative auth (Option A) + phone/owner registration + reconcile to green — NOTHING else. Explicitly OUT: S3/RustFS attachments + CloudNativePG (DECIDED no — see Decided section; worker documents the WHY), ntfy.sh external watcher sink (RATIFIED — see Decided O2), Stalwart SMTP (stays commented), Twilio/push keys, HA, Cilium selector syntax (other track), ESO webhook diagnosis (own track), flux-notifications split (only if T0 finds breakage beyond the missing sink).
**Reference:** ADR-029 (Accepted, SOPS for alerting), ADR-071 (Proposed → accept with A), ADR-032 (Age identities) + INDEX app-secret norm (placement-clause source; 032 text is key-segregation only, the placement norm lives in INDEX + 077→078 precedent — write it precisely), ADR-047 (buckets), `docs/guides/observability-stack.md` (routing table, do NOT redesign), `docs/guides/testing-and-validation.md` L1→L6, `docs/conventions/dns-subdomains.md` (`*.athanor.local`), scratch `/tmp/opencode/ntfy-odd-pendings.md` §§A–J + ADD-ON (not a plan, never implement against it).

## T0 — Fase 0 evidence (read-only, do NOT skip)

1. Reconcile `fix/ntfy` leftovers vs pending: deployment.yaml gone, CNP on :8080, route exists, `backup-s3.yaml` deleted, security kustomization empty — re-prove each, STOP and report if stale.
2. Live (read-only): notification-controller + vmalertmanager error logs (do they fail against the missing sink today?), ESO `ntfy-auth` absence reason (no sync vs missing OpenBao key). Hubble: `observe --verdict DROPPED` on `vmalertmanager → ntfy:8080` (lane-3 peer suspect: CNP allows `vmalert`, live label mismatch vs `vmalertmanager` proven 2026-10-16 — confirm the drop before fixing).
3. Confirm layer-05 gate status (R3 of fix/gateway-403): final green reconcile needs that lane or a directed reconcile — record which.
4. Pod-label reality check before touching any selector (blackbox gotcha class: `b502fa2`): prove live labels, never assume.
5. Commit evidence log (no source edits): `feat(ntfy): record fase-0 evidence`.

## T1 — ADR-071 acceptance (Option A + placement clause; docs-first GATE)

1. Accept ADR-071 with **Option A**: re-affirm ADR-029, migrate pipeline to SOPS; ESO on alerting path deleted/narrowed; `bao-seed-all` ntfy stanza fixed (remove unreferenced seed or scope to genuinely non-alerting keys).
2. Placement clause (mandatory): grant the alerting-plane exception to the app-secret ESO norm for `apps/observability/ntfy/**` (or restrict SOPS to `infrastructure/` + reference — pick one, write it down). FREEZE lifts ONLY on acceptance.
3. Commit: `docs(adr): accept 071 with option A and alerting-plane placement`.

## T1b — ADR-085 acceptance + ntfy label migration (fixes silent selector failures)

**Mechanism corrected 2026-10-18 (pre-execution, user-authorized — original text below replaced):**
the drafted mechanism `controllers.ntfy.extraSelectorLabels` **does not exist on app-template
3.7.3**. Rendering the ntfy values with it fails schema validation
(`controllers.ntfy: Additional property extraSelectorLabels is not allowed`; `controllers.*`
is `additionalProperties: false` → `InstallFailed`), and on 3.7.3 no template consumes it at
controller level (only `classes/_service.tpl` + `classes/_networkpolicy.tpl`, both
object-level) → it would also be a **silent no-op**. The key lands in **5.3.0**. USER
DECISION 2026-10-18 (verbatim, see Log): T1b now on 3.7.3 with the equivalent knob; the chart
upgrade becomes its own feature.

*Original drafted text (superseded):* "add `extraSelectorLabels` to `controllers.ntfy`:
`app.kubernetes.io/name: "ntfy"`".

1. **Accept ADR-085** (Proposed → Accepted) with a pre-acceptance **Mechanism Revision** +
   atomic INDEX.md update; `check-adr.sh` PASS.
2. **ntfy HelmRelease**: `global.nameOverride: ntfy` — the 3.7.3 branch of the ADR mechanism.
   Renders `app.kubernetes.io/name: ntfy` on pod labels, Deployment selector + pod template,
   Service labels and Service selector; resource names unchanged (`fullnameOverride` pins them).
3. **ntfy CNP**: `endpointSelector.matchLabels.app.kubernetes.io/name` already `ntfy` —
   confirmed, not touched.
4. **Peer selectors**: scrapes/probes already select `ntfy` (`scrape-service.yaml`,
   `probe.yaml`) — confirmed by render; matching is proved live in T3.
5. Commit: `feat(ntfy): accept ADR-085 and migrate workload identity to app name`.

## T1c — ADR-086 implementation: ntfy alert path fix (notification-controller SA tier)

**Governed by ADR-086 (Proposed → Accepted in this worktree)**. The ntfy CNP is missing the Tier 1 ingress lane for Flux notification-controller (SA=`notification-controller` in `flux-system`). Hubble proves 6 DROPPED → alert path dead.

1. **Accept ADR-086** in this worktree: flip status to `Accepted` in `docs/adr/086-cilium-peer-selection-platform-actors.md` + atomic INDEX.md update; `check-adr.sh` PASS.
2. **ntfy CNP** (`apps/observability/ntfy/base/networking/cnp.yaml`): add new ingress lane **before lane 1** (Cilium Gateway):
   ```yaml
   # 0. Alert delivery from Flux notification-controller (platform actor, Tier 1 SA)
   - fromEndpoints:
       - matchLabels:
           io.cilium.k8s.policy.serviceaccount: "notification-controller"
           k8s:io.kubernetes.pod.namespace: "flux-system"
     toPorts:
       - ports:
           - port: "8080"
             protocol: TCP
   ```
3. **Forgejo CNP** (`apps/forgejo/base/networking/cnp.yaml:12-19`): upgrade Flux provider lane from Tier 2 (ns-only) to Tier 1 (SA + ns). Add `io.cilium.k8s.policy.serviceaccount: "notification-controller"` to the existing `fromEndpoints`.
4. **Live verification** (per policy change):
   - `cilium-dbg endpoint get <ntfy-endpoint-id>` — realized ingress includes notification-controller identity
   - `hubble observe -n ntfy --verdict DROPPED --duration 60s` — **zero DROPPED** for notification-controller → ntfy:8080
   - `hubble observe -n ntfy --verdict FORWARDED --duration 60s` — required flows FORWARDED
   - Scrape/probe targets: `health=up` (no regression)
5. Commit: `feat(ntfy): accept ADR-086 and fix alert path with notification-controller SA tier`.

**Execution note 2026-10-18 (after the live run).** Steps 1, 2 and 5 landed as written and the
ntfy side is live-verified. Step 3 is committed in-branch as written, but its **live
activation is deferred to the merge**: the forgejo CNP is Flux-managed by `layer-05-apps`
(15m interval), so a hand `kubectl apply` would only create drift that Flux reverts — there is
no durable way to observe the narrowing live before the branch merges. The premise was proven
instead from the forgejo endpoint's own policy map (every `flux-system` pod identity held
**0 bytes / 0 packets** on 3000 and 2222 under the old ns-wide lane while `reserved:host`
carried 13.7 MB) and from the live GitRepository URL
(`ssh://git@forgejo.athanor.local:2222/…`, i.e. through the Gateway, covered by lanes 4/4b).
Step 4's Hubble gates were run against the ntfy path (see Log).

## T2 — SOPS migration (no new Age identity; existing workstation + flux-operator recipients)

1. **T2a flux:** new SOPS-encrypted Secret `ntfy-auth` in `flux-system` (headers/basic-auth per Provider need, verified in-worktree); DELETE `external-secret-ntfy.yaml`. Provider `secretRef` already uncommented — verify, don't duplicate. Direct POST, NO bridge (rejected 2026-10-16: generic-Provider JSON is natively accepted as message body, formatting already lives in receiver URLs + error/info Alert split; a bridge would add an incident-path component against the ADR-029 simplicity driver, supplied as 1–8-star personal repos). Proxy-trap constraint: Provider address stays the ClusterIP svc — never the gateway route (no identity-proxy deployed today, only a future-authelia comment in forgejo; app-layer deny fails LOUD with 401/403, prove it in T0 logs).
2. **T2b receivers:** auth on all 3 webhook receivers in `alerts-manager-ntfy.yaml` (anonymous POSTs vs `deny-all`+`require-login` server never agree) + SOPS Secret in `victoriametrics`; exact CRD field verified against operator schema in-worktree — header (`Authorization: Bearer tk_…`, verbatim token, never base64url) preferred; upstream `?auth=` base64-Basic query param exists as fallback for header-less consumers (verified docs.ntfy.sh/publish 2026-10-16).
3. **T2c server users (GAP MAYOR H.8):** declarative provisioning via `auth-users` / `auth-access` / `auth-tokens` keys in `server.yaml` (upstream-supported, synced on startup — removals delete; verified docs.ntfy.sh/config 2026-10-16), NOT a CLI init Job. Bcrypt hashes + `tk_` tokens arrive via SOPS-encrypted values/env (`NTFY_AUTH_USERS` etc.); deny-all stays, anonymous window never hardcoded.
4. **T2d seed hygiene:** remove/scope the orphan ntfy seed in `bao-seed-all`; flip the `security/kustomization.yaml` comment (ExternalSecret → SOPS).
5. Commits: `feat(ntfy): migrate flux provider auth to SOPS`, `feat(ntfy): authenticate receivers and provision server users`.

## T3 — Adopt + verify + close-out

1. Uncomment `observability/ntfy/production/` passthrough in `apps/kustomization.yaml`; rename route + `base-url` to `ntfy.athanor.local` (I) — single internal hostname ONLY (verified `route-http.yaml`: Gateway API + Envoy on `internal-gateway`, no nginx in path so no `proxy-body-size` annotation applies, no external reverse proxy so no dual-hostname TLS-passthrough).
2. CNP peer fix (authorized 2026-10-16, live-proven label mismatch): lane 3 peer
   `vmalert` → `vmalertmanager` (the actual webhook POSTer); remove redundant
   lane 2 (vmagent, CCNP-covered) ONLY after live-proof (targets UP + zero
   Hubble DROPPED). Re-verify peers against live pod labels, never the chart.
2. L1→L4 on all touched kustomizations; directed reconcile (layer-05 gate per T0).
3. Post-reconcile proof: blackbox probe green, scrape green, forced alerts on all 4 topics (`athanor-critical/system/services`, `flux-alerts`) + `send_resolved`.
4. Close-out: phone-side topic registration + owners table (missing per G — NO phone numbers anywhere: ntfy authenticates app subscriptions with user/token, never MSISDN; credentials reach the device out-of-band at T3 time, strictly after T2c; owner = aner per ns labels); phone matrix (worker documents WHY each): native ntfy app MANDATORY (Tailscale app is L3 only — renders nothing); Android → F-Droid flavor (no Firebase, instant delivery always-on; Play adds Google dependency for zero benefit — self-hosted never uses FCM, server has no `firebase-key-file`); iPhone → App Store app (only option); transport = headscale tailnet, prove phone→`https://ntfy.athanor.local` over tailnet (internal name, no public path); subscribe all 5 topics (4 self-hosted + ntfy.sh cron) with T2c creds; Android channels ≥4 pop-over, p5 urgent gets DND-override; proof = forced alerts received with screen off (doze), proving the instant path; pin image digest for `v0.34.0` (recommended per H.10); workload doc answers the 4 cron×ntfy questions (§D).
5. Commit: `feat(ntfy): adopt to production with verified delivery`.
6. Author `base/README.md` (NEW file — none exists today; shape precedent
   `linkding/base/README.md`, anti-pattern `atuin/README.md` empty placeholder).
   Contract style per watcher-scripts: each section answers its question with
   file:line/live evidence or the doc doesn't merge — Topology (2 lanes +
   1 sink + 2 planes) / Auth-plane + WHY SOPS (ADR-029/071-A, zero ESO,
   placement) / Storage strategy + WHY (3 stores, no S3/PG, limits, reopen
   trigger) / CNP lanes (peers incl. `vmalertmanager` fix, lane-2 removal) /
   Flux lane (direct POST, no bridge, svc-only + proxy-trap constraint) /
   Phone matrix (flavor, tailnet, 5 topics, doze proof) / Cron×ntfy §D answers /
   Topics+owners registry / Authelia follow-up trigger (below).

## T3 status (2026-10-18)

- T3.1 adoption + `.local` rename: **DONE** (`414af1b`), live.
- T3.2 CNP peers: **DONE** (`78d022e`), live-proven (ns pin + lane-2 removal).
- T3.3 verification: **DONE** — Flux topic + probe + scrape + all 3 VM topics
  + `send_resolved` proven live. Two additional live-only defects were found
  and fixed inside this feature: the missing vmalertmanager **egress** lane
  (user-authorized to edit outside the original scope, `075387d`) and the
  receiver auth that had never been applied to the cluster (a stale Flux
  object, not a CRD-shape error).
- Risk: item 2 (security) — the ntfy and victoriametrics CiliumNetworkPolicies
  changed peers/egress; verified live before and after each change.
- T3.4 phone registration + doze proof: **PENDING** (human step).
- T3.5 commit: done in three work-unit commits (`5e83b80`, `414af1b`, `78d022e`)
  instead of one "verified delivery" commit, because delivery is not yet
  verified end-to-end.
- T3.6 README: **DONE** (`414af1b`).
- Assess: **high** (`rdd: off`); independent verifier refused by the admission
  gate → checks run inline (recorded in the Log).

## Acceptance criteria

- ADR-071 Accepted with A + placement clause; FREEZE formally lifted in the record.
- Zero ESO objects on the alerting path; zero anonymous posts against `deny-all`; orphan seed gone.
- `kubectl kustomize` + `kubeconform` + server dry-run clean on every touched kustomization.
- Post-reconcile: probe green, scrape green, forced alert delivered on each of the 4 topics < 2 poll/route intervals, resolved notifications received.
- CNP peers match LIVE pod labels (`vmalertmanager`, not `vmalert`); Hubble shows zero DROPPED on the alert path.
- State paths writable as the non-root runtime user (100:100 via `fsGroup`, NOT root+`cap_drop` — the documented SQLite-permission failure mode does not apply); `user.db`/`cache.db` created on first start, owned correctly.
- Diff owns ONLY the Route paths; no SMTP/Twilio/push/HA changes; ADD-ON pollers NOT built (gated on this proof).

## Decided (human-closed, worker executes as specified)

- Q1 StorageClass: KEEP `local-path-retain` — DECIDED by user 2026-10-16
  (verify-driven, conditions below). WHY: the data profile decides, not the
  tool — `user.db` is reconstructible (declarative auth) and `cache.db` is
  12h-churn ephemeral, so NOTHING on this PVC needs snapshots, expansion, or
  quotas; local-path costs one cluster-wide provisioner pod vs Longhorn's
  per-volume controller+engine on a constrained single node, and node-tie is
  moot on one node. Siblings differ HONESTLY: linkding/forgejo hold CANONICAL
  irreplaceable data (library, repos) where snapshots/expansion pay off —
  different Q2b answer, different class, no contradiction. Hard limits of the
  class (upstream README: capacity request IGNORED, no expansion, no snapshots;
  k8s docs: hostPath usage isn't counted as ephemeral storage — monitor disk
  yourself): growth is bounded BY CONSTRUCTION (attachments OFF, 4k message
  limit, 12h prune), so no guardrail is exercised. Strike any "resize PVC"
  talk — meaningless on this provisioner; if size ever matters, the move is
  class migration, not resize. Revisit ONLY on: attachments enabled, canonical
  data lands here, or multi-node future.

- O1 Attachments + database backend: NO S3, NO CloudNativePG — DECIDED by user
  2026-10-16. Storage strategy is SQLite-on-PVC, attachments stay DISABLED.
  WHY (worker: this reasoning MUST ship verbatim-distilled in the workload doc's
  explicit "Storage strategy" section, not just as config):
  (a) ntfy runs THREE separate stores — message cache (`cache-file`), auth DB
  (`auth-file`), attachment blobs (`attachment-cache-dir`) — and S3 covers ONLY
  blobs: it backs up NOTHING (`user.db`/`cache.db` stay on PVC either way), so
  "S3 backup" is a category error. Single-node RustFS = same disk = zero
  resilience gain, only organization; attachments are disabled AND unused (the
  pipeline is text-only POSTs, see PUT inventory below); upstream 5G defaults
  don't fit the 2Gi PVC; RustFS scope itself is still open.
  (b) `database-url` (PostgreSQL) would replace ALL SQLite stores with a whole
  database dependency — pool tuning, credentials, HA posture, another stateful
  system — for a single-node alert broker whose DBs are tiny and already
  persistent. Upstream default is SQLite; cost without benefit here.
  Strategy: SQLite `cache.db` (12h) + `user.db` on the dedicated 2Gi
  `local-path-retain` PVC (single chart mechanism, verified); message limit 4k;
  attachments OFF with a reason comment (never placeholder creds); external-URL
  attachments keep working without upload storage. Reopen ONLY on a real
  file-PUT use case. Canonical trigger (agreed 2026-10-16): camera/automation
  snapshots (Frigate-style `curl -T snapshot.jpg`), NOT cluster alerts — VMAlert
  and Flux payloads are text by nature and stay text; Grafana image snapshots
  are rare in practice (links, not uploads). Pre-agreed shape on reopen: local
  `attachment-cache-dir` FIRST with explicit limits (15M/file default is sane,
  total sized to fit the PVC), S3 only on proven volume pressure; clips/video
  go by external URL (no expiry/size limits apply there), never as uploads.
  Rationale (confirmed 2026-10-16): think ntfy PUT = camera/security files, NOT
  a generic user feature — file upload is the generic mechanism, but cameras are
  its canonical homelab source (scripts sending files exist, but they are the
  exception). Pending: `frigate+ntfy` integration track, BLOCKED until security
  cameras exist; when born it reuses this shape (local-first, URL for clips)
  and MUST NOT reopen the S3 question without volume evidence.
- O2 External watcher sink (ntfy.sh): RATIFIED, no consolidation — DECIDED by
  user 2026-10-16. Cost stated plainly: the fallback runs on infra outside the
  LAN (single third-party droplet, payloads plaintext-at-rest for hours,
  obscurity-not-crypto topics). Optimal anyway: it is the ONLY
  cluster-independent path available (no second site, no SMS modem, Twilio
  OUT); consolidation would silence exactly the watcher that reports cluster
  death. Complementary coverage, not ranking: ntfy.sh covers cluster-dead;
  self-hosted covers home-internet-dead (phone on LAN wifi). NO new ADR — the
  convention owns this standard explicitly (`watcher-scripts.md:55`: "no
  contested architectural decision here — just a quality bar"); ADR-071
  routing untouched (different server, zero new self-hosted topics). Future
  upgrade parked, NOT planned: dual-post on the most critical watcher only, on
  proven need — double noise for a marginal scenario today. Worker: phone
  subscribes BOTH planes (T3.4); workload doc justifies the sink per cron line
  (§D rule).
  PUT inventory (evidence: receivers POST JSON text, Flux Provider POSTs events,
  probes/scrapes/watchers are GET/POST-text; docs.ntfy.sh/publish+config):
  ntfy PUT = file upload (binary body and/or Filename header → stored blob +
  attachment metadata) or >4KB/non-UTF8 auto-convert; small-text PUT/POST =
  plain message (cache only, no blob). No current producer PUTs anything.
- Worker instructions (execute in feat/ntfy worktree, NOT on main): keep the
  `attachment-cache-dir` block commented WITH the why (no `<ACCESS_KEY>`
  placeholders ever — ConfigMap would leak shape); add the "Storage strategy
  & WHY" section to the workload doc answering which 3 stores, why
  SQLite-on-PVC, why not S3, why not PG, the limits, and what reopens it;
  acceptance: a reader who never saw the repo reconstructs the strategy from
  that doc alone.
- Authelia follow-up trigger (recorded 2026-10-16, NOT planned work): IF an
  identity-aware proxy ever fronts ntfy, the ntfy Gateway route MUST bypass it
  — worse than the POST trap, the native phone app cannot complete SSO login
  flows (user/token/basic only) and would die silently; re-prove phone + keep
  Provider on ClusterIP svc regardless.
- O2 ntfy.sh external topic URL — CLOSED 2026-10-16 (RATIFIED two-plane split, no ADR: convention-owned).
- O3 layer-05 as verification gate (recorded in T0; no green promise without it).
- O4 External Forge ADD-ON: stays parked until T3 delivery proof exists (sequencing gate HARD).

## Progress

- 2026-10-16: doc drafted + committed single-file on main (hash in Engram mirror). Rationalized so far: A/B → A-leaning (user), pipeline verified-not-redesigned (E), routing documented (G), DNS rename queued (I). Next: O2/O3.
- 2026-10-16: storage research (docs.ntfy.sh/config + deployment cases) folded into
  O1: S3 = attachments-only, never a user.db/cache.db backup; declarative
  `auth-users/access/tokens` replaced the CLI-Job plan (T2c, commit e4c1c03);
  helm persistence verified single-mechanism (`existingClaim: ntfy-data-pvc`
  mounted at both `/var/lib/ntfy` + `/var/cache/ntfy`, nothing else references
  the claim); PUT inventory recorded in O1. O1 still human-open.
- 2026-10-16: O1 CLOSED by user (NO S3, NO CloudNativePG): storage strategy
  + WHY + worker instructions written into the doc (Decided section); manifests
  untouched on main — worker executes in feat/ntfy worktree. O2/O3 still open.
- 2026-10-16: future photo/video use case named as the canonical O1-reopen
  trigger (camera snapshots, not cluster alerts) with pre-agreed local-first
  shape; clips via external URL. Doc-only, no manifests.
- 2026-10-16: PUT rationale confirmed (PUT = camera files, not generic user
  feature); `frigate+ntfy` parked as pending until cameras exist.
- 2026-10-16: O2 CLOSED (RATIFIED external watcher sink, trade-offs recorded,
  no ADR per convention ownership).
- 2026-10-16: phone matrix verified (docs.ntfy.sh/subscribe/phone + headscale
  live): native app mandatory, F-Droid recommended, tailnet transport with
  doze-proof requirement; folded into T3.4 worker instructions.
- 2026-10-16: Q1 CLOSED (KEEP `local-path-retain`, conditions recorded below);
  Q2 lane-3 peer fix authorized → T0 Hubble-confirm + T3 fix + acceptance.
- 2026-10-16: T0 fase-0 evidence (read-only, worktree base `a1646e3` = main HEAD
  at launch, branch `feat/ntfy`, tree clean). Leftovers re-proven: no
  `deployment.yaml`, no `backup-s3.yaml`; CNP 3 lanes on :8080
  (`cnp.yaml:12-38`); route exists (`base/networking/route-http.yaml`);
  ntfy-app `security/kustomization.yaml:6` empty (`resources: []`).
  Live: notification-controller failing LOUD on the missing sink
  (`failed to get secret 'flux-system/ntfy-auth'`, alert `flux-info-alerts`
  → provider `ntfy`, all layers); `vmalertmanager` logs clean (no receivers
  yet); ESO `ntfy-auth` absent cluster-wide = no-sync (live `flux-system`
  holds zero ExternalSecrets though Git lists 3 — plus Git object is stale:
  `remoteRef.key secret/data/k8s/ntfy` + property `auth_header` vs
  `bao-seed-all:116-120` seeding `…/ntfy/ntfy:admin_password`); pod labels
  live-proven (`vmalertmanager` vs `vmalert` — lane-3 mismatch confirmed at
  label level, Hubble drop proof deferred to post-deploy: 25s observe = zero
  DROPPED, zero flows, ntfy not deployed yet); layer-05-apps Ready+Healthy
  @ `main@90bb4229` (final green reconcile goes through this lane).
  Scouts: SOPS precedent (no SOPS manifests/`.sops.yaml` repo-wide — T2a
  creates the first + creation-rules; true alerting record is ADR-029, 077 §5
  is headplane cookie) + receiver-auth schema (receivers live with zero auth
  fields; Provider live with `secretRef: ntfy-auth`; webhook auth must ride
  inside opaque `http_config`; chart `app-template 3.7.3`, ntfy `v0.34.0`,
  operator stack `0.86.0`). No staleness → no STOP. FREEZE holds until T1.
- 2026-10-16: T1 ADR-071 ACCEPTED with Option A + placement clause (FREEZE
  lifted). Placement: alerting-plane exception to the app-secret ESO norm
  (ADR-078) covers `apps/observability/ntfy/**` (SOPS auth provisioning is
  app-shaped, lives with the workload); `infrastructure/` SOPS needs no
  exception (bootstrap-plane per ADR-032). As-built corrections recorded
  (Provider live w/ `secretRef`, fails LOUD on missing Secret — not
  anonymous; ntfy-app security kustomization empty; no `.sops.yaml`
  repo-wide). Disposition: DELETE `external-secret-ntfy.yaml`, REMOVE
  `bao-seed-all` ntfy stanza outright.
- 2026-10-18: T1b ADR-085 authored as Proposed (decision: `extraSelectorLabels`
  override to semantic app name; rejects release-name hardcode + spec.releaseName
  rename). ADR-085 + INDEX.md atomic update; `check-adr.sh` PASS. Task added to
  ODD plan as T1b. Worker will: accept ADR-085 (flip to Accepted), add
  `extraSelectorLabels` to ntfy HelmRelease, verify CNP/scrapes/probes match.
- 2026-10-18: **T1b MECHANISM BLOCKED, then corrected** (found before any write).
  USER (verbatim): "entonces para, ADR 085 y su standardization SI funcionan en una
  vesiron posterior? y entonces, para que funcione, deberiamos migrar y update
  app-template chart? o leí mal? si es así, me gustaria hacer esa migracion!" →
  USER DECISION (verbatim): "T1b ahora, upgrade aparte".
  Finding (evidence, chart 3.7.3 tarball + registry): `controllers.<name>.extraSelectorLabels`
  does NOT exist at the pinned version — helm render rejects it
  (`controllers.ntfy: Additional property extraSelectorLabels is not allowed`;
  `controllers.*` is `additionalProperties: false` → `InstallFailed`, same class as the
  earlier `image.digest` failure) — and even if tolerated it would be a **silent no-op**:
  on 3.7.3 only `classes/_service.tpl` + `classes/_networkpolicy.tpl` read the key, both
  object-level. Version gate verified tag by tag against the GHCR registry: absent on
  3.7.3/4.0.0/4.6.2/5.0.0/5.0.1/5.1.0/5.2.0/5.2.1, present from **5.3.0**. Root cause of
  the ADR error: it cited the docs, which document the v5 line. The 3.7.3 equivalent is
  `global.nameOverride`, the same knob app-template itself defaults to `.Release.Name`
  in `templates/common.yaml`; 5.3.0 keeps that default, so the choice does not decay.
  Measured cost of the upgrade it was going to ride on (deferred to its own feature):
  OCIRepository URL must move (`ghcr.io/bjw-s/helm` publishes no 4.x/5.x; they live at
  `ghcr.io/bjw-s-labs/helm`), 5 of 6 workloads render clean while `keda` fails schema on
  legacy top-level service shapes, `app.kubernetes.io/component` →
  `app.kubernetes.io/controller` renames the selector key, a per-workload ServiceAccount
  is now generated, and every workload Deployment selector changes (immutable → all 6
  recreated, blocky = cluster DNS).
- 2026-10-18: **T1b EXECUTED** (`feat(ntfy): accept ADR-085 and migrate workload identity
  to app name`). ADR-085 accepted with the pre-acceptance Mechanism Revision above; INDEX
  row flipped atomically. ntfy carries `global.nameOverride: ntfy`; render proves
  `app.kubernetes.io/name: ntfy` on pod labels, Deployment selector + pod template, Service
  labels and Service selector, with resource names unchanged. CNP `endpointSelector`
  confirmed already `ntfy` and left untouched; peers (`VMServiceScrape`, `VMProbe`) already
  select `ntfy`. ADR correction also recorded: `Deployment.spec.selector` is **immutable**
  (proven against the live cluster with `kubectl -n ntfy patch deploy ntfy
  --dry-run=server`: `spec.selector: Invalid value: ...: field is immutable`), so the ADR's
  original "single reconciliation, no downtime" claim was wrong — the rollout recreates the
  Deployment (user accepted the short ntfy outage when choosing "T1b ahora").
  Checks: `check-adr.sh` PASS 6/6 (85 files); L2 `validate-kustomize.sh
  apps/observability/ntfy` PASS 7/7; L3 kubeconform sole failure is the pre-existing
  documented sops-envelope artifact on `Secret/ntfy-server-auth` (T2c, unchanged here);
  L4 `--dry-run=server` clean for Namespace/ConfigMap/PVC/CNP/HTTPRoute/HelmRelease/
  VMProbe/VMRule/VMServiceScrape (Secret skipped by policy). Commit `338f3f7`.
- 2026-10-18: **T1b LIVE ROLLOUT + selector proof (T1b step 4 closed).** The Deployment was
  recreated first (immutable selector), then the HelmRelease and CNP were applied live and
  reconciled. Evidence: pod `ntfy-7987969f79-dxwf8` carries `app.kubernetes.io/name=ntfy`
  (instance still `ntfy-ntfy`); Deployment and Service `spec.selector` both `ntfy`; Service
  has an endpoint; Helm release revision **v4** `Ready=True/UpgradeSucceeded` (`v1..v4`);
  `/v1/health` = `{"healthy":true,"role":"active"}`. The Cilium endpoint (id 366) identity
  labels now include `k8s:app.kubernetes.io/name=ntfy`, so the CNP `endpointSelector`
  resolved: `allowed-ingress-identities` = `[1 reserved:host, blackbox-exporter, vmagent]`.
  Peers that were inert now match: **vmagent scrape target `job=ntfy` UP** and
  **blackbox probe target `job=blackbox-ntfy` (`http://ntfy.ntfy.svc:8080/`) UP**, both read
  from vmagent's live `/api/v1/targets`. `VMServiceScrape`/`VMProbe`/`VMRule` all
  `Applied=True / updateStatus=operational`.
- 2026-10-18: **T3.2 BLOCKER OPEN — the Flux alert path is denied.** Live objects:
  `Provider ntfy` (generic, `http://ntfy.ntfy.svc.cluster.local:8080/flux-alerts`) plus
  `Alert flux-error-alerts` (5 event sources) and `Alert flux-info-alerts` (2) reference it,
  and `flux-ntfy-alerts.yaml` is the authorized scope file that declares them. Hubble shows
  `flux-system/notification-controller -> ntfy:8080` **DROPPED** (6 in the last 200 flows
  into the pod; 8+4 in earlier windows), while only `vmagent` is FORWARDED. So the feature's
  own Flux→ntfy delivery is broken by the CNP. Resolution is NOT a one-liner:
  notification-controller's Cilium identity (id 75039) carries
  `app.kubernetes.io/component=notification-controller` and **no `app.kubernetes.io/name`**,
  and `labels-taxonomy.md` marks `app.kubernetes.io/component` as
  metadata-only-WITH-VIOLATIONS ("do not extend", line 57), with the authoring rule at
  line 137 — *"New selector? It may read `enforced-policy` keys only. Anything else is a
  taxonomy change first."* Precise options and the decision are pending with the user:
  (a) a Cilium-native SA-scoped lane
  `io.cilium.k8s.policy.serviceaccount: notification-controller` + namespace `flux-system`
  (precedent: `local-path/cnp.yaml:17`), (b) first give the Flux controllers an
  `app.kubernetes.io/name` in the flux-operator track and then use the taxonomy's primary
  key, (c) leave the Flux→ntfy topic unwired and record the gap.
  Also still unproven in T3.3: the `vmalertmanager` peer lane exists in the CNP but identity
  66318 did not appear in the endpoint's allowed list — the alert-delivery proof is pending.
- 2026-10-18: **T1c EXECUTED — the Flux alert path is REOPENED (T3.2 blocker resolved).**
  Commit `877a2b6`.
  ADR-086 (authored on the rationalizer track: blesses `io.cilium.k8s.policy.serviceaccount`
  as the Tier 1 peer key for platform actors without `app.kubernetes.io/name`, defines the
  4-tier hierarchy and a 5-call-site convergence mandate) is Accepted here, with a
  `Last Reviewed` note recording that convergence is applied to **forgejo + ntfy** while
  **headscale, longhorn and the ADR-061 worked example remain open** (out of this worktree's
  authorized scope; they belong to the follow-up track).
  Implementation: ntfy CNP gained lane **0** (Tier 1, `SA=notification-controller` +
  `ns=flux-system` → `8080/TCP`), inserted before lane 1 without renumbering. Forgejo CNP lane
  1 narrowed from the ns-wide Tier 2 match to the same Tier 1 pair (ports unchanged, 3000 +
  2222).
  Pre-flight (before any write): the SA key form is **live-proven in this cluster** — endpoint
  `3097` carries `k8s:io.cilium.k8s.policy.serviceaccount=local-path-provisioner-service-account`
  with a realized policy (`l4`, `policy-enabled`); and the ntfy endpoint map had **zero**
  occurrences of `notification-controller` (clean baseline).
  Post-apply (ntfy, live): the endpoint policy map now programs
  `Allow Ingress gen:io.cilium.k8s.named-ports-1=http-webhook.TCP.9292 8080/TCP` for the
  notification-controller identity — which also proves the SA key resolves in `fromEndpoints`
  (same `EndpointSelector` type as `endpointSelector`). The controller's own log is the
  end-to-end proof: **every dispatch failed before** with
  `postMessage failed: … POST http://ntfy.ntfy.svc.cluster.local:8080/flux-alerts …
  context deadline exceeded` (last failure `19:10:45Z`, covering `layer-01`…`layer-05`
  Kustomizations), and **after the apply there are zero failures** across two forced
  `flux reconcile kustomization layer-05-apps` events (`19:15:33Z` and the re-test at
  `19:16:2xZ`). Hubble: **zero DROPPED** into the ntfy pod in the post-apply window (the 6
  earlier DROPPED are gone), and both scrape/probe targets (`job=ntfy`,
  `job=blackbox-ntfy`) stay `health=up` — no regression.
  Forgejo: committed in-branch, live activation deferred to the merge (Flux-managed object);
  premise proven from the endpoint policy map (all `flux-system` identities 0 bytes / 0 packets
  on 3000 and 2222; `reserved:host` 13.7 MB) plus the live GitRepository URL via the Gateway.
  Checks: `check-adr.sh` PASS 6/6 (86 files, 85 INDEX rows); L2 `validate-kustomize.sh
  apps/observability/ntfy apps/forgejo` PASS 13/13; L3 kubeconform sole failure is the same
  pre-existing sops-envelope artifact on `Secret/ntfy-server-auth` (unchanged, T2c); L4
  `--dry-run=server` clean for the ntfy CNP + both forgejo CNP documents.
  Still OPEN for T3.3 (recorded, not resolved here): `vmalertmanager` has **no entry** in the
  ntfy endpoint policy map despite lane 3 and a live `app.kubernetes.io/name=vmalertmanager`
  endpoint identity (pod `vmalertmanager-vmalertmanager-0`, endpoint id `1065`; `vmalert` is a
  distinct identity id `3725`) and zero attempted traffic — the VM alert-delivery proof
  therefore remains pending, and it is the same class of gap this task just fixed on the Flux
  side. Also observed, pre-existing and not caused by this change: `blackbox-exporter` shows
  intermittent `DROPPED -> :8080` while its probe target stays `up`.
- 2026-10-16: T2a flux SOPS migration committed. New SOPS-encrypted Secret
  `ntfy-auth` (`flux-system`, `headers: Authorization: Bearer tk_…` — format
  verified against notification-controller v1.9.2 source: `headers` key
  passes verbatim via Forwarder `Headers` map) in
  `observability/provider-api/ntfy-auth.yaml` (new file, ciphertext-only in
  git; Bearer staged 0600 in `/tmp/opencode/ntfy-flux-bearer`, reused at T2c,
  shred at T2 close-out — never printed/committed/saved); DELETED
  `security/external-secret-ntfy.yaml` (+kustomization entry); `security/`
  stays out of sync (base `kustomization.yaml:9` still commented — siblings
  `receiver-api`/`external-secret.yaml` parked, out of scope); `spec.decryption
  (sops/sops-age)` wired into `clusters/athanor/02-controllers-core.yaml`
  ONLY (bounded amendment; field verified against vendored
  `kustomization-kustomize-v1` schema + skill SOPS-Decryption ref); Route line
  copied verbatim from `main@19f5ee3`. L1→L4: kustomize build 10/10 PASS;
  kubeconform green except known sops-envelope artifact (`sops:` block trips
  strict on ciphertext — decrypted render validates 1/1 strict-clean, values
  never displayed, temp shredded); dry-run=server clean (Secret
  created-ok, Provider+Alerts configured-ok). Live proof deferred to
  post-reconcile (layer-02 must pick up decryption + Secret; controller logs
  must go quiet).
- 2026-10-16: T2b+T2c+T2d committed as one work-unit
  (`authenticate receivers and provision server users`). T2b: all 3 webhook
  receivers carry `http_config.bearer_token_secret → ntfy-webhook-auth/token`
  (shape verified against vendored
  `vmalertmanagerconfig_v1beta1.json:3909-3932 SecretKeySelector`); new
  SOPS-encrypted Secret in `victoriametrics/base/security/`; `spec.decryption`
  wired into layer-03 (bounded amendment covers 03/05 alongside their
  secrets — no new question). T2c: declarative users/access/tokens via ENV
  (upstream `NTFY_AUTH_*` comma-separated, verified docs.ntfy.sh/config) —
  NOT server.yaml keys, because server.yaml ships as the plaintext
  `ntfy-config` ConfigMap; SOPS-encrypted `ntfy-server-auth` (ns ntfy) holds
  `NTFY_AUTH_USERS` (`aner:<bcrypt>:admin` + token-only `alerting:user`),
  `NTFY_AUTH_ACCESS` (alerting rw on exactly the 4 pipeline topics; aner
  needs none as admin), `NTFY_AUTH_TOKENS` (shared producer Bearer + aner
  phone token); HelmRelease env via secretKeyRef (forgejo precedent).
  Users provisioned on startup, removals delete (upstream sync semantics).
  CORRECTION mid-T2: staged Bearer was 51 chars, upstream enforces
  `tk_`+29 = 32 total — regenerated both tokens at 32, rewrote all three
  payloads fresh, re-encrypted one file per `sops -e -i` invocation (multi-arg
  encrypts the first file ONLY — verified each). T2d: `bao-seed-all:116-123`
  ntfy stanza REMOVED outright (`bash -n` clean, zero ntfy refs left);
  ntfy-app security comment flipped to SOPS (flux-operator security keeps its
  2 ESO siblings — untouched). L1→L4: kustomize 20/20; kubeconform clean
  except known sops-envelope artifact on the 3 ciphertext Secrets (all three
  decrypted renders 1/1 strict-clean, temps shredded); dry-run=server clean
  for flux-system/victoriametrics objects — ntfy-ns objects
  (`ntfy-server-auth`, HelmRelease) correctly refuse pre-adopt (`namespaces
  "ntfy" not found`), server proof deferred to T3 post-reconcile. T3
  watch-items: vmagent scrape + kubelet probes against require-login/deny-all
  (401 risk on `/metrics` and `/` — scrape bearer + probe behavior proved
  live at T3, not assumed); aner password + phone token delivered out-of-band
  at T3 (never printed/committed).
- 2026-10-18: **T3 RESUMED — reconcile found the previous session had applied
  the whole of T3 live but committed/logged nothing.** Working tree carried
  `apps/kustomization.yaml` (passthrough), route + `base-url` =
  `ntfy.athanor.local`, scrape `authorization`, a re-encrypted
  `ntfy-server-auth` with a new `metrics-bearer-token` key, and the CNP peer
  edits; the cluster already reflected all of it (pod Running, CNP live with
  lane 0 + `vmalertmanager`, route `.local`). Reconcile before continuing, per
  the resume rule. Three work-unit commits landed (below). Unrelated and NOT
  committed: the working tree shows `.gentle-ai-default-agent.json` and
  `opencode.json` deleted — neither belongs to this feature's scope and both
  are left untouched pending a human decision.
- 2026-10-18: **T3 as-built fixes were required to make the release run at all**
  (found live, not in any earlier Log entry): (a) the pinned image
  `ghcr.io/0xerr0r/ntfy:v0.34.0` does not exist — corrected to
  `docker.io/binwiederhier/ntfy:v2.31.0`; (b) the image ships `Cmd: null`, so
  `args: ["serve"]` is mandatory or the container prints usage and exits;
  (c) the generated `ntfy-config` ConfigMap landed in `default` for lack of a
  `namespace:` transformer, so the pod CrashLoopBackOff'd on the server.yml
  mount; (d) the scrape needed a bearer because `deny-all`/`require-login`
  (`scrape-service.yaml:20-24` reads the new `metrics-bearer-token`). Commit
  `5e83b80` (a–c), `414af1b` (d + adoption + route + README).
- 2026-10-18: **T3.2 EXECUTED with a root cause the plan did not anticipate.**
  Commit `78d022e`. (1) The `vmalertmanager` lane was inert for a reason beyond
  the earlier `vmalert`→`vmalertmanager` rename: Cilium resolves a bare
  `fromEndpoints` matchLabels set against the **policy's own namespace**, so the
  realized rule compiled to `app…=vmalertmanager` + `pod.namespace=ntfy`.
  Live proof before the fix: the realized ingress rule carried
  `k8s:io.kubernetes.pod.namespace= ntfy`; every vmalertmanager SYN was
  `DENIED` and `wget http://ntfy.ntfy.svc:8080/v1/health` from that pod timed
  out. Fix: pin `k8s:io.kubernetes.pod.namespace=victoriametrics`; the realized
  rule now carries the correct namespace. (2) Lane 2 (`vmagent`) removed as
  dead weight as the plan authorized: `ccnp-metrics-target-ingress` already
  admits `vmagent` + `prometheus-blackbox-exporter` into every metrics target,
  and lane 2's own missing namespace pin made it match nothing. Live-proven
  no-regression: `job=ntfy` and `job=blackbox-ntfy` both remain `health=up`
  after removal.
- 2026-10-18: **T3.3 verification (inline).** L2 `validate-kustomize.sh
  apps/observability/ntfy apps` PASS 43/43. L3 kubeconform: sole failure is the
  pre-existing SOPS-envelope artifact on `Secret/ntfy-server-auth` (the same
  `sops:` block is present at the base commit, so no new failure). L4
  `--dry-run=server` on the CNP clean. L1 yamllint: 4 errors + 31 warnings, all
  pre-existing (long line `cnp.yaml:16`, SOPS indentation) and identical at the
  base commit. Flux lane end-to-end: notification-controller has **zero**
  `postMessage failed` after `19:10:45Z` (the pre-T1c failures stop there) and
  `flux-alerts` holds 13 delivered messages. `risk assess` returned **high**
  (`rdd: off`); the independent verifier was refused by the runtime admission
  gate ("declares no named high-risk item") and, per that gate, the checks were
  run inline instead of retrying the launch.
- 2026-10-18: **T3.3 BLOCKED on a NEW, out-of-declared-scope gap — the
  vmalertmanager EGRESS lane does not exist.** The ntfy ingress lane 3 fix is
  necessary but NOT sufficient: the vmalertmanager endpoint's realized egress
  allows only the API server (`6443`), DNS (`53`), world (`80/443`) and its own
  namespace, so `http://ntfy.ntfy.svc:8080` is unreachable from that pod
  (`/v1/health` times out; direct pod-IP connect = "No route to host"). Proof
  the app side is correct: a direct authenticated POST to `athanor-critical`
  returns 200 and the message reads back, and AM did dispatch (after a first
  attempt with `namespace=ntfy` fell into the operator's `blackhole`
  default: the generated route wraps every `VMAlertmanagerConfig` in a
  `namespace="victoriametrics"` matcher — pre-existing, recorded in the
  README). `alertmanager_notifications_total{integration="webhook"}` reached
  3 with 0 failures, yet none of the 3 topics received a message. The fix
  belongs to `infrastructure/controllers/extended/observability/victoriametrics/base/networking/cnp.yaml`
  (`cnp-victoriametrics-pipeline`), which this worktree's declared scope does
  NOT own → **needs a user scope decision** (add the egress lane here, or
  defer to the Cilium/egress track).
- 2026-10-18: **T3.6 EXECUTED (with the blocker recorded honestly).**
  `apps/observability/ntfy/base/README.md` authored as a contract doc
  (topology, SOPS auth plane + placement, SQLite storage strategy + WHY, CNP
  lanes incl. both selector traps, Flux lane + proxy trap, phone matrix,
  cron×ntfy, topics registry, Authelia trigger, verification, open items).
  Commit `414af1b`. The phone matrix section carries its why-per-platform and
  is explicitly marked PENDING (device work is a human step); the README does
  not claim VM delivery works.
- 2026-10-18: **T3.3 UNBLOCKED — the egress lane was added, and a second defect
  surfaced behind it.** USER DECISION (verbatim, option chosen): "Autorizá el
  lane de egress acá". Commit `075387d` adds egress lane 3 to
  `cnp-victoriametrics-pipeline` (destination pinned by `app.kubernetes.io/name=ntfy`
  AND `k8s:io.kubernetes.pod.namespace=ntfy`, `8080/TCP`). Live: `/v1/health`
  now answers from the vmalertmanager pod. **Second defect:** with the network
  open, AM POSTs returned **403** — the live `VMAlertmanagerConfig` had **no
  `http_config` at all**, because the T2b edit was never applied to the cluster
  (the branch is unmerged and Flux's `layer-03-controllers-extended` reconciles
  the Flux-managed CR from `main`; `http_config` was silently dropped by the
  empty live object, not by the operator). Applying the branch CR live made the
  operator render `http_config.authorization.credentials` (operator v0.73.1 —
  NOT the 0.86.0 recorded in the earlier findings; the field IS supported).
  Result: `notifications_total{integration=webhook}` 12 with
  `requests_failed` unchanged at 12 (the 3 new notifications all succeeded),
  all 3 topics received their webhook, and a resolved notification was
  delivered.
- 2026-10-18: **SECRET EXPOSURE (must rotate).** Dumping the operator's
  generated config key `alertmanager.yaml.gz` to inspect the auth rendering
  printed the shared producer bearer inline (`authorization.credentials`) into
  local tool output. Treat it as disclosed: rotate in both SOPS Secrets
  (`ntfy-webhook-auth`, `ntfy-server-auth`) and update the phone credential
  out-of-band. Recorded in the README's open items. The operator inlines
  `bearer_token_secret` as plaintext, so its generated Secret is credential
  material too.
- 2026-10-18: **T3.3 COMPLETE.** Acceptance `forced alert delivered on each of
  the 4 topics` is met: `flux-alerts` (13 delivered messages, zero post-fix
  controller failures) + `athanor-critical` / `athanor-system` /
  `athanor-services` (webhook delivered) + `send_resolved` (resolved message
  observed in `athanor-system`). **Caveat recorded:** the victoriametrics CNP
  and the VMAlertmanagerConfig are Flux-managed from `main`
  (`layer-03-controllers-extended`, interval 15m), so the live proof is
  point-in-time; durable activation requires this branch to merge, otherwise
  Flux reverts both and the VM path breaks again. Same class as the T1c
  forgejo deferral.
- Next: (1) rotate the disclosed producer bearer (both SOPS Secrets + phone
  credential out-of-band); (2) human phone registration + doze proof (T3.4);
  (3) image digest pin; (4) decide the fate of the two unrelated uncommitted
  deletions in this tree (`.gentle-ai-default-agent.json`, `opencode.json`) —
  user's stated intent is to leave them untouched and manage them on main;
  (5) merge this branch so Flux durably activates the victoriametrics egress
  lane + receiver auth; push/PR remains the user's call.
