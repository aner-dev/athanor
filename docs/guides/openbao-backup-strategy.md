# OpenBao backup strategy

OpenBao is the one component in this cluster whose backup lane is **not** the
cluster standard, and the reason is mechanical: its state is a live Raft log, so a
crash-consistent volume copy is the wrong artefact, and its ability to *open* that
artefact depends on a second OpenBao instance. This page records the whole chain,
what each piece protects, how a restore actually works, and what is still missing.

Deciding ADR: [ADR-150](../adr/150-openbao-backup-lane.md). Storage and pre-upgrade
rationale: [ADR-033](../adr/033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md)
(Accepted).

## 1. The three pieces

| Layer | Object | Protects | Lane | Failure domain |
| --- | --- | --- | --- | --- |
| **Main state** | `data-openbao-openbao-0` 15Gi, `longhorn-strict-local`, integrated **Raft** | KV records, PKI, auth methods, policies, tokens | **`openbao-snapshot-backup`** CronJob, `0 10 * * *`: `bao operator raft snapshot save` → share volume → `aws-cli` upload | RustFS bucket (see §4 for the buttoned-up direction) |
| **Seal** | `openbao-transit-pvc` 1Gi, Longhorn | the transit engine holding `autounseal-key` | Longhorn `RecurringJob` group `openbao-transit` (daily snapshot + weekly S3) | **crash-consistent volume copy** |
| **Out-of-band material** | `openbao-transit-token` (tofu-managed) and `openbao-auto-unseal` (`unseal-key`) | the credentials that make the seal work | Kubernetes Secret, seeded outside GitOps | not in any snapshot |

The seal is **transit auto-unseal against a separate in-cluster instance**:
`seal "transit" { address = "http://openbao-transit-svc.openbao.svc.cluster.local:8200",
mount_path = "transit/", key_name = "autounseal-key" }`
(`infrastructure/controllers/core/security/openbao/base/helm-release.yaml:189-193`).
`openbao-transit` is its own Deployment with its own PVC — not a mode of the main
pod.

## 2. Why not Velero + Kopia here

A Raft snapshot is **application-consistent**: the server serialises the state
while serving, so the artefact is a coherent point in time. A volume-level copy of
a live Raft/BoltDB directory captures pages mid-write — the manifest's own header
says so, and that is why the main PVC deliberately carries **no**
`recurring-job-group.longhorn.io` label.

That is also why Velero must not adopt this volume: `backup-lanes.md` R2 forbids
one byte in two lanes, and R3 says a same-failure-domain copy is rollback, not
backup. Adding Kopia would give a second, *worse* copy of the same bytes and a
second thing that can disagree with reality during a restore.

The rule this case establishes: **an application with its own consistency-preserving
export keeps it.** OpenBao exports; Longhorn cannot ask it to.

## 3. What a snapshot does NOT contain

Three things are outside the snapshot, and a restore that ignores them produces a
decrypted-looking file that no server will accept:

1. **The unseal material.** The restore path verifies that the snapshot's key
   material matches the target's Shamir or auto-unseal configuration
   (`docs.kubebao.org/docs/operate/restore/`). `-force` exists precisely to skip
   that check (`openbao.org/docs/api/system/storage/raft/`).
2. **The transit engine's own state.** `autounseal-key` lives in
   `openbao-transit`'s storage. If that instance is lost, the snapshot cannot be
   unwrapped by the surviving cluster — the seal must be rebuilt and the restore
   forced, which is the degraded path.
3. **Everything the token grants.** `openbao-transit-token` is seeded by tofu, not
   by Flux, so a from-zero rebuild needs that ceremony, not a manifest.

## 4. Restore procedure (the one that must be drilled)

1. Bring up `openbao-transit` first and confirm `autounseal-key` exists at
   `transit/` — nothing else can start without it.
2. Provision the main pod with an **empty** Raft volume (a restored snapshot is
   applied to a running, unsealed voter, not to a pre-seeded directory).
3. `bao operator raft snapshot restore <file>` **against the active node**, no
   redirects; add `-force` only if the seal material provably differs.
4. Verify by reading a known path (a KV value and a CA certificate), not by
   "the pod is Ready".
5. Record the drill here with a date. **No drill is on record yet** — which is the
   largest single gap in this strategy.

## 5. Measured state (2026-11-25, live)

- `openbao-snapshot-backup`: CronJob age 96d, `0 10 * * *`, last schedule 4h2m ago;
  the three most recent Jobs **Complete**.
- Two Jobs sit **`Failed` at 16d**, and the manifest documents an earlier
  `ImagePullBackOff` that went unnoticed for 24 days.
- **Nothing alerts** on "snapshot CronJob has not succeeded in N days". The Velero
  plane has the same hole (R7 in `backup-lanes.md`); here it already fired twice.
- `openbao-transit-pvc` is in the `openbao-transit` Longhorn group (verified live:
  label `recurring-job-group.longhorn.io/openbao-transit=enabled`); the main Raft
  PVC is in none, by design.

## 6. Documentation drift found and corrected

The OpenBao README claimed a `base/storage/job-pre-upgrade-hook.yaml`
("unskippable Deployment Gate", Helm `pre-upgrade` hook). **That file does not
exist** in the tree, and the schedule it documented (`0 3 * * *`) is `0 10 * * *`
in the manifest. A claimed gate that is not there is the same defect class as a
green job that snapshots nothing — declared protection, absent mechanism. Corrected
in the same change as this page; whether to *implement* the pre-upgrade gate is
ADR-150's decision, not a docs fix.

## 7. Open items

1. Record a **restore drill** (§4) — the only proof this strategy works.
2. Add the **"no successful snapshot in N days"** alert (same rule as R7).
3. State the **bucket and retention** for the snapshots in this page once
   confirmed from the CronJob's upload target, and confirm whether RustFS
   lifecycle rules expire them.
4. Decide the **pre-upgrade gate**: implement the hook the README promised, or drop
   the claim from ADR-033's consequences.

## References

- [ADR-150](../adr/150-openbao-backup-lane.md) — the decision this page implements
- [ADR-033](../adr/033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md) — integrated Raft + pre-upgrade lifecycle gate
- `infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml` — the lane
- `infrastructure/controllers/core/security/openbao/base/storage/recurring-jobs-transit.yaml` — the seal's lane
- `docs/conventions/backup-lanes.md` — R1-R10, the cluster-wide rules this case is the documented exception to
- Upstream: `openbao.org/docs/commands/operator/raft/`, `openbao.org/docs/api/system/storage/raft/`, `openbao.org/docs/configuration/seal/transit`
