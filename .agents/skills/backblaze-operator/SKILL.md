---
name: backblaze-operator
description: >
  Trigger: backblaze, b2, b2 cloud storage, offsite bucket, b2 application key,
  b2_create_key, capabilities, deleteFiles, writeKeys, athanor-offsite-backups,
  keyID, applicationKey, mint a b2 key, 401 unauthorized on b2, 403 on delete.
  Operator knowledge for Backblaze B2 as this cluster's offsite leg: what B2 is
  and is not, the three-key custody model with the master-key trap first, the
  fact that the web UI cannot mint the delete-less key ADR-154 requires, the
  non-interactive rclone shape, and the read-only verification ladder. Use when
  a task touches the offsite bucket, a B2 key, or the `offsite-mirror` workload.
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# Backblaze B2 operator

B2 is where `athanor-backups` survives a cluster that no longer exists. This
skill owns the **provider side** of that leg: what the product is, how a key is
minted and held, and how a run is proven. It never re-decides rules.

| Question | Home |
| --- | --- |
| Destination, region, key custody, retention N=7, Object Lock verdict | `docs/adr/154-backblaze-b2-as-offsite-destination.md` (d1–d6) |
| Binding rules T1–T12, destructive-verb blast radius, byte arithmetic | `docs/conventions/cloud-storage-transport.md` |
| Running the transfer and reading its exit code | `.agents/skills/rclone-transport/SKILL.md` |
| Where the payload lives and how it is seeded | `docs/conventions/external-secrets-contract.md` (ADR-088) |
| What this skill answers | what B2 is here, which key may exist, how to mint it, how to prove the leg |

## 1. What B2 is, and the exact role it plays here

**B2 Cloud Storage** is object storage with an S3-compatible API *and* a native
API (`b2_authorize_account`, `b2_list_buckets`, `b2_create_key`, …). Two facts
matter more than the marketing: it sells **per-capability application keys**
(ADR-154 d3), and it is priced per stored byte with egress free to 3× average
stored.

| Question | Answer here |
| --- | --- |
| Product | **B2 Cloud Storage** — the object product. *Computer Backup* is an endpoint agent for Macs/PCs, has no object API and cannot be driven by rclone or a CronJob (ADR-154 d1) |
| Role in this cluster | the **offsite leg of `athanor-backups`**: a dated-prefix copy of one backup bucket's output, nothing more |
| Is it a backup lane? | **no.** It replicates a lane's *output*; it never becomes a restore authority and never makes a workload "covered" (transport T1, §6) |
| Bucket | `athanor-offsite-backups` — `athanor-offsite-<source-bucket>`; a second bucket needs a different retention, key custody or source bucket (S1) |
| Account region | **EU Central (Amsterdam)**, chosen at account creation and **not changeable** — a wrong choice is a new account and a re-mirror (ADR-154 d2) |
| Encryption | provider default server-side; the control is the producer's own encryption before upload (d6) |
| Object Lock | **disabled** by decision (d4). Append-only is carried by the credential, not by the provider |
| Workload | `apps/backup/offsite-mirror/` — one `batch/v1` CronJob, dated prefix `YYYY-MM-DD/`, N=7 |

Bucket state that lives in the console and not in git: the bucket itself, the
region, Object Lock (one-way, must stay off), and every application key. Nothing
in this repo can create them, so record what you changed and when.

## 2. The key model — the master-key trap comes first

**A master key is the account.** It carries `deleteFiles`, `deleteBuckets` and
`writeKeys`: it can destroy history, delete the bucket, and **mint new keys of
any scope**. Anything holding a master key can silently give itself the
pruner key, so a master key inside the cluster makes every other control in
this skill decorative. It is used **once**, by a human, to mint — and never
enters OpenBao, a pod, or a shell that a workload shares.

| Key | Capabilities | Custody | Lifetime |
| --- | --- | --- | --- |
| **master** | everything, including `deleteFiles`, `deleteBuckets`, `writeKeys` | the account owner, at the provider | used once per mint; never stored in the cluster |
| **mirror** | `listFiles`, `readFiles`, `writeFiles` — **no `deleteFiles`** | OpenBao → ExternalSecret → CronJob, as `RCLONE_CONFIG_ATHANOR_B2_{ACCOUNT,KEY}` | rotates by re-minting and re-seeding |
| **pruner** | mirror + `deleteFiles` | human-held, outside the cluster | used for retention (N=7) runs only |

Why the mirror key is the design rather than one of its settings: the transport
wrapper refuses the destructive verbs in code, but a wrapper is a *guard* that
dies with the process, while the key survives in OpenBao and in a pod's
environment. A workload that can delete can call the API directly, wrapper or
no wrapper (transport T3, §4; ADR-154 d3 calls this the most important line in
the ADR). The 31-verb allowlist is the second layer, never the first.

**The trap that already happened once:** a UI-created "Read and Write" key is
not a read-write-and-nothing-else key. See §3.

## 3. The web UI cannot mint the key this design needs

Observed 2026-11-26: choosing **Read and Write** in the Backblaze UI yields
nineteen capabilities — `deleteFiles, listAllBucketNames, listBuckets,
listFiles, readBucketEncryption, readBucketLifecycleRules, readBucketLogging,
readBucketNotifications, readBucketReplications, readBuckets, readFiles,
shareFiles, writeBucketEncryption, writeBucketLifecycleRules,
writeBucketLogging, writeBucketNotifications, writeBucketReplications,
writeBuckets, writeFiles`. `deleteFiles` is in that list, which voids ADR-154
d3 by itself.

The UI offers only *Read Only* / *Read and Write* / *Write Only*, so it cannot
express the required key at all:

| UI choice | What it gives | Verdict |
| --- | --- | --- |
| Read Only | no `writeFiles` | cannot write |
| Read and Write | `writeFiles` **and `deleteFiles`** | voids d3 outright |
| Write Only | no `readFiles` | the verification ladder cannot read the destination |

**The only correct route is the B2 native API:** `b2_authorize_account` →
`b2_list_buckets` → `b2_create_key` with an explicit `capabilities` array. The
array to demand, exactly:

```json
["listFiles","readFiles","writeFiles"]
```

`deleteFiles` and `writeKeys` must never appear in it (`deleteBuckets` is the
same class of escape, one level up). A key that can delete is not append-only;
a key that can mint keys is a master key with extra steps.

## 4. Mint it: `scripts/backblaze-mint-key.sh`

```bash
# the master pair arrives on stdin as TWO LINES: keyID, then applicationKey
printf '%s\n%s\n' "$B2_MASTER_KEY_ID" "$B2_MASTER_APP_KEY" \
  | bash scripts/backblaze-mint-key.sh --bucket athanor-offsite-backups

# see exactly what would be sent, send nothing, write nothing
bash scripts/backblaze-mint-key.sh --dry-run --bucket athanor-offsite-backups
```

| Fact | Detail |
| --- | --- |
| Master pair handling | stdin only — never a file, an argument or an environment variable; it cannot appear in a process list |
| Bucket resolution | `--bucket` is resolved to its `bucketId` by exact name; absent or ambiguous is an error, never a guess |
| Capabilities | fixed in the script; **there is deliberately no flag to change them**, because a caller-supplied capability set is the trap |
| Post-mint check | the `b2_create_key` response is inspected: a key carrying `deleteFiles`, `writeKeys` or `deleteBuckets`, or missing one of the three, is refused before anything is written |
| Output | `--out-dir` (default `/tmp`) → `offsite-key-id` and `offsite-app-key`, mode `0600`, no trailing newline; an existing pair is never overwritten |
| Printed | the last 4 characters of the minted key ID and the two paths — **never a value** |
| Network | `api.backblazeb2.com` for authorization, then the cluster host it returns (`api00N.backblazeb2.com`, validated against `*.backblazeb2.com`). Nothing else |
| Failure | any non-2xx prints B2's own `code`/`message` and exits non-zero with **no** partial files |
| Exit | `0` minted; `1` API refused / bucket unresolved / capabilities wrong; `2` usage; `127` `curl` or `base64` missing |

The script needs `curl` and `base64` and nothing else — no `jq`, no Python, no
SDK. Run it, seed the pair (§5), then shred both files.
*Unverified:* the mint has not yet been executed against the live account —
until a real run is recorded, treat §4 as the specified shape, not an observed
one.

## 5. Where `keyID` and `applicationKey` come from, and why one chance

- Both halves live in the Backblaze console under the account's **Application
  Keys** section: the master key is the row the account was created with
  (labelled *Master Application Key* when last read), and every other row is a
  scoped key with its own ID and capability list. Console wording drifts — read
  the capability list, not the label.
- An **application key value is displayed once**, at creation. There is no
  "view it again": a lost application key is recovered only by creating a new
  key and deleting the old one — which for the mirror key means a new mint and a
  re-seed (§4), and for the master key means recreating the master key from the
  account.
- The master pair is therefore read from the owner's custody into one process,
  piped into §4, and never written anywhere except, briefly, that process's
  memory.
- The **minted** pair lands in `0600` files under `--out-dir`, which exists only
  to let the contract ceremony read it (ADR-088): seed `key_id` and `app_key`
  into the `k8s/offsite-mirror/offsite-mirror` payload, then shred both files.
  From then on the values live in OpenBao and in the pod's environment, never in
  a manifest, a log or a transcript.
- `apps/backup/offsite-mirror/base/external-secret.yaml` projects them as
  `keyID` / `appKey`. Its `refreshInterval` means a re-seed converges within one
  hour without touching the workload — and a Secret-reference change still needs
  a pod born after it.

## 6. The non-interactive runtime shape

The mirror runs the transport wrapper with the remote configured entirely from
the environment (T10; the general rule and its naming pitfalls are in
`.agents/skills/rclone-transport/SKILL.md` §1 — read it there). The four
variables this leg sets:

| Variable | Value here | Why it matters |
| --- | --- | --- |
| `RCLONE_CONFIG_ATHANOR_B2_TYPE` | `b2` | the **native** B2 backend, not S3 (ADR-154 d6); no `_ENDPOINT` needed — the native backend discovers the cluster host at authorization time |
| `RCLONE_CONFIG_ATHANOR_B2_ACCOUNT` | the minted key ID, from the Secret key `keyID` | the account key ID, not the account email |
| `RCLONE_CONFIG_ATHANOR_B2_KEY` | the minted application key, from `appKey` | the secret half |
| `RCLONE_CONFIG_ATHANOR_B2_HARD_DELETE` | `false` | `--b2-hard-delete` is banned (ADR-154 d4): a delete must hide a version, not destroy it. Declared explicitly so a rclone default change cannot silently re-enable destruction |

Two operational consequences that surprise people:

- rclone **caches a B2 authorization token in its config file** and rewrites
  that file (write-temp-then-rename). The path in `CLOUD_TRANSPORT_CONFIG` must
  therefore be writable, which is why the CronJob points at an `emptyDir` and
  not at a read-only Secret mount. Credentials are not in that file.
- The remote name is letters/digits/underscore only (`athanor_b2` on purpose).
  `-` and `.` are not translated by rclone, so a prettier name is a name that
  cannot be exported.

## 7. The read-only verification ladder

Every rung runs through `scripts/cloud-transport.sh` (allowlist + injected
flags) and reads only. Rungs 0, 1 and 1b are the transport convention's T6/T7
pair; rung 2 is ADR-154's credential check, and it is a different kind of
measurement — it tests the control, not the data.

| Rung | How | What it proves |
| --- | --- | --- |
| 0 — liveness | `lsjson`/`size` on `athanor_b2:athanor-offsite-backups/<YYYY-MM-DD>/` and compare the newest object's age to the freshness window | the leg moved bytes recently. A stopped mirror reports nothing, and silence is a failure |
| 1 — hashes | `check --one-way <source> <dst prefix>` | every source object exists at the destination with a matching hash |
| 1b — bytes | `check --one-way --download …` (quarterly, and before any deletion) | the provider returns the bytes it accepted; the only rung that catches bit rot |
| 2 — **capability** | attempt a delete with the **mirror** key and expect **refusal** | the key really is delete-less. This is ADR-154's stated credential check, and the only rung that tests the control rather than the data |

Rung 2 is the one people skip, and the wrapper cannot produce it: `delete` exits
64 before rclone reaches the network, so the refusal observed would be the
wrapper's, not B2's. The honest shape is one human-authorized API operation with
the mirror key — a real delete (`b2_delete_file_version`, or S3 `DeleteObject`)
against a **throwaway object inside a dated prefix**, expecting refusal
(`401`/`403 unauthorized`). Do NOT use `b2_hide_file` as the probe: the vendor
capability page lists it under **`writeFiles` only**, so the delete-less mirror
key returns 200 and a refusal-probe built on it reads as a failed credential.
A hide is a recoverable version state, not a destruction (`--b2-hard-delete`
stays off) — but it proves nothing about the key. Record the status code,
and never retry it to "make sure".

*Unverified:* rungs 0–2 have not been run against the live bucket yet — the leg
exists and is unproven, and saying otherwise would be the false clean this whole
design is built to avoid.

## 8. Failure fingerprints

| Symptom | Meaning | Action |
| --- | --- | --- |
| `401 unauthorized` on a call the design expects to work | the key lacks a capability it needs (a UI "Write Only" key has no `readFiles`), or the key ID / secret half is wrong | read the key's capability list at the provider; re-mint through §4 rather than widening a key in the UI |
| **`401`/`403` on a delete attempt** | **the key is correct** — this is rung 2 passing, not a bug | record it as evidence and stop |
| `--b2-hard-delete` appears in an argv, a manifest or a suggestion | someone is about to turn a hide into destruction (d4 bans it) | remove it; a delete must stay reversible |
| A "deleted" object still counts in `size` / `about` | B2 **hides** versions instead of destroying them — the bytes are still billed | that is the undo window working. Emptying hidden versions is `rclone cleanup`, which is refused (T11), and a human console/pruner action by design |
| A mint fails with an authorization error (`unauthorized`) | the key used to mint has no `writeKeys` — a bucket-scoped key cannot mint | mint with the master key (§2). Never add `writeKeys` to a scoped key |
| `expired_auth_token` / `bad_auth_token` mid-run | rclone's cached B2 authorization token aged out or the config path is not writable, so the refresh could not persist | check `CLOUD_TRANSPORT_CONFIG` is on a writable mount; rclone re-authorizes on the next call |
| exit **9** from the run | nothing transferred (`--error-on-no-transfer`) | read the source path — see `.agents/skills/rclone-transport/SKILL.md` §5 for the exit-code table; do not "fix" it by deleting the destination |
| A brand-new account whose bucket lives in the wrong region | the region is chosen at account creation and cannot be changed (d2) | new account, re-mirror. Not a setting |

## 9. Never do this

- **Never put a master key in the cluster** — not in OpenBao, not in a Secret,
  not in an ad-hoc pod, not "just for a minute". Its `writeKeys` makes every
  other control revocable by whoever holds it.
- **Never mint the mirror key in the web UI.** "Read and Write" is
  delete-capable; "Write Only" cannot be verified. §3 is the whole reason this
  skill exists.
- **Never widen a key to fix a failure.** A 401 names a missing capability;
  the answer is the three-capability array, not `deleteFiles`.
- **Never print, log, commit or paste a key**, and never let one transit a
  transcript — including the "harmless" key ID, which is printed only as its
  last 4 characters for that reason.
- **Never let the pruner key near the workload**, and never run a retention
  deletion from a pod.
- **Never enable Object Lock** (one-way, irreversible, d4) and never add a
  lifecycle delete rule to "keep costs down" — an automatic deletion nobody
  reviews is the failure this design removes.
- **Never treat a `copy` exit 0 as a verified leg.** The ladder in §7 is the
  definition.

## 10. Evidence to return

Per operation: which key was used and its capability list (read back, not
remembered), the bucket and the dated prefix, the rung that ran (0, 1, 1b or 2)
and its date, the status code and B2 `code` when the API refused something, and
the byte movement (`size` before/after) on a first run. Never a key value, never
"probably fine".

## References

- `docs/adr/154-backblaze-b2-as-offsite-destination.md` — d1–d6: destination,
  region, the two-key model, no Object Lock, N=7, native backend
- `docs/conventions/cloud-storage-transport.md` — T1–T12, §4 (capability >
  wrapper > flag), §7 backend matrix
- `.agents/skills/rclone-transport/SKILL.md` — the transport procedure, env-var
  remote shape, exit-code table
- `apps/backup/offsite-mirror/base/` — the CronJob, the ExternalSecret, the
  NetworkPolicy that allows only `*.backblazeb2.com`
- `scripts/backblaze-mint-key.sh` — the mint, and its capability array (SSOT)
- `docs/conventions/external-secrets-contract.md` — where the minted pair is
  seeded and how it reaches the pod
- Upstream: <https://www.backblaze.com/docs/cloud-storage-application-keys>,
  <https://www.backblaze.com/apidocs/introduction-to-the-b2-native-api>
