# ADR-154: Backblaze B2 as the Offsite Destination

## Status

Accepted

- **Date:** 2026-11-26
- **Deciders:** Aner
- **Technical Domain:** Storage / Backup / Delivery
- **Related:** ADR-082 (Velero+Kopia backup plane), ADR-047 (bucket taxonomy and its unimplemented offsite claim), ADR-151 (OpenBao raft lane), ADR-152 (storage mutations are cutovers), ADR-088 (secret payload contract), `docs/conventions/cloud-storage-transport.md` (T1-T12), `docs/conventions/backup-classes.md` (C1-C7), `docs/research/offsite-destination-roi.md`

## Context

The cluster has never had an offsite leg. `athanor-backups` lives in RustFS, and RustFS
lives on `/dev/mapper/main-root` — the same root LV as the sources it protects, at 85%
used. Measured payload at decision time: **7.6 GiB** (corrected 2026-11-26 to ≈10.5 GiB —
see *Correction*). ADR-047 asserted an offsite mirror and never implemented one; ADR-082
built the backup lane without deciding a destination.

The ROI survey (`docs/research/offsite-destination-roi.md`, vendor pages read 2026-11-25/26)
narrowed the field to two providers that genuinely give 10 GB forever — Cloudflare R2 and
Backblaze B2 — after ruling out Scaleway (90-day trial), Wasabi (no free tier, 1 TB floor),
IDrive e2 (its own FAQ imposes a $6 / 1 TB minimum), Storj (no object lock, $7/TB egress)
and Infomaniak (no permanent free tier). At 100 GiB, B2 is $7.51/yr against R2's $16/yr;
Hetzner's flat ladder only wins from ~500 GiB upward.

Three facts made this an ADR rather than a task note:

1. **The append-only property is a credential capability, not a flag.** rclone's own
   documentation says `--immutable` still permits deletion ("Files may still be deleted
   explicitly (e.g. delete, purge) or implicitly (e.g. sync, move)"). B2 exposes
   per-capability application keys (`listFiles`, `readFiles`, `writeFiles`, `deleteFiles`
   enumerated separately), which is the only structural way to build a writer that cannot
   destroy what it wrote.
2. **Backblaze sells two products that look adjacent and are not.** "Computer Backup" is an
   endpoint agent for Macs and PCs; it has no object API and cannot be driven by rclone or a
   Kubernetes CronJob.
3. **The account region is chosen at account creation and cannot be changed.** Backblaze
   documents that "unlike Amazon S3, a Backblaze B2 account is associated with a single
   region. It is not currently possible to create buckets outside of an account's region."
   A wrong choice is not a setting; it is a new account and a re-mirror.

## Decision

**d1 — B2 Cloud Storage is the offsite destination. Computer Backup is rejected.**

| Product | Verdict | Reason |
| --- | --- | --- |
| **B2 Cloud Storage** | **accepted** | object storage, S3-compatible, `rclone b2` backend, per-capability application keys, first 10 GB always free, egress free up to 3× average stored |
| Computer Backup | rejected | endpoint agent; backs up *machines*, not a cluster; no object API; priced per computer |

**d2 — Region: EU Central (Amsterdam).**

| Axis | Effect on the choice |
| --- | --- |
| Price | **none** — Backblaze states data storage costs do not differ between regions ("one-to-one pricing table for all regions") |
| Latency | **none that matters** — the leg is a nightly asynchronous copy; a full restore is not latency-bound |
| Legal reach | **none** — the controller is a US company, so CLOUD Act reach applies wherever the bucket sits |
| Processing regime | **the only axis that moves** — EU Central places the storage under GDPR processing and EU data residency |

The decision therefore costs nothing and buys the stronger default privacy regime. It is
recorded honestly as a **posture choice, not a shield**: choosing EU does not remove US
legal reach, because jurisdiction follows the controller. The controls that actually bind
are d3 (the writer cannot delete) and the fact that the payload is encrypted by its
producer before it leaves the cluster.

Rejected regions: US West / US East / CA East — identical price, no legal advantage over EU
for this purpose, and no latency benefit worth weighing.

**d3 — Two application keys, and only one ever enters the cluster.**

| Key | Capabilities | Custody |
| --- | --- | --- |
| **mirror** | `listFiles`, `readFiles`, `writeFiles` — **no `deleteFiles`** | the cluster (OpenBao → ExternalSecret → CronJob) |
| **pruner** | the above **plus `deleteFiles`** | outside the cluster, human-held |

A master key, or a mirror key that carries `deleteFiles`, voids the entire design: the
harness would still refuse `rclone delete` in code, but a compromised workload would call
the API directly. This is the single most important line in this ADR.

**d4 — Object Lock is disabled. Append-only is carried by the credential, not by the provider.**

Verified against Backblaze's Object Lock documentation (2026-11-26): both modes exist
("you can configure Object Lock retention settings in either *governance* or *compliance*
mode"), the bucket-level toggle is one-way ("after you enable Object Lock on a bucket, you
cannot disable this setting"), and retention can be extended but never cut ("you cannot use
it to shorten the lock").

| Option | Verdict | Why |
| --- | --- | --- |
| **Compliance mode** | rejected | nobody can shorten it — not the owner, not the provider. An irreversible commitment made against yourself, inside a leg that exists precisely so it can be left |
| **Governance mode** | rejected | bypassable by an identity holding the bypass capability, so it only stops an adversary who *already* holds the human-held pruner key — while still making the bucket permanently un-unlockable |
| **No Object Lock** | **adopted** | the append-only property already holds three ways: the mirror key has no `deleteFiles`, the pruner key never enters the cluster, and the transport wrapper refuses 31 destructive verbs in code |

**What is done instead, and what it costs.** `--b2-hard-delete` is banned, so a delete hides
a version rather than destroying it and B2's own version history provides an undo window that
*is* revocable — unlike a lock. No lifecycle delete rule is configured, because an automatic
deletion nobody reviews is the failure this design exists to remove; the pruner key prunes
expired dated prefixes deliberately, by a human. The tradeoff is stated rather than hidden:
an adversary who obtains the human-held pruner key can destroy history. That adversary is
weighed against a permanent, irreversible bucket-level commitment, and the commitment is the
worse of the two for a destination whose value is that it can be left. This is narrower than
`docs/conventions/cloud-storage-transport.md` **T11**, which offers "a provider-side
lifecycle rule or a console action" as the sanctioned human deletion path — here retention
prunes expired dated prefixes with the pruner key (d3), which is T11's human-operation half
without the rule nobody reviews.

> **Correction 2026-11-27 (crypt flip): one scoped exception to the `--b2-hard-delete`
> ban.** The pre-flip plaintext prefixes must be destroyed, not hidden — a hide leaves
> readable plaintext billed in the bucket. The purge uses the human-held pruner key with
> `rclone purge --b2-hard-delete`, human-executed, once, with `shape` green (zero plaintext
> prefixes) as its exit criterion. The ban stands for the transport itself; this is the
> single migration exception, not a second deletion path.

**d5 — Retention is N=7 dated prefixes.**

The destination peak is `S × (N + 1)` for a source of size `S` — 65.3 GB at today's 7.6 GiB
(8.2 GB decimal), of which 55.3 GB sits above the 10 GB free tier: **≈$0.38/mo, ≈$4.60/yr**
at $6.95/TB-mo (`docs/conventions/backup-classes.md` §6 carries the same arithmetic).
(Corrected 2026-11-26: 90.2 GB peak, 80.2 GB billable, ≈$0.56/mo, ≈$6.70/yr — see
*Correction*.)

The window is set by **detection latency**, not by overwrite risk: dated prefixes never
overwrite, so the failure this defends against is noticing late. If the source is encrypted
or corrupted on day one and the damage is found on day five, a one-day history offers only
already-damaged copies. N=7 buys a week of history that predates the event, which is the
whole reason to pay under five dollars a year instead of nothing. (2026-11-26: the corrected
figure is ≈$6.70/yr, still single-digit dollars — see *Correction*.)

**d6 — Bucket private, TLS only, `rclone b2` native backend** per the transport convention's
backend matrix. Object-level server-side encryption stays at the provider default; the
producer's own encryption is the control.

## Consequences

- The offsite leg becomes implementable at $0 today and ≈$4.60/yr at full retention
  (corrected 2026-11-26: at 11.3 GB no design is free; ≈$6.70/yr at full retention — see
  *Correction*), and ADR-047's unimplemented "mirror offsite" claim acquires a named
  destination.
- The mirror cannot be tested end-to-end until the human mints the mirror key (d3). Until
  then the transport harness exists and is proven offline, and nothing claims coverage.
- **A region change is a re-mirror**, not a setting. This is why the choice is recorded here
  with its reasoning rather than left to the implementation task.
- No erasure or immutability guarantee is created by this ADR. It says the writer cannot
  delete; it does not say the provider cannot.

## Alternatives considered

- **Cloudflare R2** — 10 GB forever free, zero egress, EU jurisdiction buckets. Rejected on
  cost above the free tier (2× B2) and on friction: its append-only credential needs
  locally-signed, short-TTL JWTs, which is more moving parts inside an unattended CronJob.
  Revisit if EU jurisdiction hardens into a hard requirement.

  **This overrides the survey's own ordering on purpose, and says so.**
  `docs/research/offsite-destination-roi.md` §3.1 and §7.1 name R2 as the 0–10 GiB winner and
  §8 concludes "R2 free tier for the canonical set, B2 as the paid escalation at 10 GiB"; at
  today's 7.6 GiB that ladder would pick R2. (2026-11-26: the payload measured ≈10.5 GiB =
  11.3 GB, above both free tiers; the conclusion below is unaffected — see *Correction*.)
  Two things the survey costed but did not weigh tip it: at 65 GB of retained history
  (2026-11-26: 90.2 GB) both are billable and B2 is roughly half the price, and R2's
  append-only credential needs a token-minting step whose short TTL must be renewed inside an
  unattended job — one more thing that can expire silently, which is the exact failure class
  this design exists to remove.
- **Hetzner Storage Box** — cheapest credible bulk offsite (€2.03/TB at 20 TB) and append-only
  via an SSH forced command. Rejected at current size: €3.20/mo floor against $0.63. Revisit
  above ~500 GiB, where its ladder dominates.
- **Computer Backup** — wrong product class (see d1).
- **Object Lock, compliance mode** — rejected as irreversible (d4).
- **A 16 TB NAS purchase as the answer** — rejected as a category error: same building, so it
  covers drive failure and fat fingers and nothing about fire, flood, theft, surge or LAN
  ransomware. Its five-year TCO (≈$477/yr) is also not meaningfully cheaper than
  offsite append-only capacity at that scale.

## Verification

- **Credential capability**: attempt a delete with the mirror key and expect refusal. This is
  the check, not a review of the key's checkbox.
- **Bytes**: `rclone check --one-way --download` re-reads remote bytes — the only primitive
  that does — run quarterly and before any deletion; `rclone check --one-way` weekly as hash
  comparison.
- **Liveness**: newest object younger than the freshness window. A stopped mirror reports
  nothing, which is how five Longhorn no-op groups and the OpenBao CronJob went unnoticed.
- **Gate**: `tests/scripts/test-cloud-transport.sh` pins the wrapper's allowlist and the
  mandatory flags; `bash scripts/check-doc-links.sh` and `check-base-integrity.sh` hold the
  documents.

## References

- Backblaze, *Where are the Backblaze Cloud Storage Data Centers* — `backblaze.com/docs/cloud-storage-data-regions` (data centres: Sacramento, Stockton, Phoenix, Reston, Amsterdam, Toronto)
- Backblaze, *B2 Pricing* help article — "one-to-one pricing table for all regions"
- Backblaze, *B2 Cloud Replication* — "Does it cost more to store data in different regions? No."
- Backblaze, *Introduction to the S3-Compatible API* — single region per account, `s3.<region>.backblazeb2.com`
- rclone docs — `--immutable` semantics, exit codes, `b2` backend
- `docs/research/offsite-destination-roi.md` — the price curves and the ruled-out field

## Correction (2026-11-26)

The payload this ADR was decided on was an understatement. Measured **inside RustFS** on
2026-11-26 with `du -sh /data/athanor-backups/*`, `athanor-backups` holds **≈10.5 GiB**
(≈11.3 GB decimal), not the 7.6 GiB (8.2 GB) used in the Context and in d5:

| Prefix | Size |
| --- | --- |
| `forgejo` | 4.4 G |
| `miniflux` | 4.1 G |
| `ente` | 2.0 G |
| `velero` | 43 M |
| `longhorn` | 12 M |
| `openbao` | 2.5 M |
| `headscale` | 16 K |
| **total** | **≈10.5 GiB** |

Recomputed with d5's own formula, `S × (N + 1)`, at `S = 10.5 GiB` and `N = 7`: the
destination peak is **84.0 GiB = 90.2 GB**, of which **80.2 GB** sits above the 10 GB free
tier — **≈$0.56/mo, ≈$6.70/yr** at $6.95/TB-mo (`80.2 ÷ 1000 × $6.95 = $0.557`, `× 12`),
against the ≈$0.38/mo, ≈$4.60/yr this ADR states. `docs/conventions/backup-classes.md` §6
carries the same corrected arithmetic, table included.

**No decision changes.** d1–d6 stand as written, including N=7 and B2 over R2; only the
figures move. Two consequences of the correction are worth naming rather than leaving a
reader to derive them:

- The corrected figure removes the one place where the wrong number flattered the design: at
  11.3 GB the payload **no longer fits a single 10 GB tier even as one mutable copy** (over by
  1.3 GB), so "$0 today" is not true of any design. It remains far cheaper than every
  alternative the survey costed, and it remains a shape the transport convention forbids
  (T5), because one mutable copy loses the previous good one.
- d5's "under five dollars a year" is now **≈$6.70/yr** — single-digit dollars, so the
  window's justification stands. The reasoning that sets the window — detection latency, not
  overwrite risk — is untouched by the size correction.

The prose above is left as the record of what was decided on what evidence (ADR-053; a
superseding figure is a dated note, not a silent edit). The decisions, their consequences and
the credential design are all unaffected.
