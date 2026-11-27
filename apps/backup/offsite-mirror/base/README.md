# offsite-mirror — `athanor-backups` to Backblaze B2, nightly, dated prefixes

The first working offsite leg. One `batch/v1` CronJob copies the
`athanor-backups` bucket to the B2 bucket `athanor-offsite-backups` under a
dated prefix (`YYYY-MM-DD/`), through the repo's transport wrapper. It owns no
byte: it replicates the **output** of the backup plane and never becomes a
restore authority (T1) and never counts as a workload's backup coverage (§6 of
the transport standard).

| Question | Owner |
| --- | --- |
| T1–T12, blast radius, byte arithmetic | `docs/conventions/cloud-storage-transport.md` |
| Destination, region, key custody, N=7 | `docs/adr/154-backblaze-b2-as-offsite-destination.md` |
| Spec (S3 credential shape, S4 the job) | `odd/tasks/offsite-mirror.md` |
| Procedure | `.agents/skills/rclone-transport/SKILL.md` |
| What this README answers | why these manifests are raw, and what they deliberately do not do |

## Why raw manifests (ADR-113)

`# vehicle: raw` — the allowed raw class is "CronJob/static-route with a
recorded reason", and this is exactly that: one pod spec, no Service, no
route, no chart-managed object for the **job**, and **no volume of any kind**
beyond the emptyDirs the two-image split requires. app-template would add a
HelmRelease and a second OCI digest pin for a workload the manifest already
describes completely.

The one exception is the B2 leg's transport: `helm-release-gost.yaml` (chartless
app-template) runs an in-namespace gost forward proxy, because `toFQDNs` has no
working vehicle on this cluster and the `b2` backend's host set is not
statically enumerable — see "Two first-run signatures" below.

## Why two images in one pod

`scripts/cloud-transport.sh` is **bash** (arrays, `${@:2}`), and the official
`rclone/rclone` image is Alpine with busybox ash only. So:

- `initContainers[seed-rclone]` — official `rclone/rclone`, pinned by digest,
  copies its statically linked binary into a shared emptyDir;
- `containers[mirror]` — official `bash:5.2`, pinned by digest, runs the
  wrapper from a ConfigMap generated out of `scripts/cloud-transport.sh`.

Both the enforcement point and the transport binary therefore come from a
pinned, official source, and no copy of the wrapper lives in this tree.

## What it must never do

- **Never `sync`.** The wrapper's allowlist refuses it (T11) and this is the
  reason the dated prefix exists: a mirror that matches the destination
  destroys the previous good copy first (T5).
- **Never delete.** The mirror key has `listFiles`, `readFiles`, `writeFiles`
  and **no** `deleteFiles` (ADR-154 d3); the pruner key that can delete never
  enters the cluster. Retention (N=7) is therefore **not implemented here** —
  it is a human run with the human-held pruner key.
- **Never accept a silent empty run.** `--error-on-no-transfer` (exit 9) and
  `--max-transfer` are injected; `backoffLimit: 1` leaves a persistent failure
  red instead of retrying forever.
- **Never carry a credential in git.** Both key pairs are projected by ESO
  from OpenBao (ADR-088) and arrive as `RCLONE_CONFIG_*` environment variables
  (T10): the B2 mirror pair (`k8s/offsite-mirror/offsite-mirror`) and the
  RustFS source pair (`k8s/rustfs/rustfs`, the payload the cluster already
  uses). The B2 mirror key has no `deleteFiles`; the RustFS pair is the
  server's own — see the least-privilege gap below.

## Preconditions before it can run (declared, not implied)

1. The payloads `k8s/offsite-mirror/offsite-mirror` (B2 mirror key pair,
   minted with `listFiles`/`readFiles`/`writeFiles` and **no** `deleteFiles`
   per ADR-154 d3) and `k8s/rustfs/rustfs` (the RustFS S3 key pair, already
   live for the OpenBao backup CronJob) exist in OpenBao. The first lands
   through `mise run contract:apply` with the proposal at
   `/tmp/offsite-mirror-contract-proposal.yaml`; the second needs no new
   ceremony. `external-secret.yaml` is in `resources:` now (ACTIVATED
   2026-11-26, kustomization.yaml).
2. `scripts/kustomization.yaml` exists and generates the
   `cloud-transport-script` ConfigMap (see the note in `kustomization.yaml`).
3. The app is listed in `apps/kustomization.yaml` — a merged `apps/<name>/`
   directory deploys nothing on its own.
4. The namespace carries `athanor.io/s3-client: "true"` and the pod carries
   `athanor.io/requires-s3: "true"`. Both halves are required: the pair is what
   `ccnp-rustfs-s3-access` (egress) and `ccnp-rustfs-s3-ingress-contract`
   (RustFS accepting a cluster client — its ingress is default-deny) select on.
   Without the pod half the run dies at the server, not at the policy.
5. `odd/tasks/offsite-mirror.md` S6 (the miniflux WAL defect) is diagnosed:
   mirroring 3.8 GB of WAL before it is understood exports the defect with a
   week of history. A test run against a small prefix is allowed before that.

## Why the RustFS data volume was abandoned

The first manifest mounted the `rustfs-data` PVC read-only and copied
`/data/athanor-backups` file-for-file. The first run (2026-11-26,
`offsite-mirror-first-run-c5cxt`) never scheduled:

```text
0/1 nodes are available: persistentvolumeclaim "rustfs-data" not found
```

**A PVC is namespaced.** `rustfs-data` belongs to namespace `rustfs`; a pod in
`offsite-mirror` can never mount it, and no flag or option makes it possible.
That alone was fatal.

The second error would have survived a fix to the first, and that is why the
design was replaced rather than repaired: `/data/athanor-backups` is RustFS's
**on-disk layout** — per-object data plus the server's own metadata sidecars —
so a dated prefix would have been a copy of a filesystem, not of a bucket. It
would only have been readable by putting it back into a RustFS data volume, and
it bypassed the object layer every producer and every restore path already
speaks.

The mirror now reads the same bytes through the **S3 API** (`rustfs` remote →
`http://rustfs.rustfs.svc.cluster.local:9000`, bucket `athanor-backups`) and
writes them to B2. No volume is involved, no cross-namespace claim is needed,
and the pod keeps a read-only root filesystem and a non-root UID.

## Two first-run signatures (2026-11-26, `offsite-mirror-run-2-7fkzw`)

The first real run after activation produced two independent failures, one per
container. Both are documented here because each reads as something it is not.

### 1. `Init:OOMKilled` on the seeder — a file copy that needs its file size

```text
offsite-mirror-run-2-7fkzw   0/1   Init:OOMKilled
```

The `seed-rclone` initContainer copies the rclone binary (≈61 MB decimal ≈
58 MiB) out of the pinned image into the shared `tools` emptyDir. Its limit was
`64Mi` — below the file alone. The arithmetic that matters: writing the file
charges the dirty page cache to **that container's cgroup**, so peak memory is
binary size + `cp`'s buffer + the shell's RSS, not "a cp is cheap". The copy
never finished, the container was killed, and the Job never started `mirror`.

Now `requests: 64Mi` / `limits: 128Mi` (2.2× the write, and the Nano class
ceiling in `docs/conventions/hardware-limits.md`). Nothing else changed: no
`privileged`, no writable rootfs — the only write target is the mounted
emptyDir.

**Recognise it by:** `Init:OOMKilled` (never `OOMKilled` on `mirror`), no log
line from the seeder at all, and `kubectl describe pod` showing the limit. If
this ever returns, check the binary size of the newly pinned rclone image first
— a limit tuned to today's file is a limit tuned to nothing.

### 2. `EHOSTUNREACH` on the B2 leg — a policy deny wearing a routing symptom

```text
2026/11/26 21:44:13 NOTICE: Config file "/config/rclone/rclone.conf" not found - using defaults
2026/11/26 21:44:18 CRITICAL: Failed to create file system for "athanor_b2:athanor-offsite-backups/2026-11-26/":
failed to authorize account: failed to authenticate: Get "https://api.backblazeb2.com/b2api/v4/b2_authorize_account":
dial tcp 149.137.142.15:443: connect: no route to host
```

Two things in that output are noise and one is the whole diagnosis:

- **The `NOTICE` is correct behaviour, not a defect.** The remote is configured
  from `RCLONE_CONFIG_*` environment variables (T10), so rclone legitimately
  finds no config file and says so. Never "fix" it by mounting a `rclone.conf`.
- **`dial tcp <ip>:443` means DNS worked.** An IP is in the message. So "no
  route to host" is not a DNS failure and not an upstream outage.
- **`no route to host` is how a DENIED policy reads on this cluster.**
  `policyDenyResponse: icmp` makes Cilium answer a deny with ICMP, which the pod
  reports as an instant `EHOSTUNREACH`. Consequences a reader must not miss:
  `hubble observe --verdict DROPPED` shows **nothing**, `cilium-dbg monitor
  --type drop` shows **nothing**, and no routing table explains it. Ground truth
  is the verdict line: `Policy verdict: egress, action deny, match none` on the
  SYN. (`docs/til/2026-11-12-policy-deny-icmp-vs-no-route.md`.)

**Why it denied: the `toFQDNs` peer was inert, not too narrow.** A `toFQDNs`
peer matches only IPs the DNS proxy learned and wrote into the FQDN cache. On
this cluster that proxy never sees a query — `policy_l7_total{proxy_type="fqdn",
received}=0` with selectors loaded, `fqdn cache list` empty, and no
`-> proxy port` decoration on the pod's `:53` flow. Ten merged lanes here are
inert in exactly this way. Adding `rules.dns` is **not** the remedy: it was
measured to take the whole cluster's DNS down, and
`tests/scripts/test-ccnp-dns-l7-absent.sh` is the standing GATE that keeps the
DNS plane L4-only. (ADR-122 d1; `docs/til/2026-11-15-dns-proxy-engage.md`.)

**Which hosts rclone's native `b2` backend actually contacts, and why naming
them was never the fix.** Three of them are not statically knowable:

| # | Host | Where it comes from |
| --- | --- | --- |
| 1 | `api.backblazeb2.com` | rclone's `b2` backend: the `endpoint` default, used for `b2_authorize_account` (rclone.org/b2) |
| 2 | the account's cluster API host — `api00N.backblazeb2.com` | **returned by** `b2_authorize_account` as `apiUrl`; that form is recorded for this account in `scripts/backblaze-mint-key.sh` (EU Central, region `eu-central-003`). Provider-assigned, never derived from the region string |
| 3 | the upload endpoint returned by `b2_get_upload_url` | per-request, handed back by the API; rclone never derives it, so no manifest can name it in advance |
| 4 | the `downloadUrl` host from the same authorize call | used by the read-back rungs (`check --one-way`, T7). The pre-fix CNP recorded this family as `f00N.backblazeb2.com`, so the repo holds **two** observed forms for Backblaze cluster hosts — which is the point |
| 5 | `s3.eu-central-003.backblazeb2.com` | **not** contacted by this leg: it is the S3-compatible endpoint (ADR-154 reference), and the remote is `type = "b2"` (native API). Listed so nobody adds it "just in case" |

Rows 2–4 are the point: the set is *finite but not statically known*, and it
changes when the provider hands back a different upload host. A rule edited
after each surprise is not a policy, and every miss keeps reading as "no route
to host". So the FQDN peer was **removed, not widened** (ADR-122 d1), and the
B2 leg now goes through an in-namespace gost forward proxy:

- mirror pod → `offsite-mirror-gost.offsite-mirror.svc.cluster.local:8888`, one
  `toEndpoints` peer on one port (the pod holds the write-capable key, so its
  peer set stays enumerable);
- gost → `world:443` only (B2 speaks TLS exclusively, so :80 is deliberately
  not opened) under **its own** policy, holding no key, no volume and no
  payload. Precedent: `apps/miniflux/base/` (same chart, same digest, same
  shape).

The pod no longer resolves a Backblaze name at all — the proxy does — so
`NO_PROXY` covers the in-cluster legs (`.svc`,`.local`, the pod/service CIDRs),
otherwise the RustFS source leg would be tunnelled through the proxy and die at
its policy.

**The cost of that choice, stated rather than discovered later:** the nightly run
now depends on one more pod being Ready. If `offsite-mirror-gost` is down, the
run fails red within seconds (`backoffLimit: 1`, so one retry) — a loud failure,
not a silent one, but a *new* dependency on a separate Deployment and the first
Service in this tree. It is why the proxy is in **this** namespace instead of
borrowing `media`'s: a backup leg must not fail because the media plane is
restarting. Proxying costs one extra hop of latency and nothing in CPU (Nano
class, 50m/64Mi).

**Recognise it by:** `CRITICAL: Failed to create file system for "athanor_b2:…"`
with an IP in the `dial tcp` clause, `EAI_AGAIN` **absent**, and empty drop
verdicts. Then read the CNP before the routing table, and check
`cilium-dbg fqdn cache list` before believing any `toFQDNs` peer in this repo.

## What a restore driver must know (and nothing else states)

A dated prefix holds **objects**, key for key, with their metadata: the
destination is what `rclone copy` produced from `athanor-backups`, not a copy of
any filesystem. Consequences:

- **A prefix is self-contained.** `<YYYY-MM-DD>/` is a complete snapshot of
  `athanor-backups` as of that run, so restoring one prefix restores the bucket
  as it was and no earlier prefix is needed to make it consistent.
- **A restore is an rclone copy back, never a `sync`** (T11; the wrapper
  refuses `sync` in code). Two destinations are valid, and the choice belongs
  to the restore plan:
  - **into a bucket** — `rclone copy
    athanor_b2:athanor-offsite-backups/<date>/ <target>:<bucket>/<restore-prefix>/`
    — the normal path, because RustFS then writes its own on-disk layout for
    those objects;
  - **into a fresh RustFS data volume**, only when the whole object store is
    being rebuilt offline — and even then the copy is by key
    (`s3://<bucket>/<key>`), not by writing files into a data directory.
  A restore needs a credential with `writeFiles` on the target bucket. The
  mirror key has no `deleteFiles` and the wrapper refuses the destructive verbs,
  so a restore is additive: it lands under a restore prefix and never
  overwrites the source prefix it came from.
- **Object keys are the contract.** Anything reading the mirror addresses
  `athanor-backups` keys (`s3://athanor-backups/ente/…`,
  `…/forgejo/…`, `…/openbao/…`), never files under a data directory.
- **The byte arithmetic is unchanged.** The payload measured inside RustFS
  (`backup-classes.md` §2 C1, ≈10.5 GiB) is the same set of bytes, now copied as
  objects, so `S × (N + 1)` still holds.

### Least-privilege gap (declared, not hidden)

The source reads with `k8s/rustfs/rustfs` — RustFS's own key pair, the one the
server boots with and the one the OpenBao backup CronJob already uses. It is
broader than a single-bucket reader needs. A bucket-scoped, read-only pair
would have to be minted and declared in `contracts/contract.yaml` (ADR-088),
which is outside this workload's edit surface; until then the mirror reads with
the server pair and its only credential-side protection is that rclone never
writes to that remote.

### A known first-run risk

B2 caps object names at 200 bytes and RustFS does not. A key longer than that
(possible under `miniflux/`, `velero/` or `longhorn/`) fails at the destination
during the first full run. It is recorded here so the first red run is
diagnosed from the key name instead of re-litigating the design.

## Freshness (T6) is not wired yet

A missing line is a failure, and today nothing reads this leg. The next slices
are the run record plus the alert that fires when no `copy` **and** rung-1
`check --one-way` succeeded within 7 days.
