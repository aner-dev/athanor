# Storage recoverability taxonomy

The categories this repo uses to decide *whether* a volume deserves a backup, what
the outside world calls each of them, and what is genuinely ours. Written because
the decision is now applied in three places (`backup-lanes.md` R1, the `storage`
skill, the workload decision review) and the vocabulary was being invented per
conversation.

The short version: **the standards classify *workloads by how fast you must
recover them*, never *datasets by whether you can regenerate them*.** RPO/RTO
(NIST), site tiers (SHARE/IBM), and cloud backup strategies (AWS Well-Architected)
all sit on the recovery axis. The derive-ability axis — "can this be rebuilt from
another source?" — exists in data engineering (system of record vs derived) and in
one vendor best practice (AWS REL09-BP01), but not as a Kubernetes storage
standard. That gap is what this taxonomy fills.

## 1. The five categories

| Category | Definition | Adopted external name | Status |
| --- | --- | --- | --- |
| **Canonical** | The only copy of something a human would have to redo by hand. Losing it costs irreplaceable work, not a re-apply | **"system of record"** / "source of truth" (data-engineering usage; no normative K8s source) | adopted |
| **Reconstructible** | Another source can regenerate it, at an accepted cost. Two sub-cases that behave differently: *derived* (a process reproduces it) and *projection of declarative state* (re-applying Git reproduces it) | AWS Well-Architected **REL09-BP01**: *"reproduce the data from sources"*; Fowler/CQRS **"derived"** | adopted |
| **Cache / ephemeral** | Disposable by definition; the system is correct with it empty | Kubernetes **"ephemeral"** + AWS listing **"caches"** as the non-backup case | adopted |
| **Substrate** | The storage system the backups are written *into*. Copying it with itself is circular | nearest normative idea is ISO/IEC 27001:2022 **A.8.14 "Redundancy"**, which that standard deliberately separates from **A.8.13 "Information backup"** | adopted (the separation), coined (the conclusion "therefore not a backup target") |
| **Orphan** | Data with no owning workload and no manifest. Neither protected nor deletable by policy | **nothing exists** — no storage, DR or governance framework classifies unowned data as a backup category | coined |

Two notes that matter when applying it:

- **Canonical is not "big" or "important-looking".** It is "the only copy of
  something a human redoes by hand". A 264 KB comic watchlist is canonical; a 60 GiB
  volume of re-downloadable content is not (unless the acquisition window closes —
  see §5).
- **The projection test beats the cost test.** The sharper sub-case of
  reconstructible: *is the volume a projection of declarative state?* If yes, losing
  it costs a `flux reconcile`, not a reconstruction. `ntfy/user.db` is a projection
  of a SOPS Secret; a Postgres data directory is not a projection of anything.

## 2. The six mechanisms (a closed set — this part is ours)

| Mechanism | What it produces | Consistency |
| --- | --- | --- |
| `app-native-export` | the application's own artefact (`pg_dump`, `bao operator raft snapshot save`, `sqlite .backup`) | **application-consistent** |
| `database-pitr` | base backup + WAL, restorable to a timestamp (Barman/CNPG) | application-consistent, time-addressable |
| `file-offsite` | filesystem bytes copied to object storage (Velero FSB + Kopia) | file-consistent at capture |
| `volume-snapshot` | block copy through the CSI driver (Longhorn) | **crash-consistent** |
| `redundancy` | replication the platform does for you | not a backup (A.8.14, not A.8.13) |
| `none` | nothing, with a named reconstruction procedure | n/a |

No standard publishes a closed mechanism enum — they classify outcomes (RTO/RPO,
site tiers, backup *types*). The enum exists here so a review can say "this workload
declares `volume-snapshot` for canonical bytes" and be understood as a **defect**
rather than an opinion.

## 3. The decision procedure

Four questions, in order. The first three decide the category; the fourth picks the
mechanism, because **the storage class constrains the menu** (`local-path` has no
VolumeSnapshot; a `Block` volume has no filesystem to copy).

1. **What is in it, measured?** Not "the app's data" — the actual files and sizes.
2. **Is there another source?** Automatic (a generator, a pipeline) or a projection
   of declarative state? If neither, it is canonical.
3. **If it is gone in the next minute, what does recovery cost?** Hours of manual
   redo → canonical. A re-apply → reconstructible. Nothing → cache.
4. **Which mechanism does that category permit, given the volume's class?**

The four questions are the same ones `docs/conventions/kinds/cluster.md` and
`backup-lanes.md` R1 encode; this page is why they are asked in that order.

## 4. What is standard, and what is folklore

Cite these carefully — the difference is what makes a review argument survive.

| Claim | Status | Source |
| --- | --- | --- |
| RPO, RTO, MTD definitions | **normative** | NIST SP 800-34 Rev.1 §3.2. Note RPO is explicitly *not* part of MTD |
| "Backup must be tested" | **normative** | ISO/IEC 27001:2022 **A.8.13** (*"maintained and regularly tested"*) |
| Redundancy ≠ backup | **normative** | ISO/IEC 27001:2022 separates A.8.13 (backup) from A.8.14 (redundancy) |
| "Do not back up what you can reproduce from sources" | **vendor-normative** | AWS Well-Architected REL09-BP01; its anti-pattern list names exactly this omission |
| Derived state can be rebuilt/cached | established practice | Fowler, event sourcing and reporting-database patterns |
| Data classification by **criticality → SLO** | industry | SNIA Dictionary + SNIA Data Protection Best Practices v2.0. Keyed on value/criticality, **not** derive-ability |
| 3-2-1 | folklore with an author | Peter Krogh, *The DAM Book* (2005), quoted as such by CISA |
| 3-2-1-1-0 | vendor framework | Veeam ("one offline/immutable, zero errors") |
| 4-3-2-1 | folklore | no authoritative origin |
| "Gartner recovery tiers" | **do not cite** | no public normative framework; the numbered tiers are SHARE/IBM (1992), not Gartner |
| Durability ≠ backup | vendor-stated | AWS: replication reproduces destructive changes too; Azure LRS advertises 11 nines *and* "does not protect against a datacenter-wide disaster" |

**Kubernetes supplies no backup primitive at all.** Its normative vocabulary stops
at durability *intent* (reclaim policy) and copy *mechanics* (snapshots are CRDs,
CSI-only, and explicitly carry no application-consistency guarantee). CNCF's own
Storage Whitepaper V2 lists a backup API as *under discussion*, and states as a
non-goal that it makes no recommendations.

## 5. Applying it to this cluster

The taxonomy is what produced the verdicts in
`odd/tasks/velero-backup-coverage.md` §E, and it caught two errors that no amount of
intuition would have:

- `ntfy`'s `user.db` looked canonical (credentials!) and is a **projection** of a
  SOPS Secret — the projection test, not the cost test, got it right.
- `mylar3`'s 264 KB looked negligible and is **canonical**: a watchlist is not
  regenerable.
- And a premise rather than a verdict: ADR-047 treats media as re-acquirable, which
  the acquisition-window reality falsifies. **Category membership can change with
  context, and that change is the finding** — a library fetched during a one-month
  window behaves as canonical even though its bytes were "re-downloadable" when the
  rule was written.

## 6. Would this be an upstream contribution?

Honestly framed: **the individual ideas exist; the classification does not.** What
would be new is an axis — derive-ability of a *dataset* — applied to Kubernetes
storage primitives, with a closed mechanism set and a reviewable
category→mechanism rule. That is an application of REL09-BP01 reasoning, not a new
theory.

If that goes anywhere, the vehicle is CNCF TAG Storage (whitepapers only, no spec
authority; their published axis is workload/site recovery, RTO/RPO), and the
honest pitch is "a missing axis", never "a new standard". Until then it lives here.

## References

- NIST SP 800-34 Rev.1 §3.2 — RPO/RTO/MTD — <https://nvlpubs.nist.gov/nistpubs/Legacy/SP/nistspecialpublication800-34r1.pdf>
- ISO/IEC 27001:2022 A.8.13 (backup) and A.8.14 (redundancy)
- AWS Well-Architected, REL09-BP01 — "reproduce the data from sources"
- Fowler, *Event Sourcing* and *Reporting Database* — derived state
- SNIA Dictionary and *Data Protection Best Practices* v2.0 — criticality-keyed classification
- CNCF TAG Storage, *Storage Whitepaper V2* — no backup primitive; non-goal "no recommendations"
- Kubernetes: volumes, persistent-volumes, volume-snapshots; CSI spec (`CreateSnapshot`)
- `docs/conventions/backup-lanes.md` R1-R10 — the rules this vocabulary serves
- `docs/conventions/kinds/cluster.md`, `.agents/skills/storage/SKILL.md` — where it is applied
