# ODD Fix: OpenBao transit 403 + runner PSS — restore secrets plane and CI

**Route:** gentle-orchestrator in a dedicated worktree (branch `fix/openbao-transit`, base = current `main` HEAD at launch). Parallel-safe: owns ONLY `infrastructure/controllers/core/security/openbao/` (read + repair notes, config only if the bootstrap script is the bug; backup CronJob repair included), `apps/forgejo-runner/base/namespace.yaml` (one label fix), `mise/tasks/cluster/bao-seed-all` (remove hardcoded runner creds ONLY — nothing else), + one new `docs/til/` file. Zero overlap with `feat/headscale`, `chore/pr-gate`, `feat/grafana`. Parked tracks stay parked — THIS fix is what turns their world green again.
**Authorized by:** user 2026-10-05 (live evidence: openbao-0 CrashLoop `transit seal 403 on encrypt/autounseal-key`; runner pods PSS-rejected on `podman-socket` hostPath; ESO store NotReady 11d).
**Launch gate:** none repo-side — the patients are live (CNI is back since the 7.1.9 rollback; the secrets plane is not). Evidence before action, live proof IS the verification.
**TDD:** disabled. Verification = pod/store/runner/CI proof below.
**Delivery strategy:** 3 work-unit commits max (A0 backup-manifest fix + B label fix + C TIL; the transit repair itself is live-state surgery, documented not committed — unless the bootstrap script IS the bug, then its fix rides in commit 1). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (transit bootstrap script, store manifest, runner namespace, ESO statuses), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** repair backup manifests → harvest-first disposition (0b, GATE — zero unknowns before Phase 2) → diagnose transit → repair auth → fix PSS label → verify ESO sync → verify snapshot lands in S3 → verify runner registers → verify PR #1 jobs fire. User holds NOTHING in KeePassXC today, so blind re-seed is FORBIDDEN (fresh DB passwords ≠ live DBs = broken logins; fresh flux deploy key = reconciler locked out). Per-secret disposition, decided from live evidence: harvest-live (state-coupled: DB URIs/passwords, flux deploy key, rustfs keys, peer-held tokens — read from running pods' env into root-only tmpfs 0600, user imports to KeePassXC `Athanor/OpenBao`, file shredded, NEVER chat/commits/memory), re-issue-live (Forgejo-side tokens re-created against the live service), fresh-safe ONLY where human-consumed with handoff (UI admin passwords, handed to the single user). Second hardcoded-credential finding: `mise/tasks/cluster/bao-seed-all:197-199` carries static RUNNER_UUID/TOKEN in git (same disease as the transit literal) — re-seed restores pairing for free, then ROTATE post-registration and externalize. Backup stays the CronJob (`bao operator raft snapshot save` is the documented primitive; snapshot-agent rejected; external DB stays rejected per ADR-033; Longhorn snaps complement only). Explicitly OUT: OpenBao values redesign, any other upgrade, Raft data surgery (both PVCs proven Bound), parked tracks' files, secret VALUES anywhere on record. Manual `kubectl` allowed ONLY to restore the secrets plane; every imperative logged. Key ceremonies never run blind.
**Reference:** `infrastructure/controllers/core/security/openbao/base/transit-deployment.yaml:84-90` (bootstrap: key create, autounseal policy, token create — prime suspect: transit lost state on reboot while main kept the old token); `helm-release.yaml:187` (`key_name = autounseal-key`); `external-secrets/base/security/cluster-secret-store-openbao.yaml` (store); `apps/forgejo-runner/base/namespace.yaml:19-22` (`restricted` — the lie) + `security/external-secret.yaml` (RUNNER_UUID/RUNNER_TOKEN refs, names only); ADR-033 (pre-upgrade Raft snapshot hook) + ADR-039 (Raft topology); headscale-system namespace (`baseline` precedent for workloads needing more than restricted).

## Step 0 — verify inputs (do NOT skip, read-only first)

1. Still broken the same way: `sts/openbao-openbao` 0/1 CrashLoop with the transit 403 tail; `deploy/openbao-transit` 1/1; ESO `openbao-store` NotReady; runner replicaset `FailedCreate` PSS events repeating.
2. Transit state: sealed? key `autounseal-key` present? token valid? (exec into transit pod with read-only vault commands; coordinate with user — never print tokens).
3. Transit storage PROVEN: both PVCs Bound (`data-openbao-openbao-0` 15Gi + `openbao-transit-pvc` 1Gi, `longhorn-strict-local`) — no data-loss evidence, suspect stays token/policy alignment, not missing data. Snapshot safety net COLD: `job/openbao-snapshot-backup-29789640` Running 0/1 for 45d, pod `Init:ImagePullBackOff` — no snapshots flowing (repaired in A0, verified in C).
4. Flux health: can Flux still reconcile (decides whether the PSS label fix lands via repo+reconcile or via logged manual `kubectl label` + converge).
5. PR #1 jobs still `Waiting` (expected — this fix is their unblocker; record as pre-proof).

If Step 0 shows OpenBao green (self-healed) or a DIFFERENT fatal, STOP and report instead of executing a stale plan.

## A0 — backup manifests repair (repo only, needs no cluster)

The job is 45d dead on `Init:ImagePullBackOff` — fix the manifest, verification comes live in C:
1. Pin the snapshotter image (today `openbao:latest` — banned by your own no-latest hardening and the likely pull failure; pin to the deployed `2.6.2` or newer verified tag, never floating).
2. AuthN/Z: confirm the `backup-executor` K8s-auth role + policy grant `snapshot save` (tofu `auth_kubernetes.tf` is the reference; names only).
3. Schedule LOCKED at `0 10 * * *` (manifest wins — node off overnight, guaranteed ON at 10:00, cron never backfills missed schedules; ADR-033 carries the dated amendment, no further debate in-track).
4. Add S3 retention pruning + failure alert (ntfy — a backup nobody watches is theater; RustFS bucket `athanor-backups/openbao/` is the destination).
5. Commit: `fix(openbao): repair snapshot backup manifests`.

## A — repair transit auth (live surgery, logged)

1. Smallest correct repair per Step 0: re-run the bootstrap alignment (re-create key/policy/token with the IDs main expects) OR restore from snapshot — chosen by evidence, never by habit. Raft data volumes are NEVER deleted.
2. Verify: openbao-0 leaves CrashLoop → 1/1; transit encrypt/decrypt round-trip OK; NO repo commit for this step (live state only) unless the bootstrap script itself is defective — then fix the script in repo as commit 1: `fix(openbao): survive transit restart without losing autounseal`.

## B — runner PSS label (repo fix, tiny)

1. `apps/forgejo-runner/base/namespace.yaml`: `enforce/warn: restricted` → `baseline` (headscale-system precedent; the runner mounts hostPath by design — restricted is false advertising). 4 lines, nothing else.
2. Land via Flux reconcile if healthy, else logged manual label + converge note.
3. Commit: `fix(ci): runner namespace baseline for hostPath socket`.

## C — prove the plane + document

1. ESO `openbao-store` Ready; `forgejo-runner-credentials` syncs (True, names only); runner pod Running AND registered in Forgejo (runners page/API shows it polling).
2. PR #1 jobs leave `Waiting` → run → green (the end-to-end acceptance — state it explicitly).
3. TIL: 3-layer cake (transit auth → ESO store → PSS), evidence lines, what was host-op vs repo-commit, unblock order for next time.
4. Commit: `docs(til): openbao transit 403 plus runner PSS unblock CI`.

## Acceptance criteria

- openbao 1/1 stable 10 min; transit round-trip OK; ESO store Ready; runner Running + registered.
- Fresh snapshot lands in `s3://athanor-backups/openbao/` post-repair (dated file, non-empty — a backup never observed is theater).
- PR #1 checks firing (green or honestly red on merit — `Waiting` forever is the only FAIL).
- Repo diff is ONLY the backup-manifest fix + namespace label (+ bootstrap script fix if proven defective, + ADR schedule line if manifest wins) and/or the TIL.
- Every manual command logged with output; zero secret values anywhere.
- Follow-ups (NOT this task): `openbao-ci` `runs-on: docker` label has no registered match (verify, then its own fix/); kernel unhold once fixed Cilium ≥ 1.20.2 lands; parked tracks proceed via tea PRs in pr-gate → headscale → grafana order.
