# Cloud provider × protocol matrix: what a "verified" copy actually costs

**Status:** reference (research) — evidence, not a rule. The binding rules are T1–T14 in
`docs/conventions/cloud-storage-transport.md`; this page only says what each remote can and
cannot deliver to them.

**Evidence class:** three read-only scout passes on 2026-11-27 over rclone's backend
documentation, one rclone forum topic, one upstream issue and one vendor help-centre article
(identified in §5). No provider account, no credential, no byte transferred, no cluster write:
every row is **documentation read, not measured**. Where that distinction matters it is said
so, and §2 marks the cells that stay unverified as *unverified* instead of guessing.

## 1. Why the matrix exists

`cloud-storage-transport.md` **T7** (`:51`) specifies two rungs of verification against a
destination: rung 1 is `check --one-way`, a **hash** comparison over listings; rung 2 is
`check --one-way --download`, which re-reads remote bytes and is the only rung that catches
bit rot at the provider. T7 is written as if a hash were always there.

It is not. In the remote set actually considered for this cluster:

- two backends expose **no hash at all** and no modification time, so rung 1 collapses to a
  size comparison;
- one exposes a hash that is **not an MD5** (Dropbox's own content hash), and multipart ETags
  on S3 are not the object's MD5 either;
- one backend's documentation **contradicts itself** about whether it has a hash (Koofr);
- one has a hash whose availability depends on the **server**, not on rclone (SFTP);
- and a `crypt` layer changes what the hash is *of*, so the comparison rung 1 performs is no
  longer the one the rule means.

Recording a size-only comparison as "rung 1 PASS" is a coverage lie of exactly the class T12
forbids (`copy` exit 0 is not a transfer). This page is the per-protocol answer to "what does
rung 1 mean here, and what is left when it cannot run".

## 2. The matrix

`Tier` is this page's own shorthand for how much of T7 a remote can deliver — **not** a
vendor term and not an rclone term (see §6 item 1): `Tier1` = a real hash at rung 1 on a
mature backend; `Tier2` = runnable, but the rung-1 signal is missing, flaky or unverified;
`Tier4` = experimental backend. `local` is not a destination at all.

| Remote (`type`) | Protocol | Tier | Rung-1 hash | ModTime | Append-only: provider lock / credential capability | Consequence for the procedure |
| --- | --- | --- | --- | --- | --- | --- |
| **`s3`** (S3-compatible: R2, B2 via S3, others) | HTTPS S3 API | **Tier1** | **MD5 / ETag** — *with the trap that a multipart upload's ETag is not the object's MD5* | yes | Object Lock **yes** where the provider implements it; **IAM scoping yes** — a policy can deny the delete actions. Two exceptions: **R2 exposes no Object Lock in its S3 API**, and R2 tokens cannot be minted write-without-delete (§3.1) | rung 1 is available, but a mismatch report must say *which* hash was compared before anyone treats it as corruption |
| **`b2`** (native) | B2 Native API | **Tier1** | **SHA1** per file (large files carry a list of SHA1s) | yes | Object Lock **exists** (governance/compliance) but **rclone exposes no control for it**; append-only by capability: `b2_create_key` takes capabilities as an explicit list, so `listFiles` + `readFiles` + `writeFiles` **without `deleteFiles`** is mintable — the **only explicit write-without-delete credential in this whole set** (§3.2) | the lock is a console/API ceremony outside rclone; the capability is the control the transport can actually carry (ADR-154 d3/d4) |
| **`sftp`** | SSH subsystem | **Tier1** | **conditional**: available only if the *remote* exposes the sum command; Hetzner Storage Box on port 23 whitelists `md5sum`/`sha1sum`/`sha256sum`/`sha512sum` (forum topic 54013), so rung 1 works **there**, while a bare OpenSSH host without those commands degrades to size-only | yes | **no WORM at any layer** — it is a filesystem; append-only is the SSH forced-command ceremony, never a provider lock. Confinement is a directory chroot only | the same remote type yields two different verification strengths; name the host, not the protocol (§3.3) |
| **`local`** | local filesystem | **not a tier** | yes (but it proves nothing about survival) | yes | none | **source only, never a destination**: same failure domain as the data it copies, so it fails the offsite test `docs/research/offsite-destination-roi.md` §4.1 states |
| **`webdav`** | HTTPS WebDAV | *unverified* | **vendor-conditional** — rclone reports a hash only where the server exposes one, so the same `type` means different things per vendor | *unverified* | **no lock**; the credential is the **account's own user/password**, so there is nothing to scope | cannot be assumed to reach rung 1 at all; a WebDAV destination needs a per-vendor measurement before it is named in a plan |
| **`koofr`** (native) | Koofr API | **Tier2** | **unverified and self-contradictory**: the rclone overview table lists `md5`, the backend page lists none — treat as "no hash" until one `rclone hashsum` run prints one | yes | no capability scoping — an app password acts as the account | a plan that needs rung 1 cannot cite Koofr until the hash is seen |
| **`pcloud`** | pCloud API | **Tier1** | **MD5 + SHA1 in the US region; SHA1 + SHA256 in the EU region** — the region decides which hash rung 1 reads | yes | no capability scoping — account credentials; the paid **Crypto** add-on (client-side encryption) is **not supported by rclone** (§3.4) | a hash comparison across a region change compares different algorithms; client-side encryption is unavailable through the transport |
| **`dropbox`** | Dropbox API | **Tier1** | **Dropbox's own content hash** — block-wise, *not* the file's MD5, and not comparable to any other backend's | yes | **no write-without-delete**: delete lives inside the `files.content.write` scope, so the write scope *is* the destroy scope | rung 1 compares Dropbox-hash to Dropbox-hash only; T3 cannot be satisfied here by minting a narrower credential |
| **`jottacloud`** | Jottacloud API | **Tier2** | **MD5**, but the backend's integration tests are documented flaky | yes | no capability scoping | a single rung-1 mismatch is not yet evidence of corruption; the signal is noisy by construction |
| **`mega`** | MEGA API | **Tier2** | **none — no hashes and no modtimes** | **no** | no capability scoping — the account password *is* the credential | **rung 1 is size-only**; MEGA also documents **login blocking under heavy use**, so a scheduled read-back risks auth throttling (§3.5) |
| **`internxt`** | Internxt API | **Tier2** | **none** | **no** (`ModTimeNotSupported`) | no capability scoping | **rung 1 is size-only**; and rclone access is gated behind the paid Ultimate plan (help-centre article, 2026-01), so the "free tier" reading is stale at best (§3.6) |
| **`protondrive`** | Proton Drive API | **Tier4** | *unverified* — experimental backend | *unverified* | no capability scoping — **account password** auth | fails T3 twice over: nothing can be scoped, and a full account password is what would sit in the cluster |
| **`crypt`** (a layer over any of the above) | rclone crypt | — | hashes are **not stored for crypt** (<https://rclone.org/crypt/>), so a crypt-level `check` does **not** compare plaintext — it compares sizes | inherited | inherited | **one rung that reads bytes**: the verb that compares plaintext hashes is `cryptcheck`, which `scripts/cloud-transport.sh` refuses (`:65`, refused set at `cloud-storage-transport.md` `:91`). Implemented as T13/T14 (`scripts/offsite-crypt.sh`): rung 1 is size-only and self-labelled, rung 2 is the only content proof (§3.7) |

## 3. What each row changes, in prose

### 3.1 S3 is a protocol, not a provider (and R2 is the exception)

S3-compatible is the strongest member of the set: a real MD5/ETag, modification times, object
lock where the provider implements it, and — on providers that speak IAM — a policy that
denies `DeleteObject`/`DeleteObjectVersion`, which is T3's capability layer reached through a
policy language instead of a capability list.

**R2 breaks that last point in two places at once.** Its S3 API exposes **no Object Lock**, and
a Cloudflare API token cannot be minted write-without-delete for the S3 endpoint. The escape is
**bucket locks set out-of-band through the Cloudflare API** — a console/API ceremony outside
the transport, not a `copy` flag and not something `scripts/cloud-transport.sh` can carry. So
"R2 is append-only" is a statement about a bucket configured by a human, never about the
credential the cluster holds.

The multipart caveat is the other trap: an object uploaded in parts has an ETag of the form
`<hex>-<parts>`, which is not its MD5, so a mismatch report from rung 1 must first say which
hash was compared.

### 3.2 B2 native: the lock nobody in rclone can reach, and the capability nobody else has

Two facts pull in opposite directions and both are load-bearing:

1. B2 **has** Object Lock (governance and compliance modes), but **rclone exposes no lock
   control** — the backend documents no command for it. A lock is therefore a provider-console
   action, invisible to the transport.
2. B2's `b2_create_key` takes capabilities as an explicit enumeration (`listFiles`,
   `readFiles`, `writeFiles`, `deleteFiles`, …), which makes **write-without-delete a mintable
   product** rather than a policy exercise. That property exists in no other remote in this
   matrix.

That combination is why `docs/adr/154-backblaze-b2-as-offsite-destination.md` (d3/d4) chose the
credential over the lock: the lock is irreversible at bucket level, while the capability is
revocable and the pruner key can stay outside the cluster.

### 3.3 SFTP: the hash depends on the server, and the confinement is only a chroot

rclone's `sftp` backend computes sums by running a command **on the remote**. If the server
does not offer it, the backend reports no hash and rung 1 degrades to size — silently, because
`check` still exits successfully when it has nothing to compare.

The Hetzner **Storage Box** is the case where it works: its port-23 shell whitelists
`md5sum`, `sha1sum`, `sha256sum` and `sha512sum` (rclone forum topic 54013), which is enough for
rung 1. The same protocol on a plain OpenSSH host is not the same capability, so a plan naming
"sftp" without naming the host is untestable — the same defect
`cloud-storage-transport.md` §7 already records for "Hetzner" without naming which product.

There is no WORM here at any layer: append-only is the forced-command ceremony
(`rclone serve restic --stdio --append-only`), and confinement is a directory chroot with no
server-side copy.

### 3.4 pCloud: the hash depends on the region, and Crypto is not an option

pCloud publishes **MD5 + SHA1** for US-region accounts and **SHA1 + SHA256** for EU-region
accounts, so a rung-1 comparison is algorithm-dependent on a choice made at account creation —
the same class of trap as B2's immutable region. The **Crypto** client-side encryption add-on
is paid and **not supported by rclone** (upstream issue 4053), so "pCloud gives us encryption"
is false for this transport: whatever the client does, `copy` sees plaintext objects.

### 3.5 MEGA: rung 1 does not exist, and the login is the availability risk

MEGA exposes **no hashes and no modification times**, so rung 1 is a size comparison and
nothing more — a truncated upload of the same size, or a same-size corruption, passes. On top
of that, MEGA documents **login blocking under heavy use**, which is a direct risk to any
scheduled read-back: the throttled run reports an error, and a watcher that only reads the exit
code of the *previous* successful run sees nothing. This is a candidate for a paid tier at
20 GB and it is still a bad destination for a *verified* leg.

### 3.6 Internxt: no hashes, no modtimes, and a paywall newer than the survey

Internxt reports **no hashes** and sets `ModTimeNotSupported`, so rung 1 is size-only there
too. Separately, its own help centre (article dated 2026-01) states rclone integration requires
the paid **Ultimate** plan — which makes the free-tier reading of Internxt stale rather than
merely weak. §4 item 4 keeps the age of that article explicit.

### 3.7 crypt: the hash is of the wrong bytes, and the right verb is refused

Over a `crypt` remote, rclone stores its own hashes of the **encrypted** stream. `check` on a
crypt remote therefore compares crypt-level hashes: it proves the ciphertext matches, which is
not the same claim as "the plaintext survived". The verb that compares plaintext-side hashes is
**`cryptcheck`**, and `scripts/cloud-transport.sh` refuses it (`:65`) as part of the deliberate
small surface `cloud-storage-transport.md` `:91` lists.

The consequence is structural, not a preference: **a crypt leg has only rung 2**
(`check --one-way --download`), which re-reads remote bytes. There is no cheap hash rung to
schedule, so do not report a crypt `check` as if it were T7 rung 1.

**Now implemented, and the terminology is fixed by the rules.** The cluster's offsite bucket runs
exactly this layer (`scripts/offsite-crypt.sh`, T13/T14 in `cloud-storage-transport.md` §9), and the
measured reading is narrower than "hashes of the encrypted stream": rclone stores **no hash of the
plaintext** for a crypt remote, so a `check --one-way` through it compares **sizes only** — a
presence signal, which §9.2 calls *rung 1, ciphertext only* and never "verified". Content proof is
rung 2, byte-capped before it reads, weekly on the latest prefix and quarterly as a single-object
decrypt drill on a fresh device rather than a full-history comparison: `check` pairs two snapshots,
and the destination holds snapshots while the source holds one moving state, so an old prefix
compared with today's source turns every legitimate change into a false red.

## 4. Findings (ids local to this page)

1. **The cheap rung is protocol-dependent, and a size-only result is not a verified copy.**
   MEGA and Internxt have no hash to compare; reporting their size comparison as rung 1 PASS is
   a coverage lie of the same class as an unread freshness line (T6).
2. **Name the hash, not "hash".** S3 multipart ETags, Dropbox's content hash, and crypt-level
   hashes are three different things; only pCloud's MD5 and B2's SHA1 are comparable to
   themselves across runs.
3. **Append-only is the credential's property, and the set has exactly two forms of it**: an
   S3 IAM policy denying deletes (providers that speak IAM; **not** R2 tokens) and B2's
   `b2_create_key` capability list. Every other candidate in §2 mints a **full-account
   credential** — Dropbox's write scope *includes* delete, and the rest are account
   passwords or app passwords that act as the account. That is why T3 fails outside S3/B2.
4. **A provider lock rclone cannot touch is a console ceremony, not a transport control.** B2
   has Object Lock and exposes none; R2 has none in its S3 API and sets bucket locks
   out-of-band. `copy` can never carry a lock.
5. **A crypt leg trades rung 1 away.** `cryptcheck` is refused, so the plaintext comparison is
   the download rung only.
6. **`local` is a source, never a destination** (ROI §4.1) — listed here only so a plan cannot
   mistake "same filesystem" for "verified and offsite".

## 5. Sources read (and their shape)

- rclone backend documentation, per remote (overview hash/modtime table plus the individual
  backend pages): <https://rclone.org/overview/>, <https://rclone.org/s3/>,
  <https://rclone.org/b2/>, <https://rclone.org/sftp/>, <https://rclone.org/webdav/>,
  <https://rclone.org/koofr/>, <https://rclone.org/pcloud/>, <https://rclone.org/dropbox/>,
  <https://rclone.org/jottacloud/>, <https://rclone.org/mega/>, <https://rclone.org/internxt/>,
  <https://rclone.org/protondrive/>, <https://rclone.org/crypt/>
- Storage Box shell whitelist: rclone forum topic 54013 (`md5sum`/`sha1sum`/`sha256sum`/
  `sha512sum` permitted under the port-23 shell)
- pCloud Crypto and rclone: upstream issue 4053
- Internxt rclone-on-paid-plan statement: Internxt help-centre article dated 2026-01
- In-repo: `docs/conventions/cloud-storage-transport.md` (T3, T7, T9, T11, T12; §7 backend
  table), `scripts/cloud-transport.sh` (allowlist), `docs/adr/154-backblaze-b2-as-offsite-destination.md`
  (d3/d4), `docs/research/offsite-destination-roi.md` §2 and §10, `docs/conventions/backup-classes.md`
  §6 (the 10.5 GiB bucket that decides what has to fit)

## 6. Open unknowns

1. **The tier labels are this page's summarisation**, not a term from rclone or any vendor. A
   reader who needs the provider's own words must go to the backend page; the label only says
   how much of T7 that backend can carry. The same caveat is weaker but present for the
   `ModTime` column and the API names: they come from rclone's overview table rather than from
   a run, so they are the least load-bearing cells here — re-read `/overview/` when a remote is
   actually configured.
2. **Koofr's hash is contradicted by its own documentation** — the overview lists `md5`, the
   backend page lists none. Only a `rclone hashsum` run against a real remote settles it, and
   that needs a credential this pass did not have.
3. **The Storage Box whitelist is one forum report (topic 54013)**, not a Hetzner document.
   Confirm with `rclone hashsum` against the box when the remote exists — and note it says
   which commands the *shell* permits, not that every sum is computed server-side cheaply.
4. **The Internxt paywall statement is a 2026-01 help-centre article**, ~10 months old at this
   writing; a plan change after that date is invisible to a docs read.
5. **Jottacloud's flakiness is documented in rclone's own test notes**, not reproduced here; no
   local failure was measured.
6. **MEGA's login-blocking severity is unmeasured** — the documentation says heavy use blocks
   logins; what "heavy" means for a nightly leg is unknown.
7. **The pCloud region→hash mapping is read from the backend page**; it was not confirmed
   against a live account, and the region is fixed at account creation.
8. **WebDAV is a family, not a protocol**: the cells marked *unverified* stay unverified until a
   specific vendor is named and measured.
