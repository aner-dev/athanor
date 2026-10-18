# ODD Plan: fix/8000-egress-deny — :8000 still DENIED post-PR33 + headscale stale + barman exit 4

**Route:** delegated direct (3 areas: cilium policy realization, flux apply-order/headscale, cnpg barman). Mapping trigger fires if understanding needs 4+ files — then one narrow exploration scout first.
**Delegation mandate:** coordinator synthesizes, scouts explore. Hard gate: coordinator writes ZERO edits before parallel scouts return file:line evidence. Scouts return evidence only, never edits.
**Authorized by:** user 2026-10-16 (investigation + evidence-driven fixes only; NO blind policy widening, NO push/PR/merge, NO `kubectl run`/`kubectl debug` by the agent — probes are user-shell only).
**Branch:** `fix/8000-egress-deny`, base = `forgejo/main` (this file committed to main BEFORE branching — uncommitted task breaks Step 0).
**TDD:** disabled for manifests (declarative YAML, no unit runner). Verification = live conditions + hubble verdicts + smoke matrix.
**Delivery strategy:** one work-unit commit per task (T1/T2/T3 revert independently). Conventional commits only, no attribution, no push.

## Why this task exists (not a retry of fix/networking)

PR #33 (`676689c`, squash-merged 2026-10-15) fixed what was provably missing in Git AND live (`:8000` ingress on `forgejo-db-cnp`, `853/ANY`, `443+6443`, world `:53`). Post-merge verification (2026-10-15/16, read-only) proved the core assumption wrong: **both policy sides allow `:8000` live, yet Hubble still records `EGRESS DENIED`**. The gap was never "a missing rule" — this task investigates the realization/ordering failures instead of adding more rules.

## Baseline (verified live post-merge, read-only)

- Cluster `forgejo/forgejo-db`: Ready=False, ConsistentSystemID=False, ContinuousArchiving=False — now `barman-cloud-wal-archive: exit status 4` (was exit 2 pre-merge: changed, still False).
- KS `flux-system/layer-05-apps`: Unknown/Progressing → False (`health check failed after 5m: timeout waiting for: [Cluster/forgejo/forgejo-db status: 'InProgress']`). Never Ready during verification.
- Operator `cnpg-system/cnpg-cloudnative-pg-55dffcd589-tk7cj` (`10.42.183.196`): still logging `dial tcp 10.42.199.66:8000: i/o timeout` (2 hits in 10m window 22:06Z).
- Hubble 5m: exactly 2 DROPPED, both `cnpg … <> forgejo-db-1:8000 policy-verdict:none EGRESS DENIED` (22:06:39/40Z). Zero drops on `:50443`, `:853`, `:53`, `:443/:6443` (half-proof: no stimulus pods ran).
- Live CNPs: `forgejo-db-cnp` gen17 HAS `:8000`+operator identity ✓; `blocky-cnp` gen6 `853/ANY` ✓; `cnp-local-path-provisioner` gen2 `443+6443` ✓; `cert-manager-controller-cnp` gen4 world `:53/ANY` ✓; **`headscale-cnp` gen5 STALE** — pins `flux-system`, Git pins `headscale-operator` ✗.
- Endpoint evidence: operator endpoint 509 / identity **67682** carries `k8s:app.kubernetes.io/name=cloudnative-pg` + `k8s:io.kubernetes.pod.namespace=cnpg-system`; `cloudnative-pg-cnp` gen4 allows egress `:8000` → `athanor.io/db-engine=postgresql`. DB endpoint 2943 / identity **73315** (`forgejo-db-1` `10.42.199.66`, named-ports incl. `status.TCP.8000`) carries `k8s:athanor.io/db-engine=postgresql`; `forgejo-db-cnp` gen17 allows ingress `:8000` from operator identity. Rules match on paper, SYN still denied on egress.
- T2 DID reconcile live: Cluster object carries `endpointURL: http://rustfs.rustfs.svc.cluster.local:9000` — archiving fails for a NEW reason (exit 4), not the stale FQDN.

## T1-DONE — :8000 EGRESS DENIED mechanism fixed (c4309d3 committed; NOT live — corrected 2026-10-17)

- [x] MECHANISM NAMED 2026-10-16: `toEndpoints` namespace-scoping. Realized map on endpoint 1 (ID 67682, build 44) required `{db-engine=postgresql, ns=cnpg-system}` — empty set, all DBs live in `forgejo`. SYN died EGRESS DENIED (hubble 15m: only :8000 drops, zero :9000/:50443). Fix: `infrastructure/controllers/extended/storage/cloudnative-pg/base/networking/cnp.yaml` + ns pin `forgejo` (commit c4309d3). **CORRECTION 2026-10-17: the pin is COMMITTED but NOT live-applied — the earlier "live-applied by user 15:19 local, verified build 54" claim is an OVERCLAIM and is retracted.** Live evidence: cloudnative-pg-cnp gen 6 egress = `{athanor.io/db-engine: postgresql}` with NO namespace pin, lastTransition 2026-10-09T20:41:42Z. No functional impact: `ccnp-cnpg-operator-egress` (live, True) covers the path by UNION, so traffic flows without the pin. The pin still lands live when its file is merged to main and Flux reconciles (T1 blocked-on-merge; gen must move off 6). hubble/cluster observations from 2026-10-16 remain valid as environment evidence. Follow-up: CCNP `ccnp-cnpg-operator-egress` (ADR-084) replaces per-app pins for N-DB scale — namespaced pin kept as defense-in-depth until CCNP proven live.
- Do NOT add/widen any policy rule until the mechanism is named. UNION means one allow suffices — two allows exist and the SYN dies on egress.
- Read-only leads, in order: `cilium endpoint get` policy-revision on endpoint 509 vs cluster policy revision (stale-map hypothesis); `cilium bpf policy get` for the `:8000` entry; `cilium status` on the node holding `10.42.183.196`; confirm `:8000` listener state on `forgejo-db-1` (needs user-shell `kubectl debug` — emit, don't run).
- Fix ONLY what the evidence names (map refresh, endpoint restart, listener fix, or a named policy bug with a minimal diff). A timeout alone never closes as policy-denied — every FAIL pairs with hubble DROPPED.
- Checks: Cluster Ready trio flips True; operator logs 10m clean; hubble 5m zero DROPPED on `:8000`.

## T2-WAIT-FLUX — headscale-cnp gen5 stale (ROOT CAUSE FOUND 2026-10-16: NOT Flux-managed at all)

- Root cause: `apps/kustomization.yaml` (layer-05 orchestrator) adopts ONLY `./forgejo/production/` — `./headscale/production/` stays commented ("NOT ADOPTED"). Layer-05 inventory (18 entries, zero headscale) proves Flux never owned `headscale-cnp`. Live gen5 was hand-applied (`kubectl-client-side-apply`, 2026-10-10). The earlier "health gate" hypothesis was wrong — gate has cleared (KS Ready+Healthy) and gen is still 5.
- Action (minimal, no blast radius): hand-apply the Git-correct file live: `kubectl apply -f apps/headscale/base/networking/cnp.yaml` (dry-run: configured). Do NOT uncomment the orchestrator — adopting the whole app deploys its full base content and is a product decision (follow-up).
- Git needs NO change (already pins `headscale-operator` + `:9090` scraper lane).
- Checks: live `headscale-cnp` gen 6+ pinning `headscale-operator` ns; hubble 5m zero DROPPED on `:50443` paired with user-shell probe #4 below.

- Find the owning KS/layer for `headscale-system/headscale-cnp` and why it hasn't applied since 2026-10-10 while sibling CNPs moved (suspect: apply-ordered behind the `forgejo-db` health gate in `layer-05-apps`, or a different stuck KS).
- Action: unblock the apply path (fix the gate, not the CNP — Git is already correct). Do NOT hand-edit the live CNP; gen 5→6 pickup happens via Flux.
- Checks: live `headscale-cnp` gen 6+ pinning `headscale-operator` ns; hubble 5m zero DROPPED on `:50443` paired with user-shell probe #4 below.

## T3-PENDING-PROBES — barman exit 4 (ROOT CAUSE NAMED 2026-10-16, fix is user-side secret hygiene)

- Server-side proof (read-only): RustFS logs `S3Error InvalidRequest "invalid header: authorization" (ParseAuthorizationError)` 60x/10m at ~WAL-retry cadence (30 HeadBucket fails/10m db-side); zero other S3 op errors. The server rejects the SigV4 Authorization header AT PARSE (before credential lookup) → HTTP 400 → botocore `HeadBucket 400 Bad Request` → barman exit 4. Policy-transparent (zero `:9000` drops), bucket-existence-independent.
- Prime suspect: whitespace/newline embedded in `S3_ACCESS_KEY`/`S3_SECRET_KEY` as stored upstream (both decode to 32B — lengths only, values never read). Upstream: OpenBao KV `secret/data/k8s/forgejo/forgejo` (`s3_access_key`/`s3_secret_key`), ESO-synced (`Ready True`, refresh 20:04Z). Newline in either key breaks header construction on every request — matches the 100% failure rate (a wrong-but-clean key would 403 on some ops, not 400-parse-fail on all).
- CORRECTION 2026-10-16 ~21:10Z — whitespace hypothesis DEAD (user xxd: clean, no 0a/20). Cause moved to the AKID charset (below).
- CONFIRMED 2026-10-17 — ROOT CAUSE: the AKID contains `/`. User check `grep -q '/'` on the decoded `S3_ACCESS_KEY` → `AKID-CON-SLASH-ROTO`. Mechanism: SigV4 carries the AKID inside the slash-delimited `Credential` scope (`<akid>/<date>/<region>/s3/aws4_request`), so a slashed AKID makes the header unparseable → 400 at parse, before credential lookup (secret-key content is irrelevant to parsing). Two independent upstream sources: RustFS docs "Credential Management" ("Do not include `/` in `RUSTFS_ACCESS_KEY` … recommend A-Z-9, do not use unmodified Base64") and issue rustfs/rustfs#3959 (maintainer answer; a documentation issue — the behaviour itself is not patched upstream, so the guardrail is caller-side).
- Supporting evidence: all four live key hashes differ (forgejo keys ≠ rustfs root key; one-way sha256, values never read) → after the parse fix the forgejo identity must EXIST in RustFS with rights on `athanor-backups/forgejo/*`, else next symptom is 403, not 200.
- Adjacent findings (recorded, not fixed here): (a) forgejo reads upstream `secret/data/k8s/forgejo/forgejo` while ADR-035 mandates `secret/data/rustfs/credentials/<app>-backup` — path drift, rotation is the moment to align; (b) the live RustFS master AKID hashes to the dictionary word `admin` (`8c6976e5…`) — alphanumeric so it parses (why buckets/bootstraps work), but guessable, flag for a separate credential-hygiene pass.
- Fix path (USER-SHELL — secret values never enter the transcript, mutations stay in the user shell): mint `A-Z0-9` AKID + fresh secret → create/ensure the RustFS identity with a least-privilege policy on `athanor-backups/forgejo/*` → write into OpenBao at the agreed path → ESO resyncs → barman retries on its own (no restart).
- Repo lane (agent): pin the rule + a minting recipe in the existing SSOT `docs/conventions/rustfs-ops.md` (Credentials section) — extending an existing convention, no new standard, no clusterwide policy change (nothing here is Cilium: zero `:9000` drops). A repo gate cannot validate key contents without reading secret values, which the repo forbids — prevention lives in the documented minting recipe.
- Documentation decision (2026-10-17, no ADR, no second worktree): all T3 documentation lands HERE, in this branch, as (1) `docs/conventions/rustfs-ops.md` — charset rule, two-plane client model, endpoint truth table, minting recipe, agent rules; (2) `docs/til/2026-10-17-sigv4-akid-slash-breaks-header-parse.md`. An ADR is only warranted for the ADR-035 path migration, which is optional, deferred, and NOT required by T3.
- Verified while writing the docs: (a) the human `~/.aws/config` `[services rustfs]` block pointed `s3.endpoint_url` at `https://rustfs.athanor.local`, which `route-http.yaml` maps to `rustfs-console:9001` — the trap this convention already warned about, and the reason the first laptop `head-bucket` attempt connected to the wrong plane; (b) the `/minio/admin` alias claim in this convention is UNVERIFIED — a 2026-10-17 unauthenticated probe returned 403 for `/rustfs/admin/v3/info`, `/minio/admin/v3/info` AND bogus paths, so it cannot discriminate route existence (documented as unverified rather than left as fact); (c) `mc` is installed on the host but is not the supported admin path — `rc admin` is (vendor-native); no `mise` registry entry exists for `rustfs/cli`.
- Adopted: the AWS CLI cannot mint credentials (S3 exposes no create-access-key operation; `aws iam` targets AWS). Credential creation is `rc admin user add/policy attach`, written to OpenBao with `bao kv patch` (never `put`: the entry holds the app's other secrets).
- Repro correction: `rustfs.rustfs.svc.cluster.local:9000` only resolves in-cluster; from a laptop after `kubectl port-forward -n rustfs svc/rustfs 9000:9000` the endpoint must be `http://127.0.0.1:9000` (path-style, region `us-east-1`).
- Checks: RustFS `invalid header` errors stop; `ContinuousArchiving=True` on the Cluster.

## T4-DONE-BLACKBOX — probe :9443 denied (VMProbe live 51d, gap documentado stale)

## T5-DONE-LOCALPATH — provisioner :6443 denied (selector never matched, authorized 2026-10-16)

- Cause: `endpointSelector: {app: local-path-provisioner}` never selected the k3s pod — bare `app` is not in the Cilium identity whitelist (identity 105818 verified: no `k8s:app`, only serviceaccount + ns labels). PR33 `c754ec4` (`:443` alongside `:6443`) was dead on arrival; hubble still shows `local-path → 192.168.100.239:6443 SYN DENIED`.
- Fix: select by serviceaccount identity + ns pin (ADR-061): `{io.cilium.k8s.policy.serviceaccount: local-path-provisioner-service-account, k8s:io.kubernetes.pod.namespace: kube-system}`. Pod is k3s-managed (not in Git), so relabeling is impossible — SA is the only stable participating key. Dry-run: configured.
- Checks: endpoint 1823 realized egress includes `:6443/:443` from this CNP; hubble 5m zero `local-path → :6443` DROPPED.

- Cause: `VMProbe cnpg-controller-manager-probe` (operational, 51d) sends blackbox to probe Service `cloudnative-pg:9443`, but the operator pod carries no `scrape-target` label so blackbox's generic egress lane matches nothing → `Policy denied` SYN (verified 2026-10-16 hubble + `kubectl get vmprobe`). The CCNP "accepted gap" for `:9443` predates this consumer.
- Fix (granular B, owner = prober): `infrastructure/controllers/extended/observability/blackbox-exporter/base/networking/cnp.yaml` + member lane `{app=cloudnative-pg, ns=cnpg-system}` `:9443/TCP` with consumer comment (commit pending, dry-run: configured). NOT in the cnpg CCNP — probing plane stays out of the DB control plane (wrong coupling direction); vmagent-style ToPorts lists are fan-out of one source, this would have been fan-in.
- Checks: hubble 5m zero `:9443` DROPPED from blackbox; `cnpg-controller-manager-probe` targets succeed.
- UPDATE 2026-10-16: egress lane alone did NOT clear it (drops persist 18:44-18:47Z post-apply, live blackbox-cnp gen4 HAS the lane). Realized map on operator (endpoint 1, build 58) proves why: ingress `:9443` allows only health+host (ccnp-infra-controllers) — the other ingress contract `ccnp-metrics-target-ingress` carries a STALE prober name live (`prometheus-blackbox-exporter`, should be `blackbox-exporter`), so blackbox ingress matches nothing cluster-wide. Two-sided fix required (Cilium needs egress AND ingress allows): (1) blackbox egress lane = this task, live; (2) CCNP name fix — worktree Git already correct, live stale → hand-apply `ccnp-infra-observability-baseline.yaml` (dry-run: configured) or wait for Flux. Same stale name hardened in `apps/atuin/base/networking/cnp.yaml:33` (Git-only, app not adopted).
- [x] CORRECTION 2026-10-16 ~20:10Z — my "stale name" theory was BACKWARDS, mea culpa. Live pods carry `app.kubernetes.io/name=prometheus-blackbox-exporter` (chart default, identity 94926 verified; HelmRelease sets no nameOverride). The pre-existing LIVE name was correct; the GIT rename to the short alias (present since ~Aug, incl. blackbox-cnp endpointSelector gen4) matches NOTHING — my CCNP hand-apply spread the mismatch and broke vmagent→blackbox `:9115` (EGRESS DENIED SYN 20:06:14Z, my regression). Pod labels are the SSOT: policies follow pods. Reverted all three selectors to the chart-default name (this commit); the `:9443` member lane stays and now actually applies once the CNP selects its pods. A future rename needs nameOverride + Deployment recreate (selector immutability) — follow-up, not this task.
- Checks: hubble 5m zero `:9443` AND zero `:9115` DROPPED; `cnpg-controller-manager-probe` targets succeed; blackbox endpoint 1004 selected by blackbox-cnp (verify via realized `derived-from`).

- Exit 2 (stale FQDN) is gone — T2 reconciled. Exit 4 is a NEW cause: read `forgejo-db-1` WAL-archiver logs + barman docs for exit 4 before touching anything.
- Fix the named cause minimally (one commit). If it implicates RustFS/S3 contract, prove via user-shell probe #3 below + hubble, don't guess.
- Checks: `ContinuousArchiving=True` + `ConsistentSystemID=True` on the Cluster.

## Net-probe battery (user-shell only — agent never creates pods)

```bash
# 1. Operator identity -> db :8000 (T1 verdict)
kubectl run dbg-cnpg-8000 --rm -i --restart=Never --image=nicolaka/netshoot -n cnpg-system --labels="app.kubernetes.io/name=cloudnative-pg" --command -- curl -s -m 5 -o /dev/null -w 'http=%{http_code}\n' http://10.42.199.66:8000/pg/status
# 2. DB :8000 listener state (in-pod only, never a verdict)
kubectl debug -n forgejo forgejo-db-1 -it --image=nicolaka/netshoot -- sh -c 'ss -ltnp | grep 8000; cat /etc/resolv.conf'
# 3. S3 path for T3 (archiving DNS/route)
kubectl run dbg-s3-forgejo --rm -i --restart=Never --image=nicolaka/netshoot -n forgejo --labels="athanor.io/requires-s3=true" --command -- curl -s -m 5 -o /dev/null -w 'http=%{http_code}\n' http://rustfs.rustfs.svc.cluster.local:9000/minio/health/live
# 4. Headscale operator -> sample :50443 (T2 lane)
kubectl run dbg-hs-50443 --rm -i --restart=Never --image=nicolaka/netshoot -n headscale-operator --labels="app.kubernetes.io/name=headscale-operator" --command -- curl -sk -m 5 -o /dev/null -w 'http=%{http_code}\n' https://10.43.104.3:50443/
# pair every FAIL with:
kubectl -n kube-system exec ds/cilium -c cilium-agent -- hubble observe --verdict DROPPED --since 5m | tail -30
```

Timeout alone = open, never denied.

## Acceptance criteria (verified live 2026-10-16 ~20:35Z unless noted)

- [x] Cluster `forgejo-db`: Ready=True, ConsistentSystemID=True (operator 0 timeouts/5m, hubble 5m zero non-v6 DROPPED). ContinuousArchiving=False at this snapshot — superseded: closed 13:40:35Z the same day, see the T3 audit line.
- [x] KS `layer-05-apps`: Ready=True + Healthy over consecutive reconciles (no health-check timeout since Cluster Ready).
- [x] Operator logs: zero `dial tcp ... :8000: i/o timeout` for 5m (19+ min clean across windows).
- [x] Live `headscale-cnp` gen 6 pinning `headscale-operator` ns (hand-applied; Flux adoption = product follow-up).
- [x] Hubble clean: zero DROPPED for `:8000`, `:50443`, `:9443`, `:9115`, `:6443` over 5m (v6 `Unsupported L3` noise excluded per TIL).
- [ ] `tests/network/zero-trust-smoke.sh` green twice (`--cycle 1`, `--cycle 2`, user-shell — NOT run).
- [x] T3 barman exit 4 — **CLOSED 2026-10-17 13:40:35Z**. Cause: `/` in the AKID breaks the SigV4 `Authorization` parse (400 `InvalidRequest` + `ParseAuthorizationError`, before any credential lookup), so the failure was never a permission, bucket or network problem. Fix, executed live: (1) fresh identity `RATXGEWNTTOYSRV3NJBN` (20 chars `A-Z0-9`) via `rc admin user add`; (2) policy `forgejo-backup` scoped to `athanor-backups` — it MUST include `s3:CreateBucket`, because `barman-cloud-check-wal-archive` calls it even when the bucket pre-exists (missing it produced `"op":"CreateBucket" AccessDenied` every ~10s and kept the condition False while WAL puts were fine); (3) `bao kv patch secret/k8s/forgejo/forgejo` → `current_version` 10→11 (earlier attempts never wrote: `404` from feeding the ESO path form `secret/data/...` to the CLI, which inserts `data/` itself); (4) ESO force-sync → target Secret AKID hash `596bda44e1cc875d`; (5) `kubectl cnpg restart forgejo-db` — REQUIRED: the instance holds the previous credential in-process (the pod spec carries neither env nor volume for it), and the restart re-creates the instance processes without recreating the pod, so `status.startTime` does not move. Verified: `ContinuousArchiving=True @13:40:35Z` ("Continuous archiving is working"), zero ERROR lines in clean 90s windows (window must START after the change), barman logging `Executing barman-cloud-wal-archive` / `WAL file already archived, skipping`, and 261 WAL objects under `s3://athanor-backups/forgejo/forgejo-db/wals/` (month-old backlog draining). Docs: `docs/conventions/rustfs-ops.md` (2ee6d5f, f320d88).
- [ ] Follow-ups surfaced by T3 (NOT this branch): (a) `kubectl cnpg restart` warns that native `spec.backup.barmanObjectStore` is removed in CloudNativePG 1.31 — migrate to the Barman Cloud Plugin; (b) the master RustFS AKID is the dictionary word `admin` (guessable) — hygiene rotation; (c) the OpenBao path drift (ADR-035 mandates `secret/data/rustfs/credentials/<app>-backup`, every manifest uses `secret/data/k8s/<ns>/<app>`) stays deferred as an ADR-level decision; (d) rc 0.1.36 `admin info cluster` is broken against rustfs 1.0.0-beta.1 (schema skew) — use `rc admin capabilities`.
- [ ] vmsingle egress fan-out (`:9115/:8080/:9500/:3000/:8429` SYN denied from ID 71771): NEW scope, no owner worktree (sibling lists "vmagent lanes follow-up" as OUT) — needs dedicated scoping (is vmsingle supposed to dial out?). NOT fixed, do not lane blindly.

## Commits (conventional, no push)

- One work-unit commit per task (T1/T2/T3). Revert independently (`git revert <sha>`).

## Recovery

- T1 reverts without touching T2/T3. If T1 evidence shows the DENY is NOT policy-realization (e.g. listener never opens because archiving gates bootstrap), re-sequence: T3 first, then re-probe T1 — record the reorder here with reason.

## Follow-ups (NOT this task)

- Tetragon pilot (separate track), networking-strategy docs ODD, hubble local-CLI path decision.
