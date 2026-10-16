# ODD: ntfy feat — adopt to production (auth-plane Option A + reconcile to green)

**Route:** dedicated worktree (branch `feat/ntfy`, base = `main` HEAD at launch). Owns ONLY `apps/observability/ntfy/**` (CNP selector syntax stays with the Cilium track), `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml` (secretRef-only), `infrastructure/controllers/core/system/flux-operator/base/security/external-secret-ntfy.yaml` (DELETE under Option A), `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` (URL/auth-only), `mise/tasks/cluster/bao-seed-all` ntfy stanza (remove/scope), ADR-071 acceptance edit + placement clause. Zero overlap with ESO-diagnosis track, blackbox-lanes branch, gateway-403 watchers/cron.
**Authorized by:** user 2026-10-16 ("dale ... añadilo al ODD"; Option A leaning for ADR-071, SOPS for alerting). Implementation authorized in `feat/ntfy` worktree only; outside it stay read-only except this task file.
**Launch gate:** record `main` HEAD at launch (610aec2 at draft); this task file committed single-file before worktree branches (ODD committed-base rule, commit hash in Engram mirror `odd/ntfy-feat/tasks`). L1→L4 green on touched kustomizations before any live apply; L6 never blind. No push/merge without explicit user order.
**TDD:** not applicable (declarative IaC, no unit runner). Verification = `kubectl kustomize`, `kubeconform`, `kubectl apply --dry-run=server` per touched kustomization + post-reconcile probe/scrape/alert proof. No invented RED.
**Delivery strategy:** ~5 work-unit commits (T0 evidence, T1 ADR acceptance, T2a+b flux+receiver auth, T2c+d server users + ESO removal/seed, T3 adopt+verify + close-out). Conventional commits only, no attribution, no push (push/PR = user decision).
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (SOPS sibling precedent ADR-077 §5, VMAlertmanagerConfig auth field in operator CRD, Job-based user-provisioning pattern), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** adopt ntfy = uncomment passthrough + declarative auth (Option A) + phone/owner registration + reconcile to green — NOTHING else. Explicitly OUT by default (re-open only by human): S3/RustFS attachments (pending scope decision), ntfy.sh external topic URL (pending), Stalwart SMTP (stays commented), Twilio/push keys, HA, Cilium selector syntax (other track), ESO webhook diagnosis (own track), flux-notifications split (only if T0 finds breakage beyond the missing sink).
**Reference:** ADR-029 (Accepted, SOPS for alerting), ADR-071 (Proposed → accept with A), ADR-032 (Age identities) + INDEX app-secret norm (placement-clause source; 032 text is key-segregation only, the placement norm lives in INDEX + 077→078 precedent — write it precisely), ADR-047 (buckets), `docs/guides/observability-stack.md` (routing table, do NOT redesign), `docs/guides/testing-and-validation.md` L1→L6, `docs/conventions/dns-subdomains.md` (`*.athanor.local`), scratch `/tmp/opencode/ntfy-odd-pendings.md` §§A–J + ADD-ON (not a plan, never implement against it).

## T0 — Fase 0 evidence (read-only, do NOT skip)

1. Reconcile `fix/ntfy` leftovers vs pending: deployment.yaml gone, CNP on :8080, route exists, `backup-s3.yaml` deleted, security kustomization empty — re-prove each, STOP and report if stale.
2. Live (read-only): notification-controller + vmalertmanager error logs (do they fail against the missing sink today?), ESO `ntfy-auth` absence reason (no sync vs missing OpenBao key).
3. Confirm layer-05 gate status (R3 of fix/gateway-403): final green reconcile needs that lane or a directed reconcile — record which.
4. Pod-label reality check before touching any selector (blackbox gotcha class: `b502fa2`): prove live labels, never assume.
5. Commit evidence log (no source edits): `feat(ntfy): record fase-0 evidence`.

## T1 — ADR-071 acceptance (Option A + placement clause; docs-first GATE)

1. Accept ADR-071 with **Option A**: re-affirm ADR-029, migrate pipeline to SOPS; ESO on alerting path deleted/narrowed; `bao-seed-all` ntfy stanza fixed (remove unreferenced seed or scope to genuinely non-alerting keys).
2. Placement clause (mandatory): grant the alerting-plane exception to the app-secret ESO norm for `apps/observability/ntfy/**` (or restrict SOPS to `infrastructure/` + reference — pick one, write it down). FREEZE lifts ONLY on acceptance.
3. Commit: `docs(adr): accept 071 with option A and alerting-plane placement`.

## T2 — SOPS migration (no new Age identity; existing workstation + flux-operator recipients)

1. **T2a flux:** new SOPS-encrypted Secret `ntfy-auth` in `flux-system` (headers/basic-auth per Provider need, verified in-worktree); DELETE `external-secret-ntfy.yaml`. Provider `secretRef` already uncommented — verify, don't duplicate.
2. **T2b receivers:** auth on all 3 webhook receivers in `alerts-manager-ntfy.yaml` (anonymous POSTs vs `deny-all`+`require-login` server never agree) + SOPS Secret in `victoriametrics`; exact CRD field verified against operator schema in-worktree.
3. **T2c server users (GAP MAYOR H.8):** declarative provisioning via `auth-users` / `auth-access` / `auth-tokens` keys in `server.yaml` (upstream-supported, synced on startup — removals delete; verified docs.ntfy.sh/config 2026-10-16), NOT a CLI init Job. Bcrypt hashes + `tk_` tokens arrive via SOPS-encrypted values/env (`NTFY_AUTH_USERS` etc.); deny-all stays, anonymous window never hardcoded.
4. **T2d seed hygiene:** remove/scope the orphan ntfy seed in `bao-seed-all`; flip the `security/kustomization.yaml` comment (ExternalSecret → SOPS).
5. Commits: `feat(ntfy): migrate flux provider auth to SOPS`, `feat(ntfy): authenticate receivers and provision server users`.

## T3 — Adopt + verify + close-out

1. Uncomment `observability/ntfy/production/` passthrough in `apps/kustomization.yaml`; rename route + `base-url` to `ntfy.athanor.local` (I).
2. L1→L4 on all touched kustomizations; directed reconcile (layer-05 gate per T0).
3. Post-reconcile proof: blackbox probe green, scrape green, forced alerts on all 4 topics (`athanor-critical/system/services`, `flux-alerts`) + `send_resolved`.
4. Close-out: phone-side topic registration + owners table (missing per G); pin image digest for `v0.34.0` (recommended per H.10); workload doc answers the 4 cron×ntfy questions (§D).
5. Commit: `feat(ntfy): adopt to production with verified delivery`.

## Acceptance criteria

- ADR-071 Accepted with A + placement clause; FREEZE formally lifted in the record.
- Zero ESO objects on the alerting path; zero anonymous posts against `deny-all`; orphan seed gone.
- `kubectl kustomize` + `kubeconform` + server dry-run clean on every touched kustomization.
- Post-reconcile: probe green, scrape green, forced alert delivered on each of the 4 topics < 2 poll/route intervals, resolved notifications received.
- Diff owns ONLY the Route paths; no SMTP/Twilio/push/HA changes; ADD-ON pollers NOT built (gated on this proof).

## Opens (human-owned, NOT in scope until decided)

- O1 Attachments: ENABLE-or-not first, backend second (default: stay DISABLED).
  Verified 2026-10-16: no `attachment-cache-dir` is set anywhere (feature fully
  off); upstream defaults would be 3h expiry / 15M per file / 5G total — 5G does
  NOT fit the 2Gi `ntfy-data-pvc`, so enabling-local needs explicit limits +
  PVC resize, and enabling-S3 needs creds + `requires-s3` pod label + the
  RustFS scope (itself still open). PUT inventory (why nothing needs it today):
  vmalertmanager receivers POST JSON text; Flux Provider POSTs events; probes/
  scrapes/watchers are GET or POST text; ntfy PUT happens ONLY on file upload
  (binary body or Filename header), external-URL attach, or >4KB/non-UTF8
  auto-convert — no current producer does any of that, and URL-attachments
  already work WITHOUT enabling upload storage. Future PUT sources would be
  Grafana image snapshots (not deployed) or file-PUTing watcher scripts.
  If O1 flips to enable-local: set `attachment-cache-dir` + explicit limits +
  resize PVC in the same work-unit; S3 stays parked regardless.
- O2 ntfy.sh external topic URL (default: no new topics without ADR-071 routing reason).
- O3 layer-05 as verification gate (recorded in T0; no green promise without it).
- O4 External Forge ADD-ON: stays parked until T3 delivery proof exists (sequencing gate HARD).

## Progress

- 2026-10-16: doc drafted + committed single-file on main (hash in Engram mirror). Rationalized so far: A/B → A-leaning (user), pipeline verified-not-redesigned (E), routing documented (G), DNS rename queued (I). Next: O1 scope decision, then O2/O3.
- 2026-10-16: storage research (docs.ntfy.sh/config + deployment cases) folded into
  O1: S3 = attachments-only, never a user.db/cache.db backup; declarative
  `auth-users/access/tokens` replaced the CLI-Job plan (T2c, commit e4c1c03);
  helm persistence verified single-mechanism (`existingClaim: ntfy-data-pvc`
  mounted at both `/var/lib/ntfy` + `/var/cache/ntfy`, nothing else references
  the claim); PUT inventory recorded in O1. O1 still human-open.
