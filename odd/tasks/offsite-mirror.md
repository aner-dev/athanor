# offsite-mirror

The first working offsite leg: `athanor-backups` mirrored to a Backblaze B2 bucket, driven by
the rclone transport harness that already landed. Destination and credential decisions live in
ADR-154; the transport rules live in `docs/conventions/cloud-storage-transport.md` (T1-T12) and
the class model in `docs/conventions/backup-classes.md` (C1-C7). This feature implements them
and nothing here may contradict them.

## Specs

**S1 — one bucket, named for provenance.** Quoted: "`athanor-offsite-backups` se llama." The
destination mirrors `athanor-backups` and carries no class-specific bucket. A second bucket is
justified only by different retention, different key custody, or a different source bucket, and
none of those holds today. Pattern: `athanor-offsite-<source-bucket>`.

**S2 — the documents currently understate the payload, and that is corrected first.** Measured
2026-11-26 inside RustFS: `forgejo` 4.4 G, `miniflux` 4.1 G, `ente` 2.0 G, `velero` 43 M,
`longhorn` 12 M, `openbao` 2.5 M, `headscale` 16 K — **≈10.5 GiB total**, not the 7.6 GiB that
`backup-classes.md` §1 and ADR-154 d5 both state. At N=7 the peak is `S × (N+1)` = 8 × 10.5 GiB =
84.0 GiB (90.2 GB decimal), of which 80.2 GB is billable past the 10 GB free tier: ≈$0.56/mo,
≈$6.70/yr. The correction lands before any CronJob exists, because a transfer ceiling computed
from a false payload is a ceiling that fires or never fires.

**S3 — credential shape.** Quoted (ADR-154 d3): the mirror key carries `listFiles`, `readFiles`,
`writeFiles` and **no `deleteFiles`**; the pruning key never enters the cluster. A key whose
capability set is wrong voids the design and no amount of wrapper code repairs it. The value is
seeded through the contract ceremony; it never appears in a manifest, a log, or a transcript.

**S4 — the job.** Quoted: "ejecutá todo, perfecto. Hacelo en paralelo con sub-agentes, autorizo
todo." A CronJob runs `scripts/cloud-transport.sh copy` — never `sync` — into a dated prefix
`YYYY-MM-DD/`, retains N=7 prefixes, carries `--error-on-no-transfer` (exit 9) and a hard
`--max-transfer` ceiling, and fails loudly rather than reporting a silent empty run.

**S5 — proof, not assertion.** Three invariants, each demonstrated by effect: the newest object
is younger than the freshness window; a delete attempted with the mirror credential is
**refused**; and `rclone check --one-way` reports no differences. Silence is a failure, which is
how five Longhorn no-op groups and the OpenBao CronJob went unnoticed.

**S7 — a Backblaze operator skill.** Quoted: "puedes hacer el research para crear la backblaze a gentic skill para todo el flujo de agentic cli and or through api calls configuration of backblaze y también el contexto curado de que es backblaze en si y como lo estoy usando en el cluster". Deliver `.agents/skills/backblaze-operator/SKILL.md` in house shape: the curated WHAT (what B2 is, and its exact role here — offsite leg of `athanor-backups` per ADR-154), the **key model** stated with the capability trap made unmissable (a master key carries `deleteFiles`, `deleteBuckets` and `writeKeys`, so it can mint keys and destroy history; only a bucket-scoped application key without `deleteFiles` may enter the cluster), where the Key ID and the Application Key are obtained and the fact that the application key is shown **once**, the non-interactive configuration shape (`RCLONE_CONFIG_*` per transport T10 and the B2 native backend), the read-only verification ladder, and the failures worth recognising. It must not duplicate `docs/conventions/cloud-storage-transport.md` or ADR-154 — reference them.

**S6 — origin hygiene blocks the first mirror.** `miniflux` holds 3.8 GB of WAL for a **28 MB**
database over 46 hours — 36% of the whole offsite payload is one RSS reader's write-ahead log.
Mirroring that before it is understood would export a defect at a week of history. The mirror may
be written and tested against a small prefix, but the full run waits on the origin diagnosis.

## Tasks

| ID | Spec | Route | Outcome |
| --- | --- | --- | --- |
| T1 | S2 | parent | correct the measured figures in `backup-classes.md` and ADR-154 |
| T2 | S3 | worker | contract entry + ExternalSecret projecting `rclone.conf` |
| T3 | S4 | worker | CronJob with dated prefix, N=7, caps, loud failure |
| T4 | S5 | worker | `tests/scripts/test-offsite-mirror.sh` |
| T5 | S6 | explore | miniflux WAL diagnosis; fix is a separate decision by the owner |
| T7 | S7 | worker | a Backblaze operator skill: what B2 is, the key model, and the agentic flow |
| T8 | S3 | parent | activate the ExternalSecret and the app once the ceremony has written the payload |

## Log

L1 — "revisá entonces la miniflux-db y storage strategy, ya que lo desplegué hace solo 3 dias,
asi que quiza esta mal configurada y demasiado espacio/storage usado" + "ejecutá todo, perfecto.
Hacelo en paralelo con sub-agentes, autorizo todo" + the bucket name.
L2 — ADR-154 is merged (`docs/adr/154-backblaze-b2-as-offsite-destination.md`); the transport
harness is merged (`scripts/cloud-transport.sh`, `tests/scripts/test-cloud-transport.sh`,
`docs/conventions/cloud-storage-transport.md`). This feature consumes both and adds no rule of
its own.
L3 — measured payload breakdown and the 10.5 GiB correction (S2). Three paths exist for the same
CNPG cluster in the bucket (`converged/`, `miniflux-db/`, `miniflux-restore-proof/`), which is
evidence for a prior instance or a restore drill rather than a clean first install.
