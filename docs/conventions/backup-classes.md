# Backup classes

**Status:** Accepted — owner-approved request (feature `odd/tasks/cloud-exit-transport.md`, specs S2/S3/S5)
**Owner:** Storage / backup plane (ADR-082), bucket taxonomy (ADR-047)
**Machine-readable source:** the per-volume Longhorn group label `recurring-job-group.longhorn.io/<class>` on the live `Volume` CR (assignment SSOT: ADR-131 §6), plus the R1 verdict row per workload in `docs/conventions/backup-lanes.md`
**Verification:** `bash tests/scripts/test-velero-kopia-plane.sh` (plane invariants) and `bash scripts/check-doc-links.sh` (this page's references); assignment is re-measured by the census in `odd/tasks/velero-backup-coverage.md`

This page answers **which dataset belongs to which class, and whether that class carries an
offsite leg**. It does not restate the lane rules (`backup-lanes.md` owns R1–R10), the lane
mechanics (`docs/guides/storage-management.md`), the derive-ability vocabulary
(`docs/research/storage-recoverability-taxonomy.md`), or the bucket taxonomy (ADR-047).

## 1. Why the list is closed

The owner asked, verbatim: *"no sé si estoy olvidando una cuarta, e incluso más, quinta,
sexta"*. A list that can grow on demand answers that question with "maybe", which is how a
workload ends up with no lane and nobody notices. So the list below is **derived from what
this cluster and this host actually hold**, and it is **closed**: seven classes, each with a
mechanism, and a new class is an amendment to this page — never an ad-hoc label in a review.

| Id space | Owner | Meaning |
| --- | --- | --- |
| `C1`–`C7` | this page | the class a dataset belongs to |
| `B1`–`B12` | this page §3 | the rules about classes and offsite legs |
| `R1`–`R10` | `backup-lanes.md` §2 | the rules about a lane (declaration, one byte one lane, restore proof) |
| `T1`–`T14` | `docs/conventions/cloud-storage-transport.md` §2 | rules about `rclone` as transport, including the dated-prefix layout (T5), the `S × (N + 1)` byte formula this page's §6 uses, and the crypt layer that makes the destination ciphertext-only (T13/T14, §9). `rclone` is never a backup plane (ADR-082) |

## 2. The closed class list

Every class states what it holds, its exemplars, its size, its RPO/RTO, whether an offsite
leg is mandatory, and **which mechanism owns it**. Mechanisms are the closed set of
`docs/research/storage-recoverability-taxonomy.md` §2: `app-native-export`,
`database-pitr`, `file-offsite`, `volume-snapshot`, `none`.

| Id | Class | Holds | Exemplars | Size (measured) | RPO / RTO | Offsite leg | Mechanism that owns it |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **C1** | **Machine / cluster DR** | API objects, PVC filesystem bytes, Longhorn volume blocks, CNPG base backups + WAL, raft snapshots as *objects* | `infrastructure/controllers/extended/storage/velero/base/schedules/`, `apps/forgejo/base/storage/scheduled-backup.yaml`, Longhorn `defaultBackupStore` `s3://athanor-backups/longhorn` | **10.5 GiB** — the whole `athanor-backups` bucket, measured 2026-11-26 with `du -sh /data/athanor-backups/*` inside RustFS: `forgejo` 4.4 G, `miniflux` 4.1 G, `ente` 2.0 G, `velero` 43 M, `longhorn` 12 M, `openbao` 2.5 M, `headscale` 16 K | ≤ 24 h (Velero/CNPG) · ≤ 7 d for Longhorn-only volume bytes · RTO ≤ 4 h | **mandatory** | Velero `Schedule` (Kopia FSB) · CNPG `ScheduledBackup` · Longhorn `RecurringJob` `backup` |
| **C2** | **Canonical personal** | phone photos and videos, documents, calendar + contacts, bookmarks, the *curation* of every library (watchlists, series state), save-states and BIOS | `apps/ente/base/storage/`, `apps/radicale/base/configmap.yaml`, `apps/media/mylar3/base/helm-release.yaml`, `apps/media/base/storage/recurring-jobs.yaml` | today sub-GiB of owned files (`mylar3` `/config` **264 KB**, `komga` 101 MiB, `chaptarr` 110 MiB); photo ceiling **100 GB** (Ente owner quota) | ≤ 24 h · RTO ≤ 4 h | **mandatory** — two silos, §5 | `app-native-export` (Ente = Museum S3 + Postgres Barman, three pieces) and `file-offsite` (`kopia-velero`) for the small owned files |
| **C3** | **Library / bulk media** | movies, TV, anime, music, books, comics, manga, audiobooks, games, and the torrent staging that produces them | `/data/media/*`, `/data/torrents/*` on the shared media volume (`apps/media/base/`); `media/qbittorrent-data` | 60 GiB provisioned today, **250 GiB** envelope (arr-stack storage strategy) | n/a — re-acquired, days to weeks | **forbidden**, except its `irreplaceable` sub-class (§2.1) | Longhorn `RecurringJob` snapshot (rollback only, `backup-lanes.md` R3); the *index* of the library rides `media-canonical-daily` as C2 |
| **C4** | **Identity and secrets** | OpenBao raft + KV + PKI, the Vaultwarden vault, SOPS/age material, host-plane keystore, GPG/SSH keys, recovery codes, and every E2EE master/recovery key whose loss makes a ciphertext copy unreadable | `openbao/data-openbao-openbao-0` (312 MiB actual / 15 GiB prov), `openbao/openbao-transit-pvc` (49 MiB), `infrastructure/controllers/core/security/openbao/base/storage/openbao-cronjob-scheduled-backup.yaml` | **0.36 GiB** measured; host keystore unmeasured | ≤ 24 h (raft snapshot 10:00, ADR-151) · RTO ≤ 1 h | **mandatory + air-gapped** | `app-native-export` only — `bao operator raft snapshot save`. Deliberately **not** Velero (ADR-151; `backup-lanes.md` R2) |
| **C5** | **Configuration / IaC** | the git repositories themselves (this repo and every hosted repo), their databases, vendored CRDs, SOPS-encrypted manifests | `apps/forgejo/base/storage/pvc.yaml` (50 GiB / 3.8 GiB actual), `apps/forgejo/base/storage/scheduled-backup.yaml` (DB 1.4 GiB + WAL 14.6 GiB) | ~5.2 GiB attached bytes | ≤ 24 h · RTO ≤ 4 h | **mandatory** — losing it loses everything, including the ability to rebuild C1–C3 | `database-pitr` (Barman) for the DB, Longhorn `RecurringJob` `backup` for the repos, `file-offsite` mirror for the dated dump |
| **C6** | **Derived / reconstructible** | geocoding and routing extracts, tile pyramids, search indexes, log and trace history, transcode and ML-model caches, transcoder staging, plugin caches | `geocode/nominatim` 40 GiB, `routing/valhalla` 20 GiB, `tiles/tiles` 15 GiB, `suggest/photon` 5 GiB, `victorialogs` 10 GiB, `victoriatraces` 10 GiB | ~100 GiB | n/a — regenerated | **forbidden** | `none`, with the reconstruction recipe living in C5. The recipe is canonical; its output is not (`docs/research/storage-recoverability-taxonomy.md` §1) |
| **C7** | **Ephemeral** | scratch volumes, in-flight downloads, CI caches, `drill-scratch`, and every detached volume nobody claimed | `/data/torrents/incomplete`, `headscale-system/drill-scratch`, the 22 `Released` Longhorn volumes (345 GiB provisioned) | n/a | n/a | **forbidden** | `none`, on purpose. A detached volume is a *disposition* question (adopt into a class or delete), never a backup question |

### 2.1 The one exception inside a "no offsite" class

C3 is the only class whose default verdict is "no offsite", and it carries a named
sub-class: **`irreplaceable`** (ADR-129 §4) — save-states, BIOS/firmware, and stateful app
DBs are not re-acquirable, so they belong to C2 for the offsite leg (`athanor-vault`,
strict-offsite and immutable) while their bytes physically live on the C3 volume. The test
is the dataset, never the mount: *"re-downloadable" is a property of the dataset, not of the
mount* (ADR-129 §4, ADR-131 §6.1). RomM's volumes are the open case in that conflict and are
recorded as such, not settled here.

### 2.2 Mechanism, destination and transport are three different things

Conflating them is how a copy gets counted twice or not at all:

| Concern | Who decides | Where it is recorded |
| --- | --- | --- |
| **Mechanism** — what produces the artefact | the class (§2) | the workload's R1 verdict |
| **Destination** — which bucket receives it | ADR-047's four-bucket taxonomy | the lane manifest (`s3://athanor-backups/<app>/`, …) |
| **Transport** — how a bucket's *output* leaves the cluster | `docs/conventions/cloud-storage-transport.md` (T1–T14) | the remote name and its scoped credential |

A bucket is a shared destination: C1, C4 and C5 all write into `athanor-backups`. The
offsite leg **replicates a plane's output**; it is not a second lane over the same byte and
does not re-open `backup-lanes.md` R2. The converse also holds: a healthy mirror is never
evidence that a workload is covered.

## 3. Rules

| # | Rule | Verified by |
| --- | --- | --- |
| **B1** | **The class list is closed.** Every dataset belongs to exactly one of `C1`–`C7`. A new class is an amendment to this page with its own mechanism, RPO/RTO and offsite verdict — never a free-text label in a review. | This page; census rows that cite a class id |
| **B2** | **An artefact with no class is a defect.** A PVC, bucket, dataset or host path with no `C` id is uncovered by definition, at the same severity as a missing lane. "I have not classified it yet" is an open gap with an owner, not a verdict. | Census in `odd/tasks/velero-backup-coverage.md`; review of the R1 verdict |
| **B3** | **Classification is declared, not discovered.** A new PVC or workload states its class in the same artefact that carries its R1 verdict, before it is described as covered. `backup-lanes.md` R1 owns that gate; this rule only fixes *what* it must name. | R1 verdict row citing a `C` id |
| **B4** | **The class decides the offsite leg, never size or importance.** A 264 KB watchlist is C2 and offsite-mandatory; a 250 GiB library is C3 and offsite-forbidden. | §2 table; the schedule that owns the byte |
| **B5** | **Offsite is mandatory for C1, C2, C4 and C5; forbidden for C3 (outside `irreplaceable`), C6 and C7.** A forbidden class with a provider copy is a defect of the same severity as a missing one: it spends recurring money on bytes ADR-047 already decided are re-acquirable, and it hides the real offsite bill. | §6 arithmetic; bucket lifecycle policy per ADR-047 |
| **B6** | **Sharding by class across providers is legal; sharding inside one dataset is not.** No single restore reassembles a backup that was split across two providers, and the half that is missing is discovered at restore time, which is the only time it matters. | §7 |
| **B7** | **A free tier is a rate, not a quota.** A tier grants GB-months of *running average stored bytes*, so a versioned or locked object counts again, and the destination peak for a source of size `S` with `N` retained dated prefixes is `S × (N + 1)` (`docs/conventions/cloud-storage-transport.md` §5). Every ceiling here is computed with that formula, never on "the payload". | §6 table; the mirror's retention setting |
| **B8** | **The offsite total is recomputed from classes, never from provider marketing.** Sum the mandatory classes, apply retained runs, compare to the ceiling, then to the price curve. The answer is a number of dollars per year, not a preference. | §6 |
| **B9** | **Ciphertext without an offsite-verified key is not a copy.** The master/recovery key of any end-to-end-encrypted silo is C4: it must itself be offsite **and** air-gapped, and its restore must be proven by opening one object on a fresh device. | §5; the drill record |
| **B10** | **Stacking providers is decided by arithmetic.** If the offsite-mandatory total fits one free tier, a second tier has nothing to put on it. If it does not fit, the legal sharding unit is a *class* — and where those classes write into one bucket, no split exists at all. Both regimes end in the same place: pay the cents. | §6.1, §7 |
| **B11** | **A detached volume is C7 by policy and gets a disposition, not a lane.** Adopt it into a class (with the label and the lane that class implies) or delete it; never snapshot it to make a census look green. | Census `Released` rows (ADR-131 §5) |
| **B12** | **Self-hosted Ente is the primary photo library; the hosted free tier is a selection budget for the irreplaceable subset only.** Neither silo is a mirror of the other, and duplicating a photograph across both is a recorded decision per subset, never a default. | §5 |

## 4. The decision these classes drive

The class is what turns "should this be backed up?" into a checkable statement, and the check
is `backup-lanes.md` R1, not a second declaration here. What this page adds to R1 is the
**missing-verdict case**: R1 says a workload with no verdict is non-compliant; B1–B3 say the
verdict must name a class from a closed list, so an unclassified artefact cannot borrow a
neighbour's coverage.

Two consequences worth stating because they are what the rule is for:

- **A directory is not a class.** `/data/media` is C3, `media/mylar3`'s `/config` inside the
  same namespace is C2. The mixed-namespace Velero Schedule
  (`infrastructure/controllers/extended/storage/velero/base/schedules/media-canonical-daily.yaml`)
  exists precisely because one namespace holds two classes with opposite offsite verdicts.
- **A class change is a live change, not a docs change.** Moving a dataset between classes
  moves its label, its `RecurringJob` group and its offsite membership; per ADR-152 that is a
  cutover, and the census row is updated only after the read-back proves the new class.

## 5. Photos: two silos, and which one is the offsite leg

The owner's statement — *"ENTE PHOTOS me da 10GB de free storage para fotos para siempre"* —
is a real free tier, and it is one half of a design. The two halves are **not** alternatives:

| | **S1 — self-hosted** | **S2 — hosted ente.io** |
| --- | --- | --- |
| What it is | Museum + Postgres + RustFS in this cluster (`apps/ente/base/`), ADR-149 | the vendor's hosted plan, free tier stated by the owner as 10 GB forever |
| Role | **primary library** — everything that must survive | **offsite leg for a selected subset** — C2's offsite copy at $0 |
| Quota | a CLI-set number per account (owner: 100 GB), no free tier, no vendor quota — the cost is cluster storage (`--no-limit` would advertise 100 TB and is unsafe on a 1 TB NVMe) | the plan's ceiling, which is the selection budget |
| Who can read it | the owner, plus anyone who can read the cluster's storage | the vendor holds **ciphertext** it cannot read: end-to-end encryption is client-side |
| Transport that fills it | Museum → RustFS, CNPG → `athanor-backups/ente/` | the Ente client. **Not** `rclone` |
| Proof of a copy | the restore-drill gate in `docs/guides/ente-backup-strategy.md` | open one photo from that silo on a fresh device |

**Why this is a coherent design and not custody confusion.** The objection to cloud photo
storage was never custody — it is **visibility**: a plaintext-backed service sees the library
and can mine, train on or hand over what it sees. Ente's client-side encryption removes
exactly that property. The vendor holding unreadable bytes offsite is the second copy that
3-2-1 asks for, obtained at $0, and it is the one class where a free tier is a legitimate
home rather than a sharded dataset (B6).

**It is a selection budget, not a mirror** (B12). 10 GB covers the irreplaceable subset —
the photographs whose loss is an event, not an inconvenience — and the library stays home. A
photograph lives in one silo unless it is deliberately duplicated, and that duplication is
recorded per subset. Treating S2 as a mirror of S1 does not fail a rule of this page; it
fails arithmetic: the quota mechanism already sets the owner's home library to 100 GB, ten
times the hosted ceiling.

**The real risk the design accepts is key custody, and it is the reason C4 exists.** In an
end-to-end-encrypted silo the only thing between the vendor's ciphertext and a readable
photograph is the master/recovery key. So:

- the Ente master and recovery keys are **C4** — offsite **and** air-gapped (B9);
- losing that key turns the offsite copy into the most expensive kind of false clean: bytes
  that are present, current, verified, and permanently unreadable;
- the proof of the offsite leg is a **decryption drill** (open one object on a fresh device
  with only the key material from the air-gapped copy), not an object listing.

**What this page must not assert.** The owner's statement that the tier is 10 GB free forever
was the starting point, not the record: the vendor's own terms were read on 2026-11-27
(10 GiB, 1 replica, 12-month inactivity deletion, export mirrors deletions — §8 U2). Plan
limits and terms still change, so the §6 rule stands: a design that depends on a free tier
needs a paid escalation path. The offsite-destination research already measured a vendor advertising a 10 GB free
tier that its own pricing FAQ contradicts (IDrive e2, 2026-11-26), which is the general
reason: a free tier is a policy, not a contract, and a design that *depends* on one needs a
paid escalation path that costs cents rather than a rebuild.

## 6. Which classes consume which offsite tier, and the arithmetic

Every class carries an offsite verdict, and only two of them consume an offsite *budget* —
two different budgets:

| Class | Offsite leg | What it consumes | Today | At its ceiling |
| --- | --- | --- | --- | --- |
| **C1** machine / cluster DR | mandatory | the provider mirror of `athanor-backups` (dated prefixes), `T#` transport | **10.5 GiB** — the bucket total, shared with C4 and C5 | `S × (N + 1)` with `S` = the bucket, §6 below |
| **C2** photos | mandatory | **the hosted ente.io tier, $0** — not the object-store budget (§5) | ≈ 0 GiB | 10 GB of a 100 GB library |
| **C2** owned files, indexes, curation | mandatory | the same provider mirror (Velero FSB already writes into the bucket) | < 1 GiB, inside the bucket | ~2 GiB |
| **C4** identity and secrets | mandatory + air-gapped | the same provider mirror (the raft snapshot lands in `athanor-backups/openbao/`) plus an offline copy | 0.36 GiB, already inside the bucket | unchanged |
| **C5** configuration / IaC | mandatory | the same provider mirror (Barman dumps and the Longhorn repo backup land in the bucket) | ~5.2 GiB, already inside the bucket | ~5.2 GiB |
| **C3** library / bulk media | forbidden | nothing — a tier would spend money on re-acquirable bytes | 0 | 0 |
| **C6** derived | forbidden | nothing — the recipe, not the output | 0 | 0 |
| **C7** ephemeral | forbidden | nothing, on purpose | 0 | 0 |

**Offsite-mandatory object-store total: one bucket, 10.5 GiB** (measured 2026-11-26 with
`du -sh /data/athanor-backups/*` inside RustFS; breakdown in §2 C1). The class split *inside*
that bucket is an inference rather than a per-class measurement (U1 in §8), which is why the
ceiling is computed from the bucket total: it is an upper bound that cannot be too low. The
photo subset contributes **0 GiB** to it, because its silo is the hosted tier — the correction
that changes this arithmetic from "photos are the expensive class" to "photos are the free
class".

The ceiling is **one bucket, and a bucket is one dataset** — so it is measured with the
transport convention's formula, not with a payload figure. That convention requires dated
prefixes (T5), which means the peak at the destination is `S × (N + 1)` for a source of size
`S` and `N` retained prefixes, the `+1` being the run being written. `S = 10.5 GiB`
(`= 11.3 GB`; vendors quote decimal GB, and a nominal 10 GB tier holds 9.31 GiB), measured
2026-11-26 inside RustFS with `du -sh /data/athanor-backups/*`:

| Design | `N` | Peak at the destination | One 10 GB tier? | Paid overage on B2 ($6.95/TB-mo) |
| --- | --- | --- | --- | --- |
| one mutable copy (today's shape) | 0 | 11.3 GB | over by 1.3 GB | ≈ $0.01/mo, ≈ $0.11/yr — and T5 rejects this design, because the next run overwrites the last good copy |
| yesterday + today | 1 | 22.5 GB | over by 12.5 GB | ≈ $0.09/mo, ≈ **$1.05/yr** |
| 7 retained days | 7 | 90.2 GB | over by 80.2 GB | ≈ $0.56/mo, ≈ $6.70/yr |

The `N = 7` row worked out: `10.5 GiB × 8 = 84.0 GiB = 90.2 GB` peak; `90.2 − 10 = 80.2 GB`
billable; `80.2 ÷ 1000 × $6.95 = $0.557/mo`, `× 12 = $6.69/yr`, rounded to ≈$6.70.

For contrast, the class that is *forbidden* offsite would dominate any tier: the C3 library
envelope is 250 GiB = 268 GB, i.e. **27 ×** one free tier, and seven stacked tiers would
still be short. That contrast is the whole reason the class list exists.

### 6.1 The punchline

The offsite-mandatory total no longer fits one free tier **in any design**: at 10.5 GiB it
overflows in the best case, as a single mutable copy. Both regimes end in the same verdict:

- **The single mutable copy does not fit either** (over by 1.3 GB, ≈ eleven cents a year) ⇒
  the shape that once fitted for free is now billable as well, and it is still the shape T5
  forbids, because it loses the previous good copy. A second stacked 10 GB tier would cover
  the byte, but only by splitting one bucket across two providers, which is what B6 forbids.
  Stacking is not a cheaper answer; it is an unavailable one.
- **It does not fit** (any dated-prefix retention) ⇒ the overflow is **80.2 GB, about six
  dollars and seventy cents a year**, and it cannot be sharded away: the unit is one bucket,
  and splitting one dataset across providers is what B6 forbids.

Paying cents is not the compromise here; stacking is. And the class that would have made the
free tier genuinely insufficient — a 100 GB photo library — now costs $0 through a silo that
was never an object-store tier (§5).

## 7. Free-tier stacking: the rule and its cost

**By class, legal. Inside one dataset, never.** Providers may be assigned to different `C`
ids; a single artefact may not be split across two providers, because no restore reassembles
it and the missing half surfaces at restore time (B6). Ciphertext chunks, RAID-like striping
and "half the photos here, half there" are all the same defect: a backup that is only
restorable if both providers are healthy and both credentials still work.

What a stacked provider actually costs, per provider, against a ceiling that stays 10 GB:

| Cost line | Per provider |
| --- | --- |
| Credential | one mint, one scope review (write+list only, no delete), one rotation path |
| Transport config | one remote definition, one retention/prefix convention |
| Monitoring | one freshness alert — a mirror that silently stops is a `false clean`, and it is the failure mode that actually happens |
| Failure mode | one more thing that can be revoked, repriced, or lose a jurisdiction argument |
| Aggregate ceiling | +10 GB, when the payload is tens of GB |

Which class *could* legally live on which free tier if stacking were used, and why it should
not:

| Free tier | Class that would fit | Verdict |
| --- | --- | --- |
| any object store, 10 GB | **C1 + C4 + C5** are *one bucket* (10.5 GiB, 11.3 GB) | over the ceiling even as a single mutable copy (11.3 GB against 10 GB) — and a second tier cannot take part of it without splitting one dataset (B6) |
| any object store, 10 GB | **C4** alone (0.36 GiB) | legal by class, dominated: its bytes already ride the C1 bucket mirror; splitting them creates two mirrors and two alerts for 0.36 GiB |
| any object store, 10 GB | **C5** alone (5.2 GiB) | same — Barman and the Longhorn repo backup already land in the bucket, so a separate C5 leg duplicates them rather than moving them |
| **ente.io, 10 GB** | **C2** photo subset | **taken.** $0, a different transport, and the only tier that is a class home rather than a shard |
| any | **C3** library | never — 27 × the ceiling, for bytes ADR-047 says are re-acquirable |
| any | **C6**, **C7** | forbidden by class (B5) |

**Verdict: not worth it at this cluster's size**, for two independent reasons. The *legal*
sharding surface is class-level, and every class that needs object-store offsite writes into
one bucket — so the only legal unit is the bucket, and the bucket cannot be split. And the
money is absurd: a dated-prefix design overflows one tier by 80.2 GB, which B2 bills at about
**$6.70 a year**; a second 10 GB tier would cost a credential mint, a remote definition, a
freshness alert and one more silent-stop failure mode to save it. The one class with a real
free-tier case — photos — is already served by a vendor whose tier is a genuine home rather
than a shard.

## 8. Open unknowns

Recorded so no reader mistakes this page for a measurement of everything:

1. **U1 — the class split inside `athanor-backups` is an inference, not a measurement.** The
   10.5 GiB is the bucket total, and since 2026-11-26 it carries a per-prefix breakdown (§2
   C1), but which prefix belongs to C1, C4 and C5 is read from the writing workload rather
   than measured per class. Every ceiling above therefore uses the total as an upper bound.
   Closing it is a census task, not a docs task.
2. **U2 — the hosted Ente plan's terms (partly closed, 2026-11-27).** The vendor's own terms
   were read and replace "confirm at signup" for the free plan: **10 GB forever, quoted in
   GiB** (so ≈ **10.7 GB** decimal — *larger* than the nominal 10 GB the §6 arithmetic treats
   as a vendor tier holding 9.31 GiB, which stays the conservative case); **1 replica** on the
   free plan against 3 on a paid plan; and **account deletion after 12 months of inactivity**,
   announced by warning emails. Two consequences are operational, not documentary.
   (i) **A sign-in cadence belongs in the runbook.** A tier that deletes an inactive account
   after a year is a retention policy this page has to read as such: a silo that is only ever
   *written* by a nightly job, never *used* by a human login, is the exact shape it deletes.
   (ii) **Export mirrors deletions** — the silo is not append-only, so a photograph deleted on
   one side does not survive as history on the other. That is another mechanism enforcing
   B12: the two silos are not mirrors, and a delete is real in the silo where it happened.
   Still open: plan-transfer and paid-escalation terms (what a 10 GB ceiling at 100 GB of
   library actually costs, and what an over-quota free account does to writes).
3. **U3 — the host-plane keystore and host paths (C4, C2) have no measured size.** ADR-111's
   host lane is the owner; until it lands, its offsite leg is declared and unimplemented.
4. **U4 — RomM's `irreplaceable` sub-class is an open conflict** (ADR-131 §6.1): the census
   row and ADR-129 disagree, and only a live class change resolves it. C3's exception in §2.1
   is written so the conflict cannot be read as permission to restore a save-state from empty.

## References

- `docs/conventions/backup-lanes.md` — R1–R10: the lane rules, the RPO/RTO classes A–D, and
  what Velero does not cover
- `docs/research/storage-recoverability-taxonomy.md` — canonical / reconstructible / cache /
  substrate / orphan, and the closed mechanism set used in §2
- `docs/guides/storage-management.md` — the per-lane matrix this page's classes feed
- `docs/guides/ente-backup-strategy.md`, `docs/guides/ente-multi-user-setup.md` — the
  three-piece Ente backup and the CLI quota mechanism
- `docs/guides/arr-stack-storage-strategy.md` — the shared media volume, its layout and the
  250 GiB envelope
- `odd/tasks/velero-backup-coverage.md` — the census that applies B2 to every volume
- ADR-047 (bucket taxonomy; what is mirrored offsite), ADR-052 and ADR-104 (Barman is the only
  Postgres plane), ADR-082 (Velero + Kopia plane), ADR-111 (host lane), ADR-129 and ADR-131
  (`irreplaceable` class), ADR-145 (`longhorn-strict-local`), ADR-151 (OpenBao raft lane),
  ADR-152 (storage mutations are cutovers), ADR-149 (Ente vehicle)
