# Cloud Storage Transport Standard

**Status:** Accepted
**Owner:** Offsite leg of the backup plane (storage)
**Machine-readable source:** `scripts/cloud-transport.sh` (verb allowlist + mandatory flags), `scripts/offsite-crypt.sh` (the crypt layer's shape, ceremony helper and rungs), `tests/scripts/test-cloud-transport.sh` and `tests/scripts/test-offsite-crypt.sh` (the invariants below, by effect)
**Verification:** `bash tests/scripts/test-cloud-transport.sh` · `bash tests/scripts/test-offsite-crypt.sh` · `bash scripts/offsite-crypt.sh --help` · `bash scripts/cloud-transport.sh --help`

## 1. Why this standard exists

rclone is **transport**. It moves bytes between a source we own and a
destination we rent, and it never becomes a destination of record. ADR-082 keeps
Velero/Kopia, Barman and the Longhorn S3 target as the lanes that own
recoverability; this convention owns only the leg that carries a lane's output
across a provider boundary.

The reason it needs a binding rule instead of a habit is a capability gap, not a
style preference:

- rclone v1.76.0 has **no read-only mode and no subcommand allowlist**
  (`rclone --help`, `rclone help flags`; evidence recorded in
  `odd/tasks/cloud-exit-transport.md` L3). Any credential handed to rclone can
  delete every object it can see.
- `--immutable` does **not** close that gap; rclone's own documentation says so
  (see T3).
- A mistyped source path makes `copy` a no-op that **exits 0**, which reads
  exactly like success (T4).

Everything in this document is therefore enforced by code — the wrapper's
allowlist and its injected flags — and the prose here explains *why* the code
looks like that. Where the two disagree, the code wins and the prose is a bug.

Split of ownership (read the owner, never restate it):

| Question | Home |
| --- | --- |
| Who owns a workload's bytes, and by which lane are they recoverable? | `docs/conventions/backup-lanes.md` |
| Which lane/class/vehicle for a specific app? | `docs/guides/storage-management.md` §5 |
| How do I run a transport operation without touching a destructive verb? | `.agents/skills/rclone-transport/SKILL.md` |
| What this document answers | the binding rules T1–T14 and how each is verified |

## 2. Rules

| # | Rule | Verified by |
| --- | --- | --- |
| **T1** | **rclone is transport, never a destination of record.** No restore procedure may name an rclone-copied path as the primary copy of a workload's bytes. A destination holds a *copy of a lane's output*, and the lane remains the recovery authority (ADR-082). | Any restore drill that cites a transport destination as its only source is a defect; §7 boundary |
| **T2** | **Every invocation goes through `scripts/cloud-transport.sh`.** The wrapper's verb allowlist is `copy check lsjson lsf size hashsum about version listremotes`; everything else exits 64 naming the refused verb. An interactive `rclone …` typed at a shell is a policy violation even when the verb is allowlisted, because the mandatory flag set (T4) is missing. | `tests/scripts/test-cloud-transport.sh` invariants (a) and (b) |
| **T3** | **Append-only is a credential capability, never a flag.** The destination key must be minted without delete or overwrite rights; a flag cannot substitute. rclone's documentation for `--immutable`: *"Files may still be deleted explicitly (e.g. `delete`, `purge`) or implicitly (e.g. `sync`, `move`)."* — with `--immutable` set, a deletion-capable credential still deletes. | Credential scope read back at the provider; §4 ceremony in the skill |
| **T4** | **Unattended runs carry the mandatory flag set.** `--ask-password=false` (rclone's default is `true`, *"Allow prompt for password for encrypted configuration (default true)"*, so an unattended run can block forever on a TTY-less prompt) and, on the transferring verb, `--error-on-no-transfer` (*"Sets exit code 9 if no files are transferred, useful in scripts"*). Exit 9 exists because `copy` of a mistyped source path transfers nothing and otherwise **exits 0** — a false clean. `--immutable` joins the set on `copy`. | `tests/scripts/test-cloud-transport.sh` invariant (c) |
| **T5** | **Destinations are dated, never a single mutable mirror.** Each run copies into a new dated prefix (`<remote>:<bucket>/<lane>/<YYYY-MM-DD>/`) and retention is an explicit count N. A mutable mirror overwrites the last good copy with the first bad one and destroys the evidence while doing it. | Prefix naming in the run record; byte arithmetic §5 |
| **T6** | **Freshness is proven, and silence is failure.** A transport leg is healthy only if a `copy` **and** a `check --one-way` both succeeded within the last 7 days. A missing line is a failure, never "probably fine" — the same defect class as `backup-lanes.md` R7. | Weekly run record + the alert that reads it (§8 open drift) |
| **T7** | **Two rungs of verification, and only one of them reads remote bytes.** `check --one-way` weekly compares hashes; it proves the manifest agrees, not that the provider stored intact bytes. `check --one-way --download` re-reads both sides and is the only rung that catches bit rot at the provider — quarterly, and before any deletion. | Run record: rung, date, result |
| **T8** | **A mirror is not a lane.** See §6: mirroring a lane's *output* is legal and makes no workload "covered"; feeding one byte from two producers is not. | `backup-lanes.md` R1/R2 cross-read |
| **T9** | **Three backends, three transports, no improvisation.** R2 (Cloudflare) and B2 (Backblaze) are S3-shaped or native; Hetzner **Storage Box** is SFTP on port 23 with no S3 endpoint and no server-side copy. Conflating Storage Box with Hetzner **Object Storage** produces a plan that cannot execute (§7). | Backend remotes in the operator's rclone config; skill §1 |
| **T10** | **No credential in a file, an argv, or a commit.** Remotes are configured through `RCLONE_CONFIG_<NAME>_<KEY>` environment variables, never a config written into the repo: rclone converts only the *case* of a remote name, so `-` and `.` are **not** turned into `_` and a remote named `cloud-exit.r2` needs `RCLONE_CONFIG_CLOUD-EXIT.R2_TYPE` ("characters such as `-` and `.` are not changed to `_`"). Use only letters, digits and `_` in a remote name. | `rg` for `RCLONE_CONFIG_PASS`/literal keys in the diff; skill §1 |
| **T11** | **The destructive verbs are refused in code, and the refusal is the policy.** `sync`, `delete`, `purge`, `move`, `moveto`, `deletefile`, `rmdir(s)`, `copyto`, `copyurl`, `bisync`, `cleanup`, `dedupe`, `backend`, `mount`, `serve`, `ncdu`, `touch`, `settier`, `config`, `selfupdate`, `link`, `test`, `rc`, `rcd`, `obscure`, `authorize`, `archive` — exit 64, naming the verb. Deleting at a destination is a **human** operation with a provider-side lifecycle rule or a console action, never a script step. | `tests/scripts/test-cloud-transport.sh` invariant (b) |
| **T12** | **A transfer that cannot be read back is not a transfer.** No leg is declared working from `copy`'s exit 0 alone; the pair in T6/T7 is the definition. | Run record |
| **T13** | **The destination stores ciphertext only, through ONE crypt layer over the WHOLE bucket.** A single `crypt` remote whose `remote` is the bare `<b2 remote>:<bucket>` (no subpath: per-class or per-lane splitting is what `backup-classes.md` B6 forbids) wraps file names with `filename_encryption = standard` while `directory_name_encryption = false` keeps the dated prefixes addressable for T5 and for retention. A prefix holding plaintext object names is a **defect**, not a transition state: it is detected by §9's shape check and removed by a human. | `tests/scripts/test-offsite-crypt.sh` invariants (a) and (c); §9 |
| **T14** | **Over a crypt layer rung 1 is ciphertext-only, so rung 2 is the only content proof — and it is byte-scoped.** rclone stores no hash of the plaintext for a crypt remote, so `check --one-way` compares sizes and nothing else: it is a *presence* signal, never reported as verification. `check --one-way --download` (rung 2) is the only proof that the provider returns the bytes it accepted, and it is refused before it starts when the prefix exceeds its byte cap, because a full-history read is a budgetary decision rather than an accident. Both rungs pair the source with **the run that wrote the prefix**; any later comparison reads a legitimate source change as corruption. | `tests/scripts/test-offsite-crypt.sh` invariant (d); §9 |

## 3. Verb blast radius

Every rclone verb that mutates or destroys a remote, what it destroys, and
whether the wrapper allowlists it. This table is the *reason* for the code
allowlist, not a second policy: T11 is the rule, the wrapper is the enforcement,
and "anything not allowlisted" is refused whether or not it appears here.

| Verb | What it mutates or destroys | Allowlisted |
| --- | --- | --- |
| `copy` | Adds objects at the destination and overwrites ones that differ. **Never deletes** at the destination (`copy` "Doesn't delete files from the destination"). With the mandatory `--immutable`, a modified existing object is an error instead of an overwrite. | **yes** |
| `check` | Nothing. Reads both sides. | **yes** |
| `lsjson` `lsf` `ls` `size` `hashsum` `about` `version` `listremotes` | Nothing. Reads only. | allowlist carries `lsjson lsf size hashsum about version listremotes`; `ls`/`lsd`/`lsl` are not in it (nothing forces a listing to be two of them) |
| `sync` | "Destination is updated to match source, including deleting files if necessary" — destroys every destination object absent from the source. A mistyped source is an empty source is a wiped destination. | no |
| `delete` | Removes the files in path (obeys filters). | no |
| `deletefile` | Removes one object. | no |
| `purge` | "Remove the path and all of its contents. Note that this does not obey include/exclude filters — everything will be removed." | no |
| `rmdir` / `rmdirs` | Removes directories (empty-only) — and with them the shape a retention count depends on. | no |
| `move` / `moveto` | Copies then **deletes the source**; "Files may still be deleted … implicitly (e.g. `sync`, `move`)". | no |
| `copyto` | Writes a single object at an exact path, overwriting it. | no |
| `copyurl` | Writes the body of a URL to a remote path. | no |
| `bisync` | "Perform bidirectional synchronization between two paths" — deletions propagate in **both** directions. | no |
| `cleanup` | "Empty the trash or delete old file versions" — destroys the version history that makes B2 append-only-ish. | no |
| `dedupe` | "Interactively find duplicate filenames and delete/rename them." | no |
| `backend` | Runs a backend-specific command; several backends expose `delete`, `restore` and lifecycle commands here. Arbitrary power under one verb. | no |
| `mount` / `serve` | Exposes the remote to a client that can then write or delete whatever the credential allows; the verb itself is not the blast radius, the client is. | no |
| `ncdu` | Interactive browser with delete keybindings. | no |
| `touch` | Creates/updates objects. | no |
| `settier` | Changes storage tier — on a metered provider, moves data into a billed class. | no |
| `config` / `obscure` / `authorize` | Rewrites credentials, mints obscured passwords, brokers an OAuth grant. | no |
| `selfupdate` | Replaces the binary, i.e. the enforcement point itself. | no |
| `link` | "Generate public link to file/folder" — an exfiltration surface, and on some backends it mutates ACLs. | no |
| `test` | Upstream test helpers, including ones that fill and delete. | no |
| `rc` / `rcd` | Remote-control API: every operation above behind an HTTP call. | no |
| `archive` / `convmv` / `checksum` / `cryptcheck` | Not destructive, but none of them is needed by the transport leg; refused to keep the surface as small as the job. | no |

Flags that imply deletion are refused as well (`--delete-excluded`,
`--delete-before`, `--delete-during`, `--delete-after`). Note that the spelling
`--auto-delete` used when this standard was requested is **not a global rclone
flag** in v1.76/v1.77; the real hazard behind it is the deletion family above
plus backend-specific `rclone backend delete`-style commands — both refused.

## 4. Append-only is a capability, not a flag

The only structural append-only control is what the key can do. Three layers
exist, in descending strength:

1. **Provider capability (the control).** A key minted with read+write and no
   delete, plus — where the provider offers it — Object Lock/bucket versioning
   with a retention window. This holds even against `sync`, `purge` or a leaked
   credential pasted into a shell.
2. **Wrapper allowlist (the in-code guard).** Refuses the verbs that delete, so
   an unattended job cannot reach them. It is a guard, not a capability: it dies
   with the wrapper.
3. **Flags (the weakest).** `--immutable` refuses to *modify* an existing
   object and is worth carrying on `copy`, but rclone states the limit itself:

   > Files may still be deleted explicitly (e.g. `delete`, `purge`) or
   > implicitly (e.g. `sync`, `move`). Use `copy --immutable` if it is desired
   > to avoid deletion as well as modification.
   >
   > — <https://rclone.org/docs/#immutable>

   `copy --immutable` is what the wrapper runs, so a modification surfaces as
   `Source and destination exist but do not match: immutable file modified.`
   That error is the *detector* of an upstream corruption, never the protection
   against a delete. Budget accordingly: the flag catches corruption, the key
   refuses destruction.

The ceremony that produces layer 1 is a human step (`.agents/skills/rclone-transport/SKILL.md`
§2): mint a scoped key per backend, with delete withheld, and store it in
OpenBao under the External Secrets contract, never in the rclone config.

## 5. Destination layout and the byte arithmetic

**Rule: dated prefixes plus a retention count.** One run, one new prefix:

```text
<remote>:<bucket>/<lane>/<YYYY-MM-DD>/
```

Never `<remote>:<bucket>/<lane>/current` as the *only* copy: a mirror destroys
the previous good copy before the new one is verified, so the failure window
contains no complete copy at all.

A dated full copy costs `S × (N + 1)` at peak — N retained prefixes plus the one
being written — where `S` is the size of the source per run. That inequality is
what makes the free-tier plan in `odd/tasks/cloud-exit-transport.md` S3
constraint-bound rather than preference-bound:

| Ceiling | Retention N | Predicted peak | Largest leg that fits |
| --- | --- | --- | --- |
| 10 GiB | 7 | `8S` | `S ≤ 1.25 GiB` |
| 10 GiB | 3 | `4S` | `S ≤ 2.5 GiB` |
| 10 GiB | 1 (yesterday + today) | `2S` | `S ≤ 5 GiB` |
| 10 GiB | 30 | `31S` | `S ≤ 330 MiB` |

Read the table before designing a leg: a 60 GiB media lane with N=7 needs
480 GiB at the destination, so it does not fit any free tier and its offsite
story has to be a paid destination or a smaller artefact (the index, per
`backup-lanes.md` class C). Derivatives (compressed, deduplicated, or an
already-incremental Kopia repository) change `S`, not the formula — with the
caveat that a dated prefix of a repository is only meaningful if the repository
is self-describing at that prefix.

Retention is executed by the **provider's lifecycle rule**, not by a script:
this is the reason `delete` is refused (T11). Deleting a dated prefix early is a
human action against the destination console.

## 6. Boundary with `backup-lanes.md` R2 ("one byte, one lane")

R2 governs **coverage of a workload's canonical bytes**: no PVC may be covered by
two lanes, because two lanes double the cost and leave two restore procedures
that disagree. A transport mirror is a different object:

- It reads the **output** of exactly one lane (a bucket, a repository prefix), not
  the workload's PVC. The lane remains the only producer.
- It therefore does **not** make a workload "covered". A workload whose verdict
  row says `kopia-velero` is covered because a Kopia `PodVolumeBackup` moved its
  bytes into the object store; a copy of that object store on a second provider
  changes *where the lane's output survives*, not *whether the lane exists*.
  Writing "covered: yes (rclone mirror)" in a verdict is a defect — the mirror
  would vanish with the lane it mirrors.
- It does not violate "one byte, one lane" for the same reason: the byte has one
  producer and one restore authority. It becomes a violation in exactly two
  shapes: (i) the mirror is fed from the source a second time, giving the same
  byte two producers; (ii) someone demotes the real lane and keeps the mirror as
  the only path back.

Consequence for the R1 verdict vocabulary: the transport leg never becomes a
verdict value. It appears in the "what the plane does not cover" table
(`backup-lanes.md` §6) as the answer to *"offsite is currently a fiction"*
(§7 item 1 there), and it carries its own freshness rule (T6) because a mirror
with no reader is the same defect as a lane with no alert.

## 7. The three supported backends

| Backend | rclone remote | Transport | Facts that change the procedure |
| --- | --- | --- | --- |
| **Cloudflare R2** | `type = s3`, `provider = Cloudflare`, `region = auto` | S3 API, no egress fee | `region = auto` is mandatory: a real region name is rejected. Server-side copy works. Free tier is small, so §5 arithmetic decides what fits. |
| **Backblaze B2** | native `type = b2` | B2 native API | A delete **hides** the version instead of destroying it; `--b2-hard-delete` (*"Permanently delete files on remote removal, otherwise hide files"*) is what turns a delete into destruction. Hiding costs stored bytes, so a delete that "freed" space did not. `rclone cleanup` is what empties those hidden versions — and it is refused (T11). |
| **Hetzner Storage Box** | `type = sftp`, port **23** | SFTP (subsystem over SSH) | **No S3 endpoint and no server-side copy**, so every move is a download+upload through the client, and `copy` between two prefixes on the same box costs the full byte count twice. Port 23 is the Storage Box's SSH port; the default 22 does not answer. **Hashes are conditional on the server, not on the protocol**: rclone computes a sum by running the remote's command, and the box's port-23 shell whitelists `md5sum`/`sha1sum`/`sha256sum`/`sha512sum` (rclone forum topic 54013), so T7's rung 1 is available *here* — while a plain OpenSSH SFTP host without those commands reports no hash at all and rung 1 silently degrades to a size comparison. There is no WORM on this backend at any layer: append-only is the forced-command ceremony, and confinement is a directory chroot (`docs/research/cloud-provider-protocol-matrix.md` §3.3). |

**Hetzner Object Storage is a different product**, not another name for the
Storage Box: it is S3-compatible and speaks the `s3` backend. A plan that says
"Hetzner" without naming which of the two is untestable — one has an S3 endpoint
and server-side copy, the other has neither. Name the product in every remote.

The three rows above are the *supported* set (T9), not the whole remote space. Which
other `rclone` backends can supply a rung-1 hash, a provider lock, or a
write-without-delete credential is measured per protocol in
`docs/research/cloud-provider-protocol-matrix.md`; a destination outside these three
is a T9 amendment, never an improvisation.

## 8. Freshness, and what is missing

T6 is the rule; this is the current state, recorded so no reader mistakes the
leg for instrumented:

1. **No leg is wired yet.** This standard, its wrapper and its test exist; no
   destination remote, no scheduled `copy`, no freshness alert. T6 and T7 have no
   reader today — the same shape `backup-lanes.md` §7 item 3 records for the
   Velero plane, and it is a defect here for the same reason. *(2026-11-29: the
   leg now exists — `apps/backup/offsite-mirror/`, ADR-154 — and the destination
   is ciphertext-only through the crypt layer of §9. The **freshness reader is
   still missing**, so this item stays open in the part that matters: a nightly
   `copy` nobody watches is the same defect as no `copy`.)*
2. **The read-back rung has never run.** `check --one-way --download` has been
   specified, not executed; until it runs once against each backend, the claim
   "the provider stores what we sent" is unverified.
3. **Retention execution is unowned.** Provider lifecycle rules are console
   state, outside git and outside any reconciliation, so N in §5 is a declaration
   until someone compares stored bytes to `S × (N + 1)`.

## 9. The crypt layer (T13/T14)

`scripts/offsite-crypt.sh` carries the one layer that makes the destination
ciphertext-only. It is a **layer over the same destination**, not a fourth
backend: the remote is still B2, the credential is still the one mirror key
(ADR-154 d3), and nothing in T9 changes — **a `type = crypt` remote wrapping the
existing `b2` remote is a wrapper, not a provider**, so reading it as a T9
amendment would be a misreading of both rules. The only new fact is that the
objects in the bucket are ciphertext and the names are ciphertext.

### 9.1 Why one remote over the whole bucket

| Constraint | Shape | Reason |
| --- | --- | --- |
| One remote, one key | `RCLONE_CONFIG_ATHANOR_B2_CRYPT_REMOTE = athanor_b2:athanor-offsite-backups` | `backup-classes.md` B6: the bucket is one dataset. A crypt remote per lane would need a key per lane and a restore that reassembles both — the split B6 exists to forbid. `env-check` refuses a `remote` with a subpath |
| File names encrypted | `FILENAME_ENCRYPTION = standard` | File names are where the object's identity lives — a WAL segment, a Kopia pack id, a dump's timestamp, a photo's object id. rclone's default is `off`, so this is declared explicitly |
| Directory names readable | `DIRECTORY_NAME_ENCRYPTION = false` | T5's dated prefixes and retention by name must stay addressable. `rclone`'s default is `true`, so this is **declared explicitly**; `env-check` refuses it unset, because a default change would silently encrypt the prefixes and break retention, freshness and every `--prefix` argument |

**What stays visible at the provider, deliberately.** With directory names in
clear, the readable surface is wider than "the dates": B2 (and anyone holding a
listing credential) can see the dated prefix names (hence the cadence and the
retention window), **the directory tree under them** — `forgejo/`, `velero/`,
`openbao/`, `ente/`, `miniflux/`, `longhorn/`, `headscale/` and their
sub-directories, i.e. the lane layout and which apps the mirror carries — the
object count per prefix, each object's ciphertext size (±32 B of header per
object), and modification times. rclone has no per-level switch, so the choice
is all-or-nothing at the directory level and tooling wins. What the layer
actually hides is **the content and every FILE name** — and the file names are
where the identity lives (a WAL segment, a Kopia pack id, a dump's timestamp, a
photo's object id). That is accepted and recorded here so it is not
rediscovered as a surprise: **the layer hides content and file names, not the
lane layout, the object count or the timing of a mirror.** Hiding the dates
would cost every name-based tool.

**The double-encryption overhead is accepted, not overlooked.** `forgejo/`,
`ente/` and `velero/` already hold Kopia/Barman ciphertext; wrapping them again
costs CPU on the transport pod (AES-NI, negligible at ~5 MB/s) and adds **one
more key that a restore needs**. Two keys, two custody rules: the producer's key
stays where its lane already keeps it, the crypt passphrase is C4 material with
an air-gapped copy (`backup-classes.md` B9). Losing either makes the offsite
copy unreadable, and that is why §9.3's drill opens an object with the
air-gapped key only.

### 9.2 The ladder, honestly

`rung 0` is a shape gate, not a verification rung — it says nothing about bytes.

| Step | Command | Cadence | What it proves | Egress |
| --- | --- | --- | --- | --- |
| 0 — shape | `offsite-crypt.sh shape` | every run, and at the flip | Every stored object name is ciphertext, every object decodes with the configured key, raw and decoded listings correspond 1:1, no prefix is empty. **Name-level only** | listing calls |
| 1 — presence | `offsite-crypt.sh verify --rung 1 --prefix <date>` | in the run that wrote the prefix | The objects that run wrote are present at the destination with matching **sizes**. No hash is compared (rclone stores no plaintext hash for a crypt remote), so this is never a content proof | ≈0 (metadata) |
| 2 — content | `offsite-crypt.sh verify --rung 2 --prefix <date>` | weekly, in the run that wrote the prefix | Every byte read back through the crypt layer equals the source; the crypt layer authenticates each chunk, so a mangled or truncated object fails | ≈`S` per read |

**The egress arithmetic, written down.** B2 grants download equal to 3× average
stored bytes per month (`docs/research/offsite-destination-roi.md`). At the
retained peak `S × (N + 1) = 8 × 10.5 GiB ≈ 84 GiB` (`backup-classes.md` §6),
the allowance is ≈**252 GiB/month**. A weekly rung 2 on the latest prefix costs
`S ≈ 10.5 GiB` per read ⇒ **≈45 GiB/month, ~18% of the allowance**, and the
remainder is left for a restore. Two consequences:

- A **full-history** read (all 8 prefixes ≈ 84 GiB) is affordable **once a
  quarter at most** (84 GiB in one month, 33% of the allowance, or 28 GiB/month
  amortised) and is not something a schedule should drift into: `--rung 2`
  refuses (exit 78) when the measured prefix exceeds its cap, so raising the cap
  is a written decision.
- A full-history *comparison* is deliberately **not implemented**, and the
  reason is structural rather than budgetary: `check` pairs two snapshots. The
destination holds snapshots; the source holds one moving state. Comparing an
older prefix with today's source reports every object added since that run as a
difference — a red that means nothing, which trains an operator to ignore the
red. The content proof for an older prefix is therefore the **quarterly
decrypt-and-restore drill on a fresh device** (`docs/guides/velero-kopia-verification.md`
§"The offsite leg's restore drill"), which needs no source at all.

### 9.3 The key is C4 material, and the ceremony is one human step

The passphrase is created **offline by the operator** (diceware or equivalent)
with an air-gapped copy — it is the same custody class as an Ente recovery key
(`backup-classes.md` C4/B9). The agent never generates it, never sees it and
never prints it. The mechanistic path is exactly one command:

```sh
scripts/offsite-crypt.sh obscure          # passphrase on stdin → obscured form on stdout
```

- It refuses a terminal (no prompt, so nothing is transcribed), an empty stdin,
a passphrase under 20 characters, a multi-line paste, an argument-form call
(`obscure <passphrase>` puts the value in `/proc` for every local user) and
input that is *already* obscured (double-obscuring produces a key nothing can
be decrypted with).
- The output is the only thing that reaches OpenBao, through the contract
ceremony: `generator: human-ceremony`, value staged in `/tmp` and delivered by
stdin redirection. The CronJob consumes the obscured form as
`RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD` and nothing else.
- **Obscuring is not encryption.** Anyone holding the obscured value can read the
bucket; OpenBao must hold it because the pod must, and the air-gapped plaintext
is the copy that survives losing the cluster. That asymmetry is the accepted
risk, stated rather than hidden.

The full step order, the contract proposal, the manifest diff and the pre-flip
cleanup live in `docs/guides/offsite-crypt-ceremony.md`.

### 9.4 `cryptcheck` stays refused

rclone's `cryptcheck` is the verb that compares plaintext hashes, and T11 refuses
it. It is not re-admitted for this layer: a crypt leg lives on rung 2, and adding
a verb back to the transport surface to make a cheap rung appear would trade a
blanket allowlist for one convenience. `tests/scripts/test-offsite-crypt.sh`
asserts no invocation ever reaches `cryptcheck`.

## References

- ADR-082 — Velero + Kopia plane; rclone is transport, no byte backed up twice
- ADR-047 — the 4-bucket taxonomy a destination layout must not contradict
- ADR-088 and `docs/conventions/external-secrets-contract.md` — where a backend
  credential is stored, never printed
- `docs/conventions/backup-lanes.md` — R1/R2 and the lane matrix this standard
  defers to (§6)
- `.agents/skills/rclone-transport/SKILL.md` — the operator procedure
- `scripts/cloud-transport.sh`, `tests/scripts/test-cloud-transport.sh` — the
  enforcement and its invariants
- `scripts/offsite-crypt.sh`, `tests/scripts/test-offsite-crypt.sh` — the crypt
  layer (T13/T14): shape check, ceremony helper, honest rungs
- `docs/guides/offsite-crypt-ceremony.md` — the human ceremony that lands the key
  and flips the leg, with the manifest diff as a proposal
- `docs/research/cloud-provider-protocol-matrix.md` §3.7 — why a crypt layer has
  one rung and not two
- Upstream rclone documentation, read for every claim above:
  <https://rclone.org/docs/> (`--immutable`, `--error-on-no-transfer`,
  `--ask-password`, environment-variable remotes), <https://rclone.org/flags/>,
  <https://rclone.org/commands/rclone_check/>, and the per-verb pages for
  `sync`, `move`, `delete`, `purge`, `bisync`, `cleanup`, `dedupe`
