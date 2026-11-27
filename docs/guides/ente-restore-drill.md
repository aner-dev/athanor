# Ente restore drill — executable procedure

Runbook for the gate in [ente-backup-strategy.md](ente-backup-strategy.md) §Restore-drill gate.
A backup is a hypothesis; this drill is the experiment that turns it into a fact.

**Rules that bind this procedure**

- The live namespace `ente` is **read-only** here. Everything restorable happens in `ente-drill`.
- No secret value is ever printed or copied. The scratch namespace projects its own `ExternalSecret`
  from the same OpenBao path (ADR-088), exactly like the workload does.
- The drill needs a **named owner and a date before it starts** (human decision). Its product is a
  written record of observed outputs; an undocumented drill does not pass.
- A partial drill is recorded as `partial`. There is no partial green.
- Budget: 45–75 minutes the first time.

## Environment facts this procedure depends on

| Fact | Value | Where it comes from |
| --- | --- | --- |
| DB backups | Barman → `s3://athanor-backups/ente/` | `apps/ente/base/storage/cluster-postgresql.yaml` |
| Barman endpoint | `http://rustfs.rustfs.svc.cluster.local:9000` (in-cluster, no TLS) | same file, `endpointURL` |
| PITR window | `retentionPolicy: 30d` | same file |
| Base backup | daily 10:00 (`ente-db-daily-backup`) | `apps/ente/base/storage/scheduledbackup.yaml` |
| Objects | `athanor-vault` bucket on the `rustfs-data` PVC | ADR-047:16 |
| Object backups | **none** — no Velero schedule includes namespace `rustfs` | measured; see §Known gap |

## Known gap — read before trusting any result

There is **no backup of the object plane**. `media-canonical-daily` includes only namespace
`media`; `headscale-daily-file-offsite` covers headscale. Nothing schedules `rustfs`, so a lost PVC
or a deleted photo cannot be restored from any lane in this cluster.

A drill that passes stages 1–4 and stops there proves the *DB* recovers against **today's** bucket.
It does not prove photo durability. Record that in the verdict instead of letting a green stage 4
stand in for a guarantee it does not carry.

## Stage 0 — Choose the target and freeze the object generation

Pick a timestamp at least 15 minutes old (WAL must have been archived past it) and inside the 30-day
window. Record it, plus the amount of time since the last base backup: a restore far from a base
backup replays more WAL and takes longer.

```sh
TARGET="2026-11-26 12:00:00+00"          # owner picks this
printf '%s\n' "$TARGET"

# Object generation snapshot: counts per prefix at the chosen moment.
kubectl -n rustfs port-forward svc/rustfs 9000:9000 >/tmp/pf.log 2>&1 &
sleep 4
rc object list athanor/athanor-vault | tee /tmp/drill-objects-before.txt | wc -l
rc object list athanor/athanor-vault | wc -l > /tmp/drill-object-count.txt
```

Keep `/tmp/drill-object-count.txt` — stage 4 compares against it.

## Stage 1 — Scratch namespace with its own projected credentials

```sh
kubectl create namespace ente-drill
kubectl label namespace ente-drill \
  athanor.io/network-zone=apps \
  trust.athanor.io/root-ca=true \
  pod-security.kubernetes.io/enforce=restricted \
  --overwrite
```

Project the barman credentials from OpenBao the same way the workload does — never by copying a
`Secret` object, which would print its values. Author an `ExternalSecret` in `ente-drill` against the
`secret/data/k8s/ente/ente` path following
[external-secrets-contract.md](../conventions/external-secrets-contract.md), name it `ente-db`, and
wait for `SecretSynced=True`:

```sh
kubectl -n ente-drill get externalsecret ente-db -o custom-columns='NAME:.metadata.name,STATUS:.status.conditions[0].reason'
```

## Stage 2 — Restore the DB to the target time

Declarative, reproducible, and reviewable — no ad-hoc CLI state. Create
`/tmp/ente-drill-cluster.yaml`:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: ente-db-drill
  namespace: ente-drill
spec:
  instances: 1
  imageName: ""                        # copy spec.imageName from the live cluster verbatim
  storage:
    size: 5Gi
    storageClass: longhorn-strict-local
  externalClusters:
    - name: ente-db-source
      barmanObjectStore:
        destinationPath: "s3://athanor-backups/ente/"
        endpointURL: "http://rustfs.rustfs.svc.cluster.local:9000"
        s3Credentials:
          accessKeyId:
            name: ente-db
            key: AWS_ACCESS_KEY_ID
          secretAccessKey:
            name: ente-db
            key: AWS_SECRET_ACCESS_KEY
  bootstrap:
    recovery:
      source: ente-db-source
      recoveryTarget:
        targetTime: "2026-11-26 12:00:00+00"   # the TARGET from stage 0
```

Take `imageName` from the live object rather than typing it: `kubectl -n ente get cluster ente-db -o jsonpath='{.spec.imageName}'`.

```sh
kubectl apply -f /tmp/ente-drill-cluster.yaml
kubectl -n ente-drill wait --for=condition=Ready cluster/ente-db-drill --timeout=20m
kubectl -n ente-drill get cluster ente-db-drill \
  -o custom-columns='NAME:.metadata.name,READY:.status.readyInstances,PHASE:.status.phase'
```

A `Cluster` that reports Ready has replayed WAL to `targetTime`. That alone is **not** the gate.

## Stage 3 — Prove the relational plane, keys included

The point of this stage is not "the database opened". It is that the rows that make decryption
possible survived.

```sh
kubectl -n ente-drill exec ente-db-drill-1 -- psql -U postgres -d ente_db -c "
  select
    (select count(*) from users)       as users,
    (select count(*) from files)       as files,
    (select count(*) from collections) as collections,
    (select count(*) from object_keys) as object_keys;
"
```

Then the columns that are easy to lose and impossible to rebuild:

```sh
kubectl -n ente-drill exec ente-db-drill-1 -- psql -U postgres -d ente_db -c "
  select user_id,
         length(key_encryption) as key_enc_len,
         left(key_hash, 6)       as key_hash_prefix,
         length(public_key)      as pubkey_len
  from users;
"
```

`key_enc_len` and `pubkey_len` must be non-zero, and `key_encryption` must decode — a restored row
whose key material is empty is a user locked out of their own photos. Compare against the live
namespace (same query, `-n ente`) rather than trusting an absolute number.

## Stage 4 — Reconcile the DB against the object generation

Every `object_keys` row must have a reachable object at the generation you froze in stage 0.

```sh
kubectl -n ente-drill exec ente-db-drill-1 -- psql -U postgres -d ente_db -tAc "
  select count(*) from object_keys;
"

# Objects present now, through the same bucket the workload uses.
kubectl -n rustfs port-forward svc/rustfs 9000:9000 >/tmp/pf.log 2>&1 &
sleep 4
rc object list athanor/athanor-vault | wc -l
```

Three outcomes, and they mean different things:

| Observation | Verdict |
| --- | --- |
| DB key count ≤ objects listed, and no `Head` fails | Consistent — continue |
| DB rows exceed objects | **Orphans**: photos referenced and gone. Record the exact object keys |
| Objects exceed DB rows | Expected after deletions; harmless |

The count comparison is coarse on purpose: it is the cheap first filter. Spot-check two or three
specific keys with a `Head` before claiming consistency.

## Stage 5 — The only step that matters: a human opens a photo

Stages 1–4 prove plumbing. This proves the outcome.

1. Run a Museum pointed at the restored DB, on a temporary hostname, so the client can reach it:

   ```sh
   # Temporary route; keep it out of git, it exists for the drill only.
   # ente-drill.athanor.local -> Service in ente-drill (museum, restored DB)
   ```

   Museum needs the same three things the workload needed: `SSL_CERT_FILE` with the house CA,
   `ENTE_S3_*` pointing at `https://s3.athanor.local`, and the `key_encryption`/`key_hash` values
   present in the restored rows.

2. Open the Ente desktop client, point it at the drill endpoint, sign in with the owner account and
   **open a known photo**. The client downloads the ciphertext and decrypts it locally with the
   master key — this is the only check that covers DB, keys, objects and configuration together.

3. Record: photo visible / photo broken / cannot sign in. A broken photo with complete rows is the
   most valuable failure this drill can produce, because it names the gap that a row count hides.

## Stage 6 — Record and clean up

Write the record into the feature doc's Log with, at minimum:

- owner and date the drill ran, and the `targetTime`;
- the stage 0 object count and the stage 4 observation, verbatim;
- the stage 5 human verdict in the owner's words;
- every deviation from this procedure, and why.

Then remove the scratch namespace — it holds a full copy of the DB and is not a backup:

```sh
kubectl delete namespace ente-drill
```

Deleting `ente-drill` is agent-owned: this procedure created it, and only it. Never delete `ente`.

## What a passing run proves — and what it does not

| Proves | Does not prove |
| --- | --- |
| Barman backups are readable and PITR works to a chosen second | That photos survive losing the `rustfs-data` PVC |
| `key_encryption`/`key_hash` survive the restore | That a deleted photo can be recovered |
| The object generation matches the restored rows today | Any RPO on the object plane, because no lane covers it |
| A human can open their own photo after a restore | Anything about the phone or a second user |

The second column is the honest boundary. Closing it is a separate decision with its own lane
(`docs/conventions/backup-lanes.md`), not a longer drill.
