# Backup plane extensions: ROI of kopiur and of a Kopia UI

Two proposals evaluated against the plane that already runs here: the `kopiur`
operator (`github.com/home-operations/kopiur`) and a UI over the Kopia repository
(first-party `kopia server --ui`, or `joachimdalen/kopia-alternate-ui`). Evidence
gathered 2026-11-25; the decision it supports is ADR-146. Mechanics of the engine
itself are in `kopia-engine-architecture.md` and are not repeated here.

Method: what the thing is, what it costs, what it can break, then a verdict with
the single condition that flips it.

## 1. kopiur

**What it is.** A Kopia-native Kubernetes backup operator in **Rust** on
`kube-rs`, AGPL-3.0-only, self-labelled **alpha** (`kopiur.home-operations.com/v1alpha1`,
*"The CRD surface may still change between releases"*). Nine CRDs: `Repository`,
`ClusterRepository`, `SnapshotPolicy`, `Snapshot`, `SnapshotSchedule`, `Restore`,
`Maintenance`, `RepositoryReplication`, `SnapshotReplication`. It **shells out to
the `kopia` binary** rather than linking a library (`Command::new(&self.binary)` in
`crates/kopia/src/client/mod.rs`), with an entire argv-rendering layer and a
flag-coverage test suite to keep that honest.

**Footprint.** No DaemonSet. A controller `Deployment`, a webhook `Deployment`, an
optional UI `Deployment`, and per-snapshot mover Jobs/Pods. Its `Repository` CRD
creates its own repository; it *can* connect to an existing one, but only by
handing it Velero's repository credentials — after which two maintenance owners
exist for one repository.

**The blocking finding: it is a replacement plane, not an addition.** It owns
repositories, snapshots **and** maintenance (the `Maintenance` CR schedules
`kopia maintenance` quick + full with an ownership lease). Nothing in its repo
documents coexistence with Velero; the only mention of Velero in the codebase is an
ADR aside contrasting its API with the `Velero/k8up` `Backup` convention. Adopting
it means running two schedulers, two movers and two maintenance owners against the
same RustFS bucket on the same single NVMe — or retiring Velero outright.

**Maturity, measured.** Created 2026-06-02, last push 2026-11-25, latest release
`0.11.2` (2026-11-20), 145 stars, 12 open issues. Release engineering is genuinely
disciplined: release-please changelogs, cosign-signed OCI chart, GoReleaser checks,
SBOMs, generated CRDs checked in, krew and brew distribution. That is *process*
quality, and it is real.

**Rust-as-performance is the wrong axis for this decision.** The hot path is not
the controller — it is the mover, and the mover is the `kopia` binary it execs. A
Rust controller around the same Go engine buys scheduling efficiency nobody is
short of, while the risk being taken on is *restore correctness after a year of
maintenance*, which is the one property no benchmark measures.

**Verdict — NOT RECOMMENDED for this cluster.** Adding a second alpha backup plane
on a single node, over ~46 volumes and a self-hosted object store, to a cluster
whose Velero plane just finished proving restore and is not yet at full coverage,
inverts the order of risks: coverage gaps are known and cheap; a subtly wrong
restore is unknown and expensive.

**Flips to RECOMMENDED if** Velero is retired *outright* rather than supplemented:
kopiur becomes the single writer, its `Repository` is the only client of that
bucket, and a restore from the oldest retained snapshot is recorded after the first
full maintenance cycle. Its nine CRDs (policy, replication, maintenance as
first-class objects) are genuinely better shaped than Velero's, so this is a
credible future direction — parked on evidence, not taste.

## 2. Is "it is a homelab org with a popular Talos operator" good evidence?

The org is real: created 2023-11-28, verified, 25 public repos, 416 followers.
`tuppr` (Talos + Kubernetes upgrades) has 355 stars and shipped `0.5.14` on
2026-11-17 with issue-numbered changelogs and candid docs about the
self-upgrade hazard; `containers` (445 stars) and `external-dns-unifi-webhook`
(329) are widely used. This establishes that the maintainers run homelab
infrastructure themselves and that their release process is not improvised.

It does **not** transfer to backup risk. `tuppr`'s maturity came from iterating
upgrades against a large issue surface; a backup operator's quality shows up only
when someone restores data a year later, from a repository that has been through
many maintenance cycles. **Use the org as evidence of process, never as evidence
of durability.** That is the exact substitution the popularity argument invites,
and it is why the verdict above is not softened by the org's standing.

## 3. Kopia UI

**First-party.** There is no standalone UI binary. The UI is served by a `kopia
server` process (`--ui` defaults to `true`), so "just the UI" means "a second full
Kopia client with the repository decryption key in its process", because Kopia
decrypts client-side. Default posture is read-write-**delete** (`--readonly`
defaults to `false`); authentication is HTTP basic plus repository-server accounts
with label ACLs; unauthenticated non-loopback serving is only possible behind a
flag upstream named *"extremely dangerous"*.

**Third-party (`kopia-alternate-ui`).** A React/nginx front-end over **one `kopia
server` instance per repository**, so it changes the presentation, not the
exposure: you still run the server, you still hold the key in that pod, and you add
its own credential handling (its README states credentials are kept in the browser
session *in clear text* in one of the three modes). Maturity: 52 stars, last
release `v0.12.0` (2026-06-20), README: *"under active development, even though it
might be a while between commits."*

**Safety analysis against our specific repository.** Multi-client repositories are
a supported Kopia design, and maintenance is protected by a single ownership lease,
so two well-behaved clients do not corrupt each other's GC. That is not the
hazard here. The hazards, measured against this plane, are:

1. **Version skew.** Velero 1.14 writes with a 2024 fork of Kopia **0.16.0**;
   upstream is 0.22.x. Upstream promises readability only "current and at least one
   previous" minor and refuses to mutate repositories it cannot handle safely. A
   UI we deploy today is either a 2024 binary (unmaintained, no distro ships it) or
   six minors ahead of the writer, on the copy of last resort.
2. **Velero does not defend the repository.** Its `repoLocker` is an *in-process*
   lock: it does not serialise against clients outside Velero's own processes. A
   second writer is invisible to it, while Velero's per-repository maintenance Job
   keeps running hourly.
3. **Blast radius.** The UI holds the key and defaults to delete. The repository it
   guards is the disaster-recovery copy of the cluster, on the same single node
   that holds the only copy of the git repos. There is no read-only mode we would
   enable "just to browse" that also removes the version-skew hazard — the two are
   independent.

**Verdict — NOT RECOMMENDED against the Velero repository.** The ROI is
"occasionally browsing a backup list", against "a second write-capable, differently
versioned, delete-by-default client holding the decryption key of the recovery
plane". The honest description of the requirement is: *there is no requirement.*
This operator does not visit such a UI in practice, and everything a UI shows is
available read-only from `kubectl` and the harness.

**Flips to RECOMMENDED if** the UI is attached to a repository **Velero does not
own** — i.e. the ADR-111 standalone Kopia *host* lane, where we control both the
writer and the binary version, and where the repository serves a different purpose
than cluster DR. For the Velero repository the only sanctioned use is a one-off,
read-only, version-pinned client for a restore verification, never a long-running
service.

## 4. Decision summary

| Proposal | Verdict | Flip condition |
| --- | --- | --- |
| `kopiur` as a second plane | NOT RECOMMENDED | Velero retired outright: single writer, one bucket client, restore drill from the oldest retained snapshot after a full maintenance cycle |
| `kopiur` alongside Velero | REJECTED unconditionally | Two schedulers and two maintenance owners over one repository is the failure mode, not a trade-off |
| First-party Kopia UI on the Velero repo | NOT RECOMMENDED | A one-off read-only client pinned to the 0.16 fork, for a restore check only |
| `kopia-alternate-ui` | NOT RECOMMENDED | Same as above — it proxies the same server, so it inherits the same hazard |
| Any Kopia UI on the ADR-111 host repository | OPEN — credible | Decided when that lane lands; there we own writer and version |

Recorded as ADR-146, with the single invariant the two rejections share.

## References

- kopiur: <https://github.com/home-operations/kopiur> · releases: `…/releases/latest` · org: <https://api.github.com/orgs/home-operations>
- tuppr: <https://github.com/home-operations/tuppr/releases>
- `kopia/htmlui`: <https://github.com/kopia/htmlui> · server flags: <https://kopia.io/docs/reference/command-line/common/server-start/>
- `kopia-alternate-ui`: <https://github.com/joachimdalen/kopia-alternate-ui>
- Compatibility and maintenance ownership: <https://kopia.io/docs/advanced/compatibility/>, <https://kopia.io/docs/advanced/maintenance/>
- Velero repository maintenance (per-repo Job, hourly default): <https://velero.io/docs/v1.14/repository-maintenance/>
- Velero `repoLocker` is in-process: <https://github.com/velero-io/velero/discussions/8840>
- Velero 1.14 Kopia fork pin: <https://raw.githubusercontent.com/velero-io/velero/v1.14.0/go.mod>
