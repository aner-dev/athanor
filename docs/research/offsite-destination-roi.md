# Offsite destination: free tiers, real prices, and the NAS question

The cluster's 3-2-1 gap has one missing leg: **no offsite copy exists**. RustFS lives
on `/dev/mapper/main-root` — the same root LV as everything it protects, at 85% used —
so `athanor-backups` (measured **7.6 GiB**) shares a disk with its own sources. This
page prices the options and answers whether buying the planned 16 TB NAS closes the gap.

Every price is a vendor page read on 2026-11-25/26; EUR→USD conversions are the
researcher's at ≈1.08 and marked. **No promotional first-year price is used in any
curve.** Resolved decision: [ADR-047](../adr/047-rustfs-s3-buckets-naming-convention.md)
and the iteration it needs.

## 1. What actually has a free tier

| Provider | Permanent free tier | Price after | Restore cost | Jurisdiction | Append-only | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| **Cloudflare R2** | **10 GB-month, forever** | $15.36/TB-mo | **$0 always** | US co., **EU jurisdiction buckets exist** | **yes**: bucket locks + a token scoped to `PutObject` with no `Delete` (local JWT signing) | **best free tier** |
| **Backblaze B2** | **10 GB, always free** | **$6.95/TB-mo** | free ≤3× stored | US (CLOUD Act) | **strongest**: compliance-mode object lock + per-capability app keys (`writeFiles`/`listFiles` only) | **best paid at small size** |
| **Hetzner Storage Box** | none | **€3.20/1 TB · €10.90/5 TB · €20.80/10 TB · €40.60/20 TB (=€2.03/TB)** | free, unlimited traffic | DE/FI, GDPR | **yes, via SSH forced command** (`rclone serve restic --stdio --append-only`) — no S3 API | **cheapest credible bulk offsite** |
| Scaleway | ⚠️ 750 GB **for 90 days, once** | €8.03–16.06/TB | €0.01/GB | FR | yes (object lock) | free tier not dependable |
| Wasabi | none (trials only) | $7.99/TB-mo, **1 TB minimum**, 90-day floor | $0 | US | yes | floor kills a 7.6 GiB leg |
| IDrive e2 | advertised 10 GB, **FAQ imposes a $6 / 1 TB minimum** | $6/TB-mo | free ≤3× | US | yes | free tier is not real for automation |
| Storj | none ($5/mo floor) | $7/TB-mo | **$7/TB — a 16 TB restore costs $112** | US co. | **no object lock** | ruled out |
| Infomaniak Swiss Backup | none permanent ("90 days free", CGU art. 2.2) | from CHF 4.18/mo + CHF 1.84/device | not stated | **CH, FADP** | **undocumented — do not assume** | not a free tier |

Two corrections to the working assumption: **Infomaniak has no permanent free tier**,
and **IDrive e2's "10 GB free" is contradicted by its own minimum-charge FAQ**. The two
providers that genuinely give 10 GB forever are R2 and B2.

## 2. What it costs at our sizes

Monthly / 3-year, restore included (a restore is the only reason the copy exists):

| Size | R2 | B2 | Hetzner |
| --- | --- | --- | --- |
| **7.6 GiB (today)** | **$0** | **$0** | €3.20 ≈ $3.46 |
| **68 GiB (plausible)** | $0.95 / $34 | **$0.40 / $14** | €3.20 ≈ $3.46 |
| 500 GiB | $7.53 / $271 | $3.39 / $122 | €3.20 ≈ $3.46 |
| 2 TB | $30.57 / $1,100 | $13.90 / $500 | €10.90 ≈ $11.77 |
| 5 TB | $76.65 / $2,759 | $34.75 / $1,251 | €10.90 ≈ $11.77 |
| **16 TB** | $245.76 / $8,842 | $111.20 / $4,003 | **€40.60 ≈ $43.85 / $1,579** |

The whole cluster's offsite leg, at today's size, is **free**. At 68 GiB it is **under
half a dollar a month**. The number that changes decisions is the 16 TB row.

## 3. The 16 TB NAS, priced honestly

| Line | Cost |
| --- | --- |
| 4-bay chassis (Synology DS923+, diskless) | $619.99 |
| 4× 8 TB IronWolf | $1,319.96 |
| UPS (unclean shutdowns are the real indoor data-loss path) | $109.99 |
| Electricity 30 W avg × $0.256/kWh (Chile residential) | $67/yr |
| **5-year TCO, ~24 TB usable RAID5** | **≈ $2,386 → $477/yr, ~$19.9/TB-yr** |
| 5-year TCO with 4× 16 TB (~48 TB usable) | ≈ $3,666 → $733/yr |

**What it covers:** drive failure, accidental deletion, LAN-speed restore.
**What it does not cover:** fire, theft, flood, surge, ransomware on the LAN. It is in
the same building as the primary. Two copies in one house are one event away from zero.

## 4. The finding that inverts the plan

| Comparison at 16 TB | Annual |
| --- | --- |
| Hetzner BX41 (20 TB, offsite, append-only) | **≈ $526** |
| NAS 4×8 TB, 5-year amortised | **≈ $477** |

**A NAS is not meaningfully cheaper than Hetzner at 16 TB — and it is not offsite.**
Object storage (B2/R2) does cross the NAS at roughly 6 TB; Hetzner never does, because
its per-TB price falls faster than the NAS amortisation does.

So the purchase of a 16 TB NAS for *backup* purposes is dominated: it buys local speed
and a second copy indoors, for about the price of an offsite append-only copy. The NAS
is still the right purchase for **other** reasons — SMB shares, direct-play media,
2.5GbE, a restore that finishes in minutes instead of hours — but it does not close
this gap and should not be justified by it.

## 5. What the numbers say to do

1. **Today, at 7.6 GiB: R2, free tier, EU jurisdiction bucket**, mirrored with
   `rclone copy` and a token that cannot delete. Cost **$0**, and it is the only free
   option that is also append-only. This closes ADR-047's unimplemented "mirror offsite"
   claim and the media-metadata gap at the same time.
2. **At 10 GiB the free tier ends.** Next step is B2 (~$0.40/mo at 68 GiB, compliance
   lock, US) or staying on R2 (~$0.95/mo, zero egress, EU buckets). Below ~5 TB the two
   are the only rational answers.
3. **Media bulk does not go offsite.** 16 TB offsite is €40.60/mo forever (≈$526/yr) for
   content whose value is consumption, not continuity. The protected artefact is the
   **index and the curation** — mylar's 264 KB, already in `media-canonical-daily`. That
   is the whole point of the recoverability taxonomy: back up the criteria, not the
   consequences of the criteria.
4. **If a NAS is bought**, it is copy #2 indoors, and the offsite leg still has to exist
   for the small canonical set. Its justification is LAN services, not 3-2-1.

## 6. What this changes in the repo

- `ADR-047`'s "media needs no offsite" clause **stays true for the bytes** and gains a
  named exception: the *index* of that media is canonical and is already protected.
  Its unimplemented "mirror offsite" claim gets an implementation path for the first
  time (§5.1), at $0.
- The destination decision is now **made**: R2 free tier for the canonical set, with
  B2/Hetzner as the documented escalations. What remains is the credential ceremony —
  a token minted by the owner, scoped to write-and-list only.

## Remaining uncertainty (do not treat as settled)

1. **Hetzner prices were not readable in page HTML** (client-side price API); the
   €3.20/€10.90/€20.80/€40.60 ladder comes from a Hetzner-hosted table plus three
   independent 2026 quotations. Confirm before committing money.
2. **Scaleway's free tier contradicts itself** across its own pages (750 GB/90 days vs
   "75 GB every month" quoted by aggregators). Either way, not dependable.
3. **R2's 10 GB is not documented as version-inclusive**; with locks and versioning, the
   real free headroom at 7.6 GiB is fewer than 3 versions.
4. **Infomaniak's object lock / append-only is undocumented**; do not assume it.
5. **EUR→USD ≈1.08** is an assumption, not a source.

## References

- Vendor pages read 2026-11-25/26: `backblaze.com/cloud-storage/pricing`, `developers.cloudflare.com/r2/pricing`, `hetzner.com/storage/storage-box`, `scaleway.com/en/docs/object-storage/faq/`, `wasabi.com/pricing`, `idrive.com/s3-storage-e2/pricing`, `storj.io/pricing`, `infomaniak.com/en/swiss-backup/prices`
- CISA, *Data Backup Options* — the canonical offsite requirement
- Veeam backup best practice — the 3-2-1-1-0 framing (one **immutable** copy)
- `docs/research/storage-recoverability-taxonomy.md` — why the index is canonical and the bulk is not
- `docs/conventions/backup-lanes.md` — R1-R10, and R3 (a same-failure-domain copy is rollback, not backup)
