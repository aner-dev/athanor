---
name: longhorn-lifecycle-audit
description: "Trigger: new workload storage decision, disputed lifecycle class, onboarding volume audit, which longhorn class does pvc-X belong to, is this volume irreplaceable or renewable, ADR-131 census row verification. Read-only per-volume audit: resolves volume → PVC → app, walks app → data → reconstructability → retention cost, and emits one ADR-131 class verdict plus a proposed label command, read-back and firing check. Never applies anything; WHAT lives in ADR-131 and docs/guides/storage-management.md, never duplicated here."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Longhorn Lifecycle Audit

Pre-mutation classification audit. For one workload it answers: which
ADR-131 lifecycle class does each of its volumes belong to, on what
evidence, and what would the operator's single label step be. It is a
**reading** skill — it produces a verdict and a proposal, never a
mutation. Class *rules* live in ADR-131 (WHAT) and
`docs/guides/storage-management.md` (WHAT); `storage` owns authoring HOW;
this file owns the per-volume question order and the evidence bar.

## Activation Contract

Use when:

- a workload gets new storage and its class is not yet decided;
- a class is **disputed** — live census says one thing, the app's
  behaviour suggests another, or two people read ADR-131 §1 differently;
- an onboarding volume audit is asked for (`is this volume protected?`,
  `what class is pvc-xxxx?`);
- one ADR-131 §6 census row needs verification against the live volume.

**One workload per run** — name its namespace and claim(s) first. A
second workload is a second run; do not generalize a verdict from the
previous one (a "config volume" is not one class, it is a different byte
type every time).

Not this skill: authoring or repairing `RecurringJob`s/manifests
(`storage`), post-incident volume fault triage
(`gitops-cluster-debug`), or recomputing the whole-fleet census
(ADR-131 §6 is the SSOT; a whole-fleet re-census is an ODD slice, not an
audit).

## Hard Rules

1. **Class comes from ADR-131 §1's membership test, nothing else.** Not
   the app's importance, not the size, not the StorageClass, not what the
   current group label says. Class names are the ones ADR-131 §1 defines,
   plus its §2 `irreplaceable-local` retention lane; invent no fifth
   class, and express a per-app nuance as a recorded reason, never as a
   new group.
2. **Retention numbers are never restated here or in the verdict.** The
   profile (cron, retain, task pair) and the reconstructibility tree are
   WHAT: cite ADR-131 §1/§2 and `docs/guides/storage-management.md` §5.7.
   A verdict names the **class and lane**, not the cron.
3. **N/A is a first-class verdict with a reason**, never a gap to fill
   silently. Every N/A carries the same three fields: which step produced
   it, why the classification is impossible or irrelevant, and what would
   change it.
4. **Read-only, always.** Only `kubectl get` (plus `rg`/`read` on the
   repo). No `label`, `annotate`, `patch`, `apply`, `delete`, `scale`,
   `exec`. The label command in the output is a **proposal** for the
   operator, authorized per volume, one volume at a time (ADR-131 §3).
5. **Never print secret MATERIAL.** Field-scoped reads only
   (`jsonpath`/`custom-columns` on named keys); never a full `-o yaml`/
   `-o json` dump of a PVC or `Volume` CR. Secret names and key names at
   most, never values (`docs/conventions/external-secrets-contract.md`).
6. **PVC labels/annotations are intent, never membership evidence**
   (`docs/conventions/longhorn-recurring-jobs.md`, wiring step 1). The
   only membership fact is the group label on the live `Volume` CR.
7. **Firing is evidence; a label is not.** A verdict is
   `enrolled — unverified` until a `Snapshot` (and, where the lane
   carries it, a `Backup`) actually exists for that volume. Never report
   a volume as protected because the label landed.
8. **No overlapping memberships.** If the volume already carries a
   working app group, record the class and propose **no** second label:
   the swap lands with the app-pair retirement (ADR-131 §3). Proposing
   both is a defect, not thoroughness.
9. **Detached is not orphan.** Detached with no bound claim is
   `queue-or-ephemeral` and DO-NOT-LABEL (ADR-131 §5, deletion backlog);
   detached with a bound claim is classed and enrolled. Read the claim
   state, never the robustness field alone.
10. **Boundary.** Breakage found while auditing (a job whose group matches
    nothing, a census row that no longer matches live) is reported with
    the observed effect and routed to `storage` (authoring) or to the ODD
    slice that owns the repair. This skill edits nothing.

## Execution Steps

### 1. Scope and identity

Name the workload (namespace, app label, owner file under `apps/<app>/`).
List its claims read-only:

```bash
kubectl get pvc -n <ns> -o custom-columns='NAME:.metadata.name,STATUS:.status.phase,VOLUME:.spec.volumeName,CLASS:.spec.storageClassName,SIZE:.spec.resources.requests.storage'
```

Empty result for a workload that should have storage is itself an audit
finding (stateless by fact, or a claim not yet reconciled — distinguish
them in step 2, do not guess).

### 2. Resolve the evidence chain, volume → PVC → app

Re-resolve the volume name **live on every run**: PVC→PV names are
`pvc-<uuid>` and change on reprovision, so a hardcoded name from an old
log is stale evidence, not a shortcut.

```bash
kubectl get volumes.longhorn.io <volume> -n longhorn-system \
  -o custom-columns='VOL:.metadata.name,STATE:.status.state,ROBUST:.status.robustness,SIZE:.spec.size,ACTUAL:.status.actualSize,NS:.status.kubernetesStatus.namespace,PVC:.status.kubernetesStatus.pvcName'
kubectl get volumes.longhorn.io <volume> -n longhorn-system -o jsonpath='{.metadata.labels}'
```

Record three facts exactly: **claim state** (Bound / Released / pending),
**attachment** (workloadsStatus populated or not), and **current groups**
(the non-`default` label keys). A `default`-only stamp is not membership —
no class job reads it (ADR-131 §4).

### 3. Hierarchy walk — app → data → reconstructability → retention cost

Four rungs, in order. Each rung names its evidence source; a rung with no
evidence is an open question, never a filled-in assumption.

1. **App** — what writes this volume, and is it the only writer? Source:
   the app's chart/values under `apps/<app>/base/` (chart truth at the
   pin, per `docs/guides/storage-management.md` §4 Q0), plus the upstream
   semantics of the named field. A consumer-only mount and a writer mount
   classify differently even with identical bytes.
2. **Data** — what the bytes *are*: canonical state, an index/cache, a
   queue, a config seed, a database file. Source: the write path found in
   rung 1 plus the volume's measured fill (`SIZE`/`ACTUAL` above); a
   volume at near-zero actual size while claiming to be canonical is a
   contradiction to surface, not to average away.
3. **Reconstructability** — apply ADR-131 §1's membership test to that
   data, and record the **named rebuild path**: the flow, command or
   re-fetch that recreates the state (app re-index, re-download,
   re-provision from a published source), or the explicit absence of one.
   "Looks like a cache" is not evidence; "the app rebuilds this by
   `<operation>`, which is documented at `<path:line>`" is.
4. **Retention cost** — given the class, which ADR-131 §1/§2 lane applies
   (class snapshot + S3, `irreplaceable-local` local-only carve-out, or
   none), and whether a durable offsite copy already belongs to another
   plane (Barman, the OpenBao raft cron — ADR-104/ADR-082 "no byte
   twice"). Read the numbers at ADR-131 §1/§2 and the guide; never quote
   them from memory.

### 4. Adjudicate the boundary cases instead of guessing

Volumes whose test lands one step from a boundary get an explicit
tiebreak, recorded in the verdict — never a coin flip:

- **App-facing service with a thin local volume** (headplane in front of
  headscale, CI runner working directory): confirm `renewable` only if
  the rung-3 rebuild path is named and the volume holds no state the app
  cannot regenerate. A service *in front of* a stateful service holds no
  state by default; prove it from the volume's contents and mounts —
  `apps/headplane/base/helm-release.yaml` mounts the cookie/API secret
  from `headplane-cookie` and only runtime state on
  `/var/lib/headplane`; `apps/forgejo-runner/base/helm-release.yaml`
  takes `config.yaml` from a ConfigMap and runner credentials from a
  Secret, leaving its data volume a work directory. **A credential flips
  the class only when it cannot be reissued:** private key material with
  no reissue path makes the volume `irreplaceable`; an app-minted key the
  app regenerates on demand does not (prowlarr `/config` holds one and
  stays `renewable`). Say which field and where either way.
- **Bound but unattached** claim (the `media/qbittorrent` config
  volume, `pvc-b1687e73` — ADR-131 §5): hold nothing back on attachment
  grounds — the claim exists, so the volume is classed and enrollable;
  only orphans are held (Hard Rule 9). Propose enrollment and note that
  the first snapshot is the proof, not the `robustness` field.
- **Volume with a working app group**: class it, defer the label
  (Hard Rule 8).
- **Row already present in ADR-131 §6**: your job is to confirm or
  dispute it. A mismatch between live evidence and the census row is an
  open question for the operator — do not silently overwrite the ADR.
  The same precedence applies to a legacy per-app job file whose comment
  states a lane: the ADR wins, and the stale comment is an open question
  for the app-pair retirement slice, not a second truth.

### 5. Emit the proposal (not the mutation)

For a volume that maps to a class whose job lane is not yet satisfied,
emit the three-command proposal, each part labelled as pending operator
authorization:

```bash
# 1. proposal — operator-authorized, one volume at a time (ADR-131 §3)
kubectl label volumes.longhorn.io <volume> -n longhorn-system \
  recurring-job-group.longhorn.io/<class>=enabled
# 2. read-back — the label as it landed
kubectl get volumes.longhorn.io <volume> -n longhorn-system -o jsonpath='{.metadata.labels}'
# 3. firing check — the only proof (next scheduled run, not now)
kubectl get snapshots.longhorn.io -n longhorn-system -o custom-columns='NAME:.metadata.name,VOL:.spec.volume'
kubectl get backups.longhorn.io -n longhorn-system -o custom-columns='NAME:.metadata.name,VOL:.spec.volumeName'
```

Precondition to state in the proposal: the class job must already exist,
or the label is inert (ADR-131 §3 ordering). Check it read-only with
`kubectl get recurringjobs.longhorn.io -n longhorn-system -o
custom-columns='NAME:.metadata.name,GROUPS:.spec.groups,TASK:.spec.task'`
and quote the job names, not their cron/retain.

## Worked examples (live census, 2026-11-18 — evidence, not reusable verdicts)

### A. `forgejo/forgejo-data-pvc` → `irreplaceable`

- Chain: claim `forgejo-data-pvc` (ns `forgejo`, Bound;
  `apps/forgejo/base/storage/pvc.yaml`, mounted at
  `apps/forgejo/base/helm-release.yaml:91`) → volume `pvc-55395abd`,
  `longhorn-strict-local`, no app group (default stamp only) → writer is
  Forgejo itself, repository data (rung 1).
- Data (rung 2): canonical Git repositories — user-authored, versioned,
  the only copy of that history inside the cluster.
- Reconstructability (rung 3): **no rebuild path.** Nothing regenerates
  a repository history; a mirror elsewhere is a copy, not a source
  (ADR-131 §1 test: not in Git, not re-derivable).
- Retention cost (rung 4): the class's full lane — no app-owned plane
  holds an offsite copy, so no `irreplaceable-local` carve-out.
- Verdict: `irreplaceable`, class lane, no overlap to defer, label
  proposal + read-back + firing check as in step 5. Currently
  `enrolled — unverified` at best: a snapshot exists, no class membership
  does.

### B. `media/prowlarr` → `renewable`

- Chain: claim `media/prowlarr` (Bound) → volume `pvc-88fb90fd`,
  `longhorn-strict-local`, default stamp only → writer is Prowlarr, the
  `prowlarr` workload in the media release
  (`apps/media/base/helm-release.yaml:135-152`, media apps are authored
  as one multi-app release, not one directory per app — rung 1).
- Data (rung 2): `/config` holds the app's sqlite DB, the indexer set,
  sync level and an app-minted API key — derived configuration, not a
  corpus. The library/media bytes it points at are separate volumes.
- Reconstructability (rung 3): the app recreates its database and
  re-mints the API key on demand, and the indexer set is declared as
  data and reapplied by the repo's idempotent path
  (`docs/conventions/runtime-settings-as-code.md`) — the rebuild is a
  documented operation, not a hand-click.
- Retention cost (rung 4): the class snapshot lane only; **no S3** — the
  bytes are re-acquirable and offsite spend is not spent on them
  (ADR-047 taxonomy item 3 via ADR-131 §1).
- Verdict: `renewable`, label proposal, same read-back + firing check.
  Boundary note for consistency: if a future change puts user-authored
  config (custom definitions with no upstream source) in this volume,
  the verdict flips to `irreplaceable` — re-run the audit, do not inherit
  this row.

## Output Contract

Return, in this order:

1. **Identity** — workload, namespace, claims audited, live-read date.
2. **Verdict table** — one row per volume:

   | Volume | ns / claim | App | Claim state | Groups now | Class | Lane | Membership action |
   |---|---|---|---|---|---|---|---|

   `Class` is the ADR-131 name; `Lane` cites ADR-131 §1/§2 by section
   and names the lane, never the cron. `Membership action` is one of
   `propose label <class>`, `label deferred (app group <name> — pair
   retirement)`, `DO-NOT-LABEL (orphan)`, `no membership (class has no
   job)`, `N/A (…)`.
3. **Evidence per row** — the resolved chain (claim → volume → app with
   `path:line`), the rung-3 rebuild path or its explicit absence, and the
   facts that decided the rung-4 lane.
4. **Proposal block** — label + read-back + firing check per volume that
   gets a label, each marked as awaiting per-volume operator
   authorization, with the class-job precondition quoted.
5. **Open questions** — every dispute, census mismatch, missing rebuild
   proof, or deferred overlap, each phrased as a decision the operator can
   answer, with the cheapest check that would settle it.

Nothing in the output is executed by this skill. If a mutation is wanted,
it is one authorized label step (plus a read-back and a firing
observation), owned by the operator/parent slice.

## References

- Classes, membership test, carve-out, census SSOT: `docs/adr/131-longhorn-lifecycle-classes.md` (§1 test, §2 carve-out, §3 label ordering, §5 orphans, §6 census).
- WHAT for storage decisions and the reconstructibility tree: `docs/guides/storage-management.md` (§4 Q0-Q2, §5.7 class decision tree).
- Membership procedure, anti-patterns, verification: `docs/conventions/longhorn-recurring-jobs.md`.
- Authoring the jobs/labels in manifests (HOW): `.agents/skills/storage/SKILL.md`.
- Live-read companion and the faults it can raise: `.agents/skills/gitops-cluster-debug/SKILL.md`.
