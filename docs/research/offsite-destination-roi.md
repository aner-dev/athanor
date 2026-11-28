# Offsite destination reference: free tiers, real prices, and what local storage cannot do

The cluster's 3-2-1 gap has one missing leg: **no offsite copy exists**. RustFS lives on
`/dev/mapper/main-root` — the same root LV as everything it protects, at 85% used — so
`athanor-backups` (measured **7.6 GiB**) shares a disk with its own sources. Two copies on
one NVMe are one event away from zero, and the argument does not depend on free space:
it depends on failure domains.

This page is the reference for choosing a destination. Every price is a vendor page read
on 2026-11-25/26; EUR→USD conversions are the researcher's at ≈1.08 and marked. **No
promotional first-year price is used in any curve.** Ten open uncertainties are stated
in §10 rather than smoothed over.

Related: [ADR-047](../adr/047-rustfs-s3-buckets-naming-convention.md) (bucket taxonomy and
its unimplemented offsite claim), [backup-lanes.md](../conventions/backup-lanes.md) (R3: a
copy in the same failure domain is rollback, not backup),
[storage-recoverability-taxonomy.md](storage-recoverability-taxonomy.md) (why an index is
canonical and the bulk it describes is not).

## 1. How a free tier actually works

A free tier is **a rate, not a quota**, and that distinction decides whether it survives.

| Phrasing | What it means | Does it expire? |
| --- | --- | --- |
| R2: "10 GB-month per month, forever free" | a **monthly bandwidth of storage-time**: 10 GB stored for a month consumes 10 GB-months | **no**, while average stored ≤ 10 GB |
| B2: "first 10 GB of storage is always free" | a **standing amount**: the first 10 GB of current stored size is unbilled | **no**, while stored ≤ 10 GB |
| Scaleway: "750 GB free for 90 days, once" | a **trial**: cannot be deactivated or re-activated | **yes, it is over** |
| Wasabi / IDrive e2 / Storj: trial or monthly floor | you pay for a minimum even if you store nothing | n/a — never free |

So the arithmetic is a **running average of stored bytes**:

| Stored | GB-months/month | Free on R2/B2? |
| --- | --- | --- |
| 7.6 GiB held indefinitely | 7.6 | ✅ forever |
| 20 GiB held for 15 days, 0 after | ≈10 | ✅ on the edge |
| 12 GiB held steadily | 12 | ❌ $0.03/mo (R2) |
| 100 GiB held steadily | 100 | ❌ see §3 |

**Three things break a free tier, and none of them is time:**

1. **Versioning and object locks count as stored bytes.** Immutability is paid for in
   multiplicity, not in time. This is the trap that matters (§1.1).
2. **Nothing contractual protects it.** A free tier is a policy. Scaleway already replaced
   a monthly allowance with a one-shot trial; IDrive e2 advertises 10 GB while its own
   pricing FAQ imposes a $6 / 1 TB minimum. Treat "eternal" as "while the vendor says so".
3. **R2 does not document whether its 10 GB is version-inclusive.** At 7.6 GiB with locks
   engaged, real headroom is fewer than three retained versions.

### 1.1 Append-only is paid in bytes, not in dollars per version

The cheapest way to be immutable is also the way that inflates storage. Three designs,
same 7.6 GiB payload:

| Design | Stored | Survives a compromised cluster? |
| --- | --- | --- |
| `rclone copy` with a delete-less key | ≈ 7.6 GiB | **no** — no versions means `PutObject` can overwrite. The key cannot delete, but it can pave over |
| Dated prefixes + retention of N runs | **N × payload** | **yes** — each run is a new object; none can destroy an earlier one |
| Object lock (compliance mode, retention N days) | ≈ N × payload + admin cost | **yes, enforced by the provider**, not by config the cluster could change |

A single-object mirror is free and buys almost nothing against the threat that matters.
**Hard links to the same dated-prefix design at 100 GiB is ~30 cents a month** (§3) — the
honest number is not zero, and it is still negligible.

## 2. Provider matrix

| Provider | Permanent free tier | Price after | Restore cost | Floor / min duration | Jurisdiction | S3 API | Append-only | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Backblaze B2** | **10 GB always free** | **$6.95/TB-mo** | free ≤ 3× stored | none | US (CLOUD Act) | yes | **strongest**: compliance-mode object lock + per-capability app keys (`writeFiles`/`listFiles` only) | **best small** |
| **Cloudflare R2** | **10 GB-month forever** | $15.36/TB-mo | **$0 always** | none (Std) | US co., **EU jurisdiction buckets** (`<acct>.eu.r2.cloudflarestorage.com`) | yes | yes: bucket locks + token scoped to `PutObject` with no `Delete` (local JWT signing, short TTL) | **best free, best zero-egress** |
| **Hetzner Storage Box** | none | **€3.20/1 TB · €10.90/5 TB · €20.80/10 TB · €40.60/20 TB (€2.03/TB)** | free, traffic included | none stated | DE/FI, GDPR | **no** — SFTP/SMB/WebDAV/rsync/Borg | **yes via SSH forced command** (`rclone serve restic --stdio --append-only`) | **best bulk by a wide margin** |
| Scaleway | ⚠️ 750 GB **for 90 days, once** | €8.03 (One Zone) – €16.06 (Multi-AZ) /TB-mo; Glacier €2.46/TB | €0.01/GB (+€0.009/GB Glacier) | versioning cap 1,000 | FR, GDPR/HDS | yes | yes (object lock + legal hold) | free tier not dependable |
| Wasabi | none (trials only) | $7.99/TB-mo | $0 | **1 TB minimum, 90-day floor** | US | yes | yes (compliance + governance) | floor kills small payloads |
| IDrive e2 | advertised 10 GB; **FAQ imposes $6 / 1 TB minimum** | $6/TB-mo | free ≤ 3× plan | 1 TB floor | US | yes | yes | free tier not real for automation |
| Storj | none ($5/mo floor) | $7/TB-mo | **$7/TB** (16 TB restore = $112) | 30-day early-delete fee | US co., shards global | yes | **no object lock** | ruled out |
| Infomaniak Swiss Backup | none permanent ("90 days free", CGU art. 2.2) | from CHF 4.18/mo + CHF 1.84/device | not stated | not stated | **CH, FADP** — non-US, non-EU | yes (rclone provider merged 2026-11-04) | **undocumented — do not assume** | not a free tier |

Two working assumptions were corrected by measurement: **Infomaniak has no permanent free
tier**, and **IDrive e2's free tier is contradicted by its own pricing FAQ**. The only two
providers genuinely giving 10 GB forever are R2 and B2.

### 2.1 The prohibited class: excluded by doctrine, not by arithmetic

**Owner decision, recorded 2026-11-27.** §2 prices the destinations that are candidates. This
subsection records the three that never become candidates — **Google Drive, OneDrive and
iCloud** — for a reason that has no column in the matrix: the filter is on the *provider*, and it
is applied before any arithmetic runs. Their ceilings are listed here only because a future
session will meet them as a temptation. A "free 15 GB" is not an optimisation against a filter
that was never about gigabytes.

| Provider | Free tier | Shared with | Re-verification (2026-11-27) | Status |
| --- | --- | --- | --- | --- |
| **Google Drive** | **15 GB** | Gmail **and** Google Photos — one quota across three products | vendor page re-read: *"Each Google Account includes up to 15 GB of storage, which is shared across Gmail, Google Drive, and Google Photos"* (<https://support.google.com/drive/answer/9312312>) | **prohibited** |
| **OneDrive** | **5 GB** | Microsoft 365 apps, Outlook attachments | **not re-read this pass**: `microsoft.com/en-us` and `/en-gb` both answered HTTP 200 with the body *"Your request has been blocked"*, so 5 GB is the last known vendor figure and is *carried*, not verified | **prohibited** |
| **iCloud** | **5 GB** | device backups, iCloud Photos, Mail, Drive | vendor page re-read: *"The first time you sign in to an iPhone, iPad, or Mac with your Apple Account, you'll get 5GB of free iCloud storage"* (<https://www.apple.com/icloud/>) | **prohibited** |

Each figure was re-read from the vendor page in this pass rather than carried from memory, and
the one read that was refused says so instead of presenting the memory as a measurement — the
same discipline §10 applies to every other number here. That carried figure cannot move the
decision: the class is excluded by provider, so a corrected ceiling changes nothing on this
page.

**Why client-side encryption does not rehabilitate them.** The strongest counter-argument is
the one `docs/conventions/backup-classes.md` §5 already accepts for photos: a vendor holding
unreadable ciphertext is not *seeing* the library, so the objection is visibility rather than
custody. That argument holds where a destination is a *class home*. Here it fails for six
technical reasons, and none of them is a matter of taste.

1. **`crypt` is the only workable shape, and Cryptomator is not a shape at all.** rclone has no
   Cryptomator vault backend — its remote list contains no vault-format reader
   (<https://rclone.org/overview/>, read 2026-11-27: zero occurrences of "Cryptomator"), so to the
   transport a Cryptomator vault is a tree of opaque encrypted blobs. The only transfer is then a
   blind `copy` with nothing comparable at rung 1 — which is the coverage lie
   `docs/research/cloud-provider-protocol-matrix.md` §4 item 1 forbids reporting as a PASS. A
   destination that can only be written blind fails **T7**
   (`docs/conventions/cloud-storage-transport.md:51`) before it is priced.
2. **`crypt` breaks the cheap rung too.** rclone's crypt page states *"Hashes are not stored for
   crypt"* and directs integrity checking to `rclone cryptcheck` *"instead of rclone check which
   can't"* (<https://rclone.org/crypt/>). `cryptcheck` is not in the wrapper's allowlist
   (`scripts/cloud-transport.sh:65`) and is refused at `:157` as not in the allowlist, so the
   weekly hash rung disappears and the leg's only verification becomes
   `check --one-way --download` — the whole payload, quarterly. The protocol matrix reaches the
   same conclusion from the backend table (§3.7, `:134`); the vendor wording above is the primary
   source. A leg whose only proof is a quarterly full download is a leg nobody schedules.
3. **Encryption hides content; behaviour stays visible.** rclone concedes the first half itself:
   *"Crypt stores modification times using the underlying remote"* (<https://rclone.org/crypt/>).
   What the provider keeps regardless of blob opacity is object count, size distribution,
   mtimes, upload cadence, source IPs, account identity and the access graph. The legal reach
   question is about the **account**, not the blob: ADR-154
   (`docs/adr/154-backblaze-b2-as-offsite-destination.md:57-58`) records exactly that for an
   accepted destination — *"the controller is a US company, so CLOUD Act reach applies wherever
   the bucket sits"* — which is why that ADR calls its EU region a posture choice and names the
   credential and the producer's own encryption as the controls that actually bind. All three
   providers here are US-controlled, so encrypting the payload changes what a compelled
   disclosure yields *in content*, not what the account is or who it belongs to.
4. **Using the infrastructure is itself the signal, and the filter is on providers.** ToS
   acceptance, account linkage (the 15 GB is one identity across Gmail, Photos and Drive — the
   same account that reads mail), demonstrated demand for the product line, and behavioural data
   usable for product and model decisions are all bought by storing 11.3 GB there, whether or not
   one byte is readable. "The vendor cannot read my bytes" and "I am not a customer of this
   vendor" are different claims, and only the second is what the filter asks for.
5. **B9 turns the crypt key into C4 material — the heaviest custody in the system, bought to save
   cents.** `docs/conventions/backup-classes.md:82` (B9): *"Ciphertext without an offsite-verified
   key is not a copy"* — the key must itself be offsite **and** air-gapped, and its restore must be
   proven by opening one object on a fresh device. A `crypt` layer therefore mints a new C4
   object: its password (with the salt and any config carrying them) under air-gap custody plus a
   decryption drill, whose loss converts a verified copy into permanently unreadable bytes. The
   accepted destination adds no such object — ADR-154 d6 keeps the producer's encryption as the
   control and interposes no layer — so the ≈$6.70/yr leg carries a credential ceremony and no
   new key-custody burden. Seven dollars a year to *avoid* an air-gap drill is the arithmetic; a
   free tier that mandates one is the expensive option.
6. **The T5 irony: the only tier big enough fits exactly the shape T5 forbids.** The
   offsite-mandatory unit is one bucket, **10.5 GiB = 11.3 GB** (`backup-classes.md` §6), and the
   destination peak is `S × (N + 1)`. Against Google's 15 GB: one mutable copy (11.3 GB) fits;
   `N = 1` (22.5 GB) is already over by 7.5 GB; `N = 7` (90.2 GB) is six times the tier — all
   before the crypt layer's own overhead. And the row that fits is the one **T5** rejects
   (`cloud-storage-transport.md:49`: *"Destinations are dated, never a single mutable mirror"*),
   because the next run overwrites the last good copy and destroys the evidence while doing it.
   Even on arithmetic's own terms the bypass buys the forbidden shape: 15 GB accommodates a design
   that is not a backup.

**Two failures that are independent of encryption**, recorded because they disqualify the class
under the transport convention whatever a future reader thinks of the filter:

- **T3 fails on the credential, not on the crypto.** rclone's `drive` scopes are `drive`,
  `drive.readonly`, `drive.file`, `drive.appfolder` and `drive.metadata.readonly`
  (<https://rclone.org/drive/>); OneDrive's are `Files.Read`, `Files.ReadWrite`, `Files.Read.All`,
  `Files.ReadWrite.All` (<https://rclone.org/onedrive/>). No scope in either set grants write while
  withholding delete, so append-only cannot be minted (`cloud-storage-transport.md:47`). That is
  the difference from B2, where `b2_create_key` takes capabilities as a list and
  write-without-delete is a product (ADR-154 d3).
- **iCloud is not an automatable remote at all.** rclone's `iclouddrive` backend requires the
  regular Apple ID password **plus 2FA** — *"App-specific passwords are not accepted"* — and on
  an account with Advanced Data Protection it requests PCS cookies after 2FA, which *"Apple may
  require approval on a trusted device before … issued"* (<https://rclone.org/iclouddrive/>). A
  full account password in the cluster is T3's worst case, and a leg that can block on a human
  tapping a trusted device is the unattended failure **T4** exists to prevent.

None of the three is in T9's supported backend set (`cloud-storage-transport.md:53`), so each
would also need a T9 amendment before it could be named in a plan. No such amendment is proposed
here: the class is out on doctrine, and the transport failures above only mean the doctrine is
not being paid for in lost capability.

**Explicit non-goals.** This subsection does not claim that Google Drive, OneDrive or iCloud are
insecure, that their client-side encryption is broken, or that nobody should use them — for
another threat model they are ordinary products, and none of that is at issue. It does not
re-open §2 or §7: paid cents on B2 remain the destination answer, and no decided verdict is
revised. It makes no jurisdiction argument either, because the class is excluded before
jurisdiction is reached — which is why the matrix has no row for it. What it records is one
owner's filter and its technical consequences, so a future session reads a decision instead of
rediscovering a temptation.

## 3. Price curve, with the answer at 100 GB

Monthly / per year, single copy, restore included:

| Stored | R2 | B2 | Hetzner | Wasabi | Storj |
| --- | --- | --- | --- | --- | --- |
| **7.6 GiB (today)** | **$0** | **$0** | €3.20 ≈ $3.46 | $7.99 (floor) | $5.00 (floor) |
| **100 GiB** | $1.35/mo — **$16/yr** | $0.63/mo — **$7.51/yr** | €3.20/mo — **$41/yr** | $7.99/mo — $96/yr | $0.70/mo — $8.40/yr |
| 400 GiB (100 GiB × 4 retentions) | $5.85/mo — $70/yr | $2.71/mo — **$33/yr** | €3.20/mo — **$41/yr** | $7.99/mo — $96/yr | $2.80/mo — $34/yr |
| 68 GiB | $0.95 — $11/yr | **$0.40 — $4.84/yr** | €3.20 — $41/yr | $96/yr | $8.40/yr |
| 500 GiB | $7.53 — $90/yr | $3.39 — $41/yr | €3.20 — **$41/yr** | $96/yr | $42/yr |
| 2 TB | $30.57 — $367/yr | $13.90 — $167/yr | **€10.90 — $141/yr** | $192/yr | $168/yr |
| 5 TB | $76.65 — $920/yr | $34.75 — $417/yr | **€10.90 — $141/yr** | $479/yr | $420/yr |
| 16 TB | $245.76 — $2,949/yr | $111.20 — $1,334/yr | **€40.60 — $526/yr** | $1,534/yr | $1,344/yr |

**The 100 GB answer: $7.51/yr on B2, $16/yr on R2, $41/yr on Hetzner.** A hundred
gigabytes costs **under a dollar a month** on the two object stores, and the price of
one coffee per year is the entire debate. With four retained runs it is $33/yr on B2.

**Paying at 100 GB is not a judgement call — it is arithmetic.** The alternative costs
$2,386 of capex and ~$477/yr in amortisation+power to protect a hundred gigabytes, i.e.
roughly **60× the money for a copy that is not offsite**.

### 3.1 Where each provider stops being the answer

Cross-overs computed from the table, not estimated:

| Range | Winner | Why |
| --- | --- | --- |
| 0 – 10 GiB | **R2** (free) | only free tier that is also append-only and zero-egress |
| 10 – ~500 GiB | **B2** | $6.95/TB beats Hetzner's 1 TB flat tier ($3.46/mo) until ~0.5 TB |
| ~500 GiB – 20 TB | **Hetzner BX** | €2.03/TB at the 20 TB tier is the cheapest credible offsite anywhere in this survey |
| > 20 TB | 2× BX41 or a NAS | 40 TB offsite ≈ $87/mo; only here does chassis+drives start to win |

## 4. What cloud storage does that local storage objectively cannot

Not a feature list — three properties that are **physically or administratively
impossible to reproduce on hardware you own in your own building.** Everything else
(speed, $/TB, capacity) favors local, and §5 says so.

### 4.1 Separated failure domain (a physics property)

A copy in the same building shares fire, flood, theft, surge, roof, and mains. One event
takes both copies. No amount of redundancy, RAID level, snapshots or cheap disks changes
geography. CISA states the offsite requirement as a requirement precisely because it is
not achievable by configuration.

*Honest caveat:* this property does not require a cloud. A rotating external drive stored
at another address, or a box at a friend's house, separates the domain too — at the cost
of a human habit and an RPO measured in weeks. Cloud's advantage is that the separation
is automatic and continuous, not that it is unique.

### 4.2 Separated administrative authority (an authority property)

On a local disk, `root` can delete the backup. Any credential strong enough to write is
usually strong enough to wipe, and a compromised cluster owns every local mount. A
provider-enforced **write-only credential** (B2 app key without `deleteFiles`; R2 token
with `PutObject` and no `DeleteObject`) plus **compliance-mode object lock** creates an
authority boundary where the writer cannot destroy the record. B2's lock can be enabled
and then **not disabled**; the retention is enforced by the vendor's API, not by config
the cluster could rewrite.

This is the one property with no local equivalent at all. An air-gapped offline drive
approximates it by being physically absent, which is exactly why it degrades to human
discipline.

### 4.3 Availability during your own outage

When the host is down, the power is out, or the LAN is unreachable, the data must still be
readable. A cloud destination is readable from a phone. A local copy is not readable by a
machine that no longer boots.

### 4.4 And what is *not* unique to cloud

- **Verification independence** is often cited as cloud-only. It is not: any copy you can
  read from a second machine qualifies. Cloud makes it convenient.
- **Elastic capacity** without capex is real but is a financing property, not a
  durability one. A NAS you already own has no marginal cost per GB.
- **Removing hardware lifecycle risk** (RAID rebuild windows, drive replacement, UPS) is
  a genuine operational benefit and the strongest non-physical argument for paying.

## 5. What local storage does that cloud cannot — the symmetric list

| Property | Local | Cloud |
| --- | --- | --- |
| Marginal cost per GB | ~$0 after capex | recurring forever |
| Restore speed | LAN / NVMe | bounded by uplink; a 16 TB restore is a multi-day event on a home line |
| Dependency | none | vendor, account, payment method, and their continued existence |
| Privacy of the bytes | yours | theirs, under their jurisdiction |
| Capacity ceiling | fixed by purchase | elastic |

The last row of §4 and this table are why the correct answer is a **split**, not a winner:
small canonical data goes to cloud (§4.1–4.3 apply, cost is cents), bulk goes local (§5
wins, and durability of consumption-content is not worth recurring spend).

## 6. The 16 TB NAS, priced honestly

| Line | Cost |
| --- | --- |
| 4-bay chassis (Synology DS923+, diskless) | $619.99 |
| 4× 8 TB IronWolf | $1,319.96 |
| UPS (unclean shutdowns are the real indoor data-loss path) | $109.99 |
| Electricity 30 W avg × $0.256/kWh (Chile residential) | $67/yr |
| **5-year TCO, ~24 TB usable RAID5** | **≈ $2,386 → $477/yr, ~$19.9/TB-yr** |
| 5-year TCO with 4× 16 TB (~48 TB usable) | ≈ $3,666 → $733/yr |

**Covers:** drive failure, accidental deletion, LAN-speed restore.
**Does not cover:** fire, theft, flood, surge, ransomware on the LAN.

### 6.1 The finding that inverts the purchase

| At 16 TB | Per year |
| --- | --- |
| Hetzner BX41 (20 TB, offsite, append-only) | **≈ $526** |
| NAS 4×8 TB, 5-year amortised | **≈ $477** |

**A NAS is not meaningfully cheaper than Hetzner at 16 TB — and it is not offsite.** The
NAS purchase for *backup* purposes is dominated. It remains the right purchase for SMB
shares, direct-play media, 2.5GbE, and a restore measured in minutes; it should not be
justified by closing this gap, because it does not close it.

## 7. Recommendation ladder

1. **Now (7.6 GiB): R2 free tier, EU jurisdiction bucket**, `rclone copy` with a token
   that cannot delete. **$0.** Closes the media-metadata gap and finally implements
   ADR-047's offsite claim at no cost.
2. **At ~10 GiB: B2**, ~$0.40/mo at 68 GiB and **$7.51/yr at 100 GiB**, compliance lock,
   US jurisdiction. Choose R2 at $16/yr instead only if zero-egress certainty or EU
   jurisdiction is the binding constraint.
3. **From ~500 GiB: Hetzner BX11**, €3.20/mo, append-only via SSH forced command, GDPR.
   Unbeatable per TB until 20 TB.
4. **Media bulk does not go offsite.** 16 TB is ≈$526/yr forever for content whose value
   is consumption. Protect the **index and the curation** — mylar's 264 KB is already in
   `media-canonical-daily`. Back up the criteria, not the consequences of the criteria.
5. **If the NAS is bought anyway**, it is copy #2 indoors; the offsite leg still exists
   for the small canonical set.

**Rung 0, before any rung above:** Google Drive, OneDrive and iCloud are excluded by doctrine
rather than by arithmetic, and no ceiling they offer reopens them. §2.1 records the decision and
why client-side encryption does not rehabilitate them.

## 8. What this changes in the repo

- **ADR-047's "media needs no offsite" clause stays true for the bytes** and gains a named
  exception: the *index* of that media is canonical and is already protected. Its
  unimplemented "mirror offsite" claim acquires an implementation path (§7.1) at $0.
- The destination decision is **made**: R2 free tier for the canonical set, B2 as the
  paid escalation at 10 GiB, Hetzner as the bulk escalation above 500 GiB.
- The only missing input is the credential: a token minted by the owner, scoped to
  write-and-list. A token with delete rights would silently undo §4.2.

## 9. Operational shape (why this is a rule and a check, not a skill)

`rclone` is a **transport**, and a bucket-level mirror must not be mistaken for a second
backup plane. `backup-lanes.md` **R2** ("one byte, one lane", ADR-082 decision 1) forbids
a PVC being covered by two *lanes*; mirroring the bucket that Lane A already wrote to is
a **replication** of that output, not a second lane over the same byte, and it does not
re-open that rule. State the distinction explicitly in the rule text so nobody cites R2
against the mirror, or cites the mirror as evidence a workload is covered — it is not.

The mirror has exactly three failure modes:

| Failure | Control |
| --- | --- |
| `sync` deletes at the destination | the rule mandates `copy`, never `sync` |
| a credential with delete rights voids the design (§4.2) | capability check: attempt a delete, expect refusal |
| the mirror silently stops | **freshness alert**: newest object older than the window |

The third is the same defect class found in five Longhorn no-op groups and the OpenBao
CronJob: a scheduled job that stops running reports nothing. Without the freshness check
this would be a fourth `false clean`. That is why the artefact is a rule plus a check,
not a skill — a skill loads by description match and cannot detect silence.

## 10. Remaining uncertainty (do not treat as settled)

1. **Hetzner prices were not readable in page HTML** (client-side price API); the
   €3.20/€10.90/€20.80/€40.60 ladder comes from a Hetzner-hosted table plus three
   independent 2026 quotations. Confirm before committing money — every Hetzner figure in
   §3 and §3.1 depends on it.
2. **Scaleway's free tier contradicts itself** across its own pages (750 GB/90 days vs
   "75 GB every month" quoted by aggregators). Either way, not dependable.
3. **R2's 10 GB is not documented as version-inclusive**; with locks, real headroom at
   7.6 GiB is fewer than three versions.
4. **Infomaniak's object lock / append-only is undocumented**; do not assume it, and its
   jurisdiction (CH, FADP) is the only one here that is neither US nor EU.
5. **EUR→USD ≈ 1.08** and **CHF→USD ≈ 1.10** are assumptions, not sources.
6. **Infomaniak Ceph Object Storage is a new product, and the Swiss-Backup verdict does not
   transfer.** §2 prices *Swiss Backup* — an agent-based backup product whose CGU grants "90
   days free" and no permanent tier. Infomaniak now also sells **Ceph-based Object Storage**,
   which post-dates this survey and is a different product with a different contract: **trial
   credit only** (no permanent free tier either), **Keystone** identity with **no per-user
   differentiation** (so no scoped write-without-delete credential — T3's capability layer is
   unavailable), object lock only as a **compliance** feature, and roughly
   **EUR 11.70/TB/mo** on a **secondary** source. Nothing in §2's Swiss-Backup row carries
   over. It stays out of the ladder until the price is primary-sourced and the identity model
   is confirmed — at EUR 11.70/TB it is nearly double B2's $6.95/TB regardless.
7. **Mega S4 is a B2-class *paid* alternative, not a free tier.** S4 is MEGA's S3-compatible
   object product: `s3` backend, **IAM with explicit-deny** (so T3's capability layer *is*
   available, unlike everything in item 9), **EUR 3.50/TB/mo** — cheaper per TB than B2 — but
   its entry plan **Pro Flexi** carries a **EUR 15/mo floor**, i.e. ≈**27×** this cluster's
   ≈$6.70/yr bill, and there is **no free tier**. It is also **not zero-knowledge**: S4 is
   plain object storage, unlike MEGA's end-to-end-encrypted consumer products, so the
   "vendor holds ciphertext" property this page relies on for Ente does not apply here. A
   volume play, irrelevant below several TB.
8. **Internxt's paid Object Storage subscription is unresearched.** The wave-2 pass read
   Internxt's *Drive* free tier only. The S3-compatible object product has separate pricing
   and was not priced, so none of item 9's Internxt lines may be read as covering it.
9. **Wave-2 free tiers, read 2026-11-27 and one line each.** The protocol-level detail behind
   each row (which rung of T7 the backend can actually deliver, and whether any scoped
   credential exists) is now in `docs/research/cloud-provider-protocol-matrix.md`.

   | Candidate | Ceiling | Why it is not the destination |
   | --- | --- | --- |
   | **Koofr** | 10 GB forever | a **2-year inactivity deletion** and **app passwords that act as the full account** (T3 fails); its hash is also self-contradictory in rclone's docs |
   | **pCloud** | 2 GB, unlockable to 10 GB | **Swiss law** (neither US nor EU), **no free end-to-end encryption** — Crypto is paid *and* unsupported by rclone (issue 4053) — and account credentials only |
   | **MEGA** | **20 GB** | the only ceiling that would cover the 11.3 GB unit, but **no hashes and no modtimes** (T7 rung 1 is impossible), **login blocking under heavy use**, and a full-account password credential; jurisdiction (HU or Delaware) follows the signup channel |
   | **Proton Drive** | 5 GB | **Tier4 experimental** backend, account-password auth |
   | **Internxt** | 1 GB | **no hashes, no modtimes**, and rclone itself sits behind the paid Ultimate plan (help-centre article, 2026-01) |
   | **Dropbox** | 2 GB, US | delete is **inseparable from `files.content.write`**, so no write-without-delete credential exists (T3 fails) |

10. **Wave-2 verdict: the free-tier shelf is exhausted — no candidate survives the C1/C5 bar.**
    The bar is the shared object-store unit the offsite-mandatory classes draw on
    (`docs/conventions/backup-classes.md` §6: one bucket, **10.5 GiB = 11.3 GB**, which C1, C4
    and C5 all write into). Two independent reasons fail every candidate: (a) **every free
    tier mints a full-account credential**, so T3 — append-only as a capability — fails; and
    (b) the **minimum legal sharding unit is that one bucket** (B6), whose 11.3 GB **exceeds
    every ceiling in the set except MEGA's 20 GB**, and MEGA fails T3 (account password) *and*
    T7 (nothing to compare at rung 1, with login throttling on top). The §7 conclusion is
    therefore confirmed rather than revisited: **paid cents on B2 remain the answer**. Stacking
    free tiers would buy a mint, a rotation path, a remote definition, a freshness alert and a
    silent-stop failure mode *per provider*, to displace a bill of ≈$6.70/yr.
11. **Hetzner Object Storage clears T3 on paper — the one EU result that changes the
    comparison.** Unlike the Storage Box rows in §2 (SFTP, no scoping), the S3 object product
    documents per-action bucket policies: an Allow on `s3:PutObject` + `s3:GetObject` +
    `s3:ListBucket` without any `s3:DeleteObject*` is a genuine write-without-delete key
    (`docs.hetzner.com/storage/object-storage/faq/s3-credentials/`, "restrict the key
    permissions to specific actions"), plus Object Lock (legal hold + retention),
    versioning, lifecycle and SSE-C. So on capability it stands next to B2, under
    DE/EU jurisdiction instead of a US company — at roughly **EUR 11.70/TB/mo
    (secondary-sourced)** against B2's $6.95/TB/mo, i.e. ≈€11/yr vs ≈$6.70/yr at this
    payload, and with egress pricing still unread. It is therefore the named EU fallback
    (jurisdiction hardening, or B2 repricing), not a free-tier play: there is no permanent
    free tier to stack. Live-test before adopting: mint the scoped key, prove a denied
    delete, and confirm egress fees — documentation-read, not measured.

## References

- Vendor pages read 2026-11-25/26: `backblaze.com/cloud-storage/pricing`,
  `developers.cloudflare.com/r2/pricing`, `hetzner.com/storage/storage-box`,
  `scaleway.com/en/docs/object-storage/faq/`, `wasabi.com/pricing`,
  `idrive.com/s3-storage-e2/pricing`, `storj.io/pricing`,
  `infomaniak.com/en/swiss-backup/prices`
- CISA, *Data Backup Options* — the canonical statement of the offsite requirement
- Veeam backup best practice — the 3-2-1-1-0 framing (one **immutable** copy)
- `docs/research/storage-recoverability-taxonomy.md` — why the index is canonical
- `docs/conventions/backup-lanes.md` — R1–R10; R3 (same failure domain = rollback)
