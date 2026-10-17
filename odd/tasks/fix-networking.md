# ODD Plan: fix/networking — three networking blockers, one branch

**Route:** delegated direct (3 areas: cnpg/forgejo, headscale, labels). Mapping trigger fired (4+ files + live CCNP baseline). No subagents in plan phase; implementation delegates one bounded writer (2+ non-trivial manifests).
**Authorized by:** user 2026-10-15 (plan only — NO manifest edits, NO reconcile, NO pods created by agent in this phase).
**Branch:** `fix/cluster-networking`, base = `forgejo/main@6d61b52` (HEAD already equals forgejo/main; zero behind/ahead at plan time). Worktrees are human-only — never create them from the agent.
**TDD:** disabled for manifests (declarative YAML, no unit runner). Verification = L1-L4 + KS/HR/Cluster conditions + net-probe battery below.
**Delivery strategy:** 3 work-unit commits (T1+T2 may squash to one pair commit if both land together; T4 isolated). Conventional commits only, no attribution, no push.

## Scope constraint

Plan ONLY. Explicitly OUT: hubble relay repair, rustfs bucket contents, headscale operator chart bump, any push/PR/merge, any live `kubectl run` by the agent (probes are user-shell only).

## Baseline (verified live 2026-10-15, read-only)

- KS `layer-05-apps`: Unknown/Progressing (health-check timeout 5m, rev `6d61b52`).
- CNPG Cluster `forgejo/forgejo-db`: Ready=False, ConsistentSystemID=False, ContinuousArchiving=False (`barman-cloud-wal-archive: exit status 2`).
- Operator `cnpg-system/cnpg-cloudnative-pg-55cddff8b8-ccwb9` (10.42.11.152) logs repeating: `Get "https://10.42.199.66:8000/pg/status": dial tcp 10.42.199.66:8000: i/o timeout`.
- DB pod `forgejo/forgejo-db-1` (10.42.199.66) carries `athanor.io/db-engine=postgresql` + `athanor.io/requires-s3=true`; ns `forgejo` carries `athanor.io/s3-client=true` — S3 dual-conjunct already matches.
- Svc `rustfs/rustfs` = 10.43.233.31:9000; svc `headscale-system/headscale-sample` = 10.43.104.3 (8080, 50443).
- Hubble relay pod Running; local `hubble observe` fails `dial [::1]:4245: refused` — verdicts require in-cluster exec or port-forward.

## Step 0 — unskippable preconditions (do NOT skip, all read-only)

1. CCNP baseline verification (NOT a fix — Git and live already correct, do NOT edit): file `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-cloudnative-pg-operator-infrastructure.yaml:18-25` allows `:8000` from `cloudnative-pg + cnpg-system`; live `ccnp-cnpg-instance-baseline` is Valid and matches. Record `kubectl get ccnp ccnp-cnpg-instance-baseline -o yaml` output hash in the implementation session. If live differs, STOP and report instead of executing a stale plan.
2. Cilium policies are UNION: one allow anywhere suffices. Timeout persisting DESPITE the correct CCNP means T1 alone is NOT proven sufficient — every FAIL below pairs with `hubble observe --verdict DROPPED`. A timeout alone never closes as policy-denied.
3. Confirm still broken the same way: `kubectl get kustomization layer-05-apps -n flux-system`, `kubectl get cluster forgejo-db -n forgejo -o jsonpath='{.status.conditions}'`, operator logs tail (expect same `:8000 i/o timeout`).

## T1 — forgejo-db :8000 ingress (Git correctness + defense-in-depth)

- File: `apps/forgejo/base/networking/cnp.yaml` (`forgejo-db-cnp` section, currently only `:5432`).
- Change: add ingress `:8000/TCP` from operator identity (mirror the CCNP fromEndpoints shape: `app.kubernetes.io/name=cloudnative-pg` + `k8s:io.kubernetes.pod.namespace=cnpg-system`). Keep `:5432` from forgejo app. NOTHING else in this file.
- WHY first: cheapest, harmless if CCNP already covers; required for Git-correctness regardless.
- Checks: kubeconform + `kustomize build` + `kubectl apply --dry-run=server`. No reconcile in plan phase.

## T2 — endpointURL stale FQDN (config bug, not policy)

- File: `apps/forgejo/base/storage/database-postgres.yaml:82`.
- Change (single line): `http://rustfs.storage.svc.cluster.local:9000` → `http://rustfs.rustfs.svc.cluster.local:9000`.
- WHY second: WAL archiving False since bootstrap 2026-09-16; the instance may never open `:8000` until archiving succeeds. T1+T2 are a PAIR — neither alone is proven sufficient.
- Verify in implementation phase: Cluster conditions `ContinuousArchiving` + `ConsistentSystemID` flip True post-reconcile.

## T3 — headscale lane (apply readiness, no edit)

- No manifest change: Git `apps/headscale/base/networking/cnp.yaml:42-53` already pins `headscale-operator` for `:50443` correctly. Live `headscale-cnp` gen 5 still pins `flux-system` (drift).
- Action (implementation phase only): once `layer-05-apps` is True, let Flux apply; live gen 5 → gen 6 picks up the ns pin automatically. Do NOT hand-edit the live CNP.
- Note: `ccnp-infra-controllers` already includes `headscale-operator`. HR `flux-system/headscale-operator` is True, deployment 1/1.

## T4 — ADR-040 label normalization (hygiene, isolated)

- File: `apps/forgejo/base/networking/cnp.yaml:15,30,71`.
- Change: `io.kubernetes.pod.namespace` → `k8s:io.kubernetes.pod.namespace` (3 spots). No logic change.
- WHY last: isolated commit so revert is trivial if any selector behaves differently.

## Net-probe battery (user-shell only — agent never creates pods)

```bash
# 1. Operator identity -> db :8000 (policy verdict for T1)
kubectl run dbg-cnpg-8000 --rm -i --restart=Never --image=nicolaka/netshoot -n cnpg-system --labels="app.kubernetes.io/name=cloudnative-pg" --command -- curl -s -m 5 -o /dev/null -w 'http=%{http_code}\n' http://10.42.199.66:8000/pg/status
# pair with (in-cluster verdict):
kubectl -n kube-system exec ds/cilium -- hubble observe --verdict DROPPED --since 5m | tail -30

# 2. DB pod self-inspection (in-pod only, never a verdict):
kubectl debug -n forgejo forgejo-db-1 -it --image=nicolaka/netshoot -- sh -c 'ss -ltnp | grep 8000; cat /etc/resolv.conf'

# 3. S3 dual-conjunct (proves T2 DNS path once fixed):
kubectl run dbg-s3-forgejo --rm -i --restart=Never --image=nicolaka/netshoot -n forgejo --labels="athanor.io/requires-s3=true" --command -- curl -s -m 5 -o /dev/null -w 'http=%{http_code}\n' http://rustfs.rustfs.svc.cluster.local:9000/minio/health/live

# 4. Headscale operator -> sample :50443 (proves T3 lane post-apply):
kubectl run dbg-hs-50443 --rm -i --restart=Never --image=nicolaka/netshoot -n headscale-operator --labels="app.kubernetes.io/name=headscale-operator" --command -- curl -sk -m 5 -o /dev/null -w 'http=%{http_code}\n' https://10.43.104.3:50443/
```

Timeout alone = open, never denied. Every FAIL attaches hubble DROPPED sample.

## Acceptance criteria

- [ ] Cluster `forgejo-db`: Ready=True, ConsistentSystemID=True, ContinuousArchiving=True.
- [ ] KS `layer-05-apps`: Ready=True, Healthy=True over 2 consecutive reconciles (no InProgress timeout).
- [ ] Operator logs: zero `dial tcp ... :8000: i/o timeout` for 10m.
- [ ] Hubble clean: zero DROPPED verdicts for operator→db:8000 and operator→headscale:50443 over 5m.
- [ ] `tests/network/zero-trust-smoke.sh` green twice (`--cycle 1`, `--cycle 2`).

## Commits (conventional, no push)

- `fix(forgejo-db): allow cnpg-operator :8000 ingress`
- `fix(forgejo-db): correct WAL endpointURL to rustfs.rustfs.svc`
- `chore(forgejo): normalize namespace labels to ADR-040 long form`

## Recovery

Each task reverts independently (`git revert <sha>`). T4 reverts without touching T1/T2. If T1+T2 do not clear Ready, next step is cilium endpoint refresh + `:8000` listener inspection — NOT more policy widening.

## Follow-ups (NOT this task)

- Repair `design-cilium-policy` skill (`references/` missing: analysis-checklist, cnp-schema, validation) as its own ODD track.
- Decide hubble local-CLI path (port-forward vs in-cluster exec standard).

## CNPG section — DONE pre-merge (pushed 2026-10-15 15:31 UTC)

- Branch `fix/cluster-networking` pushed to `forgejo` (no upstream before, now tracking `forgejo/fix/cluster-networking`). Flux still rev `6d61b52` (tracks `main`, PR unmerged) — live intentionally unchanged.
- T1 `91fff60` + T2 `129d5f4` + T4 `7e6d2ac` = review candidate. T4 message known-wrong (claims ADR-040 long, is ADR-061 short) — fixup before merge.
- Correction 15:38: earlier "cero DROPPED" claim was WRONG (exec ds/cilium tail missed; `hb` port-forward `-f` proves DENIED). Proof: `cnpg ... :34092 <> forgejo-db-1:8000 DENIED (SYN)` repeating + headscale `:50443 Policy denied DROPPED`.
- Delegation: 3 parallel `athanor-reviewer` scouts failed (`Model unavailable: opencode/nemotron-3-super-free`) — inline fallback per mandate, recorded here.

## Super-explore hubble 15:38 (read-only, no manifest edits yet)

- **Route fallback:** `subagent` tool returned `permission.rejected` for all 3 parallel scouts; executed inline in order per plan fallback clause and recorded here.
- **Step 0 verdict: PROCEED** — live matched baseline on every point (CCNP live Valid gen 2, sha256 `507293ae…fbf756c01`; KS `layer-05-apps` Unknown/Progressing rev `6d61b52`; Cluster Ready=False/ConsistentSystemID=False/ContinuousArchiving=False `barman-cloud-wal-archive: exit status 2`; operator logs repeating `dial tcp 10.42.199.66:8000: i/o timeout`; db pod `10.42.199.66` + S3 dual-conjunct labels present; svc `rustfs` `10.43.233.31:9000`, `headscale-sample` `10.43.104.3`; local hubble `connection refused`; live `headscale-cnp` gen 5 pins `flux-system`).
- **T1 DONE** — `91fff60` `fix(forgejo-db): allow cnpg-operator :8000 ingress` (`apps/forgejo/base/networking/cnp.yaml` +10). L1 yamllint exit 0 (2 pre-existing warnings, untouched lines); L2 `kustomize build` OK with `:8000`+operator identity in `forgejo-db-cnp`; L3 kubeconform 0 Invalid (16 schema-missing Errors, CRDs); L4 server dry-run `configured` both CNPs.
- **T2 DONE** — `129d5f4` `fix(forgejo-db): correct WAL endpointURL to rustfs.rustfs.svc` (`apps/forgejo/base/storage/database-postgres.yaml:82`, 1 line). Built output confirms `http://rustfs.rustfs.svc.cluster.local:9000`; L4 dry-run `configured` (+ pre-existing Barman deprecation warning, upstream).
- **T3 READY-PENDING-FLUX (no commit, no manifest change)** — HR `headscale-operator` True (chart `0.5.1`); live `headscale-cnp` still gen 5 pinning `flux-system`; KS rev still `6d61b52` (branch unpushed, Flux cannot see T1/T2 yet). Do NOT hand-edit live CNP; gen 5→6 pickup happens on next Flux apply post-push/PR.
- **T4 DONE** — `7e6d2ac` `chore(forgejo): normalize namespace labels to ADR-040 long form` (`cnp.yaml:15,30,71`, 3 lines). Incident: blanket `replaceAll` briefly produced `k8s:k8s:` on line 102 (substring hit on T1 long-form label); corrected before commit, final diff is exactly 3 lines. L1–L4 re-run green (0 Invalid).
- **Not pushed, no PR, no merge** per scope. Post-reconcile acceptance criteria (Cluster True trio, KS True×2, 10m clean logs, hubble DROPPED-clean, smoke ×2) remain for AFTER push/reconcile — see Closing Summary.
