# Kind contracts: CNPG Cluster and ExternalSecret

First two entries of the backlog ADR-148 created: the per-kind files under
`docs/conventions/kinds/` that record *what we always do with this kind, and why*.
Priority is the one `kinds/README.md` sets — credential and database kinds first,
because a wrong field there costs data, not aesthetics.

Lane: `docs/kind-contracts-cnpg-eso`, base `forgejo/main` (`c6e7347b0`).

## Specs

- **S1** — ADR-148 decision 5: the contract is **prose per kind**, it **points** at
  `schemas/<group>/<kind>_<version>.json` for field truth instead of restating
  fields, and it carries no generated content.
- **S2** — `docs/conventions/kinds/README.md` rule: one file per kind the repo
  renders, named `<lowercase-kind>.md`, citing the deciding ADR, pointing at the
  vendored schema, naming the behavioural check, and adding its index row in the
  same change.
- **S3** — priority order from the same README: credential and database kinds
  first, then the storage kinds the backup standard governs, then the rest.
- **S4** — **nothing invented.** Every rule in these files must be traceable to a
  manifest in `apps/`/`infrastructure/` or to an accepted ADR, cited with
  `path:line`. A rule with no source is deleted, not softened.
- **S5** — no field dumps: the file says *which fields we always set and why*, and
  defers shape questions to the schema.

## Tasks

| ID | Task | Specs | Risk |
| --- | --- | --- | --- |
| T1 | This document, commit #1 | — | none |
| T2 | `docs/conventions/kinds/cluster.md` — CNPG `Cluster`: class rule, Barman stanza, single-node shape, Velero exclusion, retention, what is forbidden | S1, S2, S4, S5 | item 3 — a wrong rule here is applied to every future database; every claim cites a manifest or ADR |
| T3 | `docs/conventions/kinds/external-secret.md` — ESO `ExternalSecret`: path shape, store, ownership rule (ESO vs read-only mount), the FORMA contract, what is forbidden | S1, S2, S4, S5 | item 3 — same class of risk on the credential plane |
| T4 | Index rows + cross-links from `kinds/README.md`, and correct the coverage inventory (two gaps close) | S2 | none |
| T5 | Gates (`check-adr.sh` n/a unless an ADR is touched, `base-integrity`), slice commits, push, PR | — | none |

## Log

**L1 — where this comes from.** ADR-148 (merged as PR #911) rejected a
hand-maintained repo-wide schema directory and instead recorded the gap that
actually costs time: no written contract for the families we operate outside
Helm/Cilium/VictoriaMetrics. `kinds/README.md` then measured the gap: sixteen API
groups have vendored schemas, four have a contract, and the inventory puts
credential and database kinds first.

**L2 — evidence bases already in the tree, to be cited not paraphrased.**
CNPG: `apps/linkding/base/storage/database-postgres.yaml` (small-DB precedent with
WAL), `apps/forgejo/base/storage/database-postgres.yaml` (large-DB + WAL),
`apps/atuin/base/storage/cluster-postgresql.yaml` (minimal floor),
`docs/guides/storage-management.md` §5.2/§5.5 (matrix + minimal stanza), ADR-145
(one strict-local class, Velero exclusion through `inheritedMetadata.labels`),
ADR-052 (Barman owns Postgres PITR), `docs/conventions/backup-lanes.md` R1/R2.
ESO: `docs/conventions/external-secrets-contract.md` (ADR-088, the FORMA contract),
`contracts/contract.yaml` (paths, names, generators), the `ExternalSecret`
manifests under `apps/*/base/security/` and `apps/*/base/`, and ADR-035 (per-app
credential paths in OpenBao).

**L3 — the honest limit of these files.** They record the repo's opinion, not
upstream's schema. Where the two disagree, the schema wins on shape — that is
ADR-148's authority order, and each file repeats it in one line rather than
re-deriving it.

**L4 — review outcome (parent, 2026-11-25).** Both files were reviewed against S4
(every rule traceable) and one worker omission was corrected by re-measuring:

- The worker's draft said only `linkding`/`forgejo`/`miniflux` declare
  `athanor.io/db-engine` and left the rule out entirely as "half-sourced".
  Re-measured: it is `linkding` (`:27`) and `miniflux` (`:50`) only —
  `forgejo` (`:30-36`) and `atuin` (`:13-16`) declare neither `db-engine` nor
  `requires-s3`. The clusterwide CCNP keys on `db-engine`
  (`ccnp-cloudnative-pg-operator-infrastructure.yaml:12,31,76`), and two manifests
  claim in their own comments that omitting it breaks reconcile. So the rule is
  real and the **drift** is bigger than the draft assumed; §4 of `cluster.md` now
  states the rule, the drift, and why the omission is invisible rather than
  decided. Remediation is deliberately not in this track.
- One stale reference surfaced: `linkding`'s comment names the selector
  `ccnp-cnpg-instance-baseline`; the policy file is
  `ccnp-cloudnative-pg-operator-infrastructure`. Recorded in §4, not "fixed" —
  editing another app's comment is not this slice's surface.
- Corrections the worker made and this review accepted: the kind is
  `external-secrets.io/v1`, **not** `v1beta1` (verified against the manifests and
  `schemas/external-secrets.io/externalsecret_v1.json`); and rules it dropped for
  lack of a source stay dropped (universal `walStorage`, universal PDB flags,
  `ScheduledBackup` as a contract item, `creationPolicy: Owner`,
  `monitoring.enablePodMonitor`, `priorityClassName`) — those are now visible as
  drift in the two files rather than as invented policy.
- Citation integrity: 58 `path:line` citations resolved and printed; 6 were
  mis-anchored and corrected before commit; 0 broken relative links.

**L5 — correction of L4, and the owner's exclusion of linkding.** Two things changed
after L4 was written, both from the owner:

1. **The owner discarded `linkding` from the analysis**: its deployment is undecided
   and it may be retired, so no rule in these contracts may lean on it. Every
   linkding citation was replaced — `miniflux` (5Gi + 3Gi WAL, both identity labels,
   its own `ScheduledBackup`) took over as the small-DB precedent, and `forgejo`
   covers the large-DB and PDB/anti-affinity cases. Both files now name linkding only
   to say, explicitly, that it is excluded and why.
2. **L4's drift claim was wrong, and the error was mine.** L4 said `forgejo` lacked
   `athanor.io/db-engine` / `requires-s3`. It does not:
   `apps/forgejo/base/storage/database-postgres.yaml:38-41` declares both, added by
   `bbdddfcc8` (2026-11-24, the strict-local convergence). The cause of the bad
   reading: the measurement was `rg 'db-engine' apps/ infrastructure/ | head -12`,
   and the CCNP file alone emitted eight matches, so forgejo's match was cut off
   before it printed. A truncated search reported a clean result for a file it never
   showed — the same failure mode this session already recorded for `rg` and dotted
   directories. The worker's original claim ("linkding/forgejo/miniflux declare it")
   was correct; the "correction" was the defect.

**Live measurement that settles it** (`kubectl get pods -A -l athanor.io/db-engine=postgresql`,
read-only, 2026-11-25): exactly two pods match — `forgejo/forgejo-db-1` and
`miniflux/miniflux-db-1`, both also carrying `athanor.io/requires-s3=true`. So the
clusterwide CNPG baseline selects **every running instance**. The only Cluster
declaring neither label is `atuin`, which is **not deployed** (no `atuin` namespace
exists); its labels belong in that manifest before its first deploy, not after.
§4 of `cluster.md` now says exactly this, with the live command as its evidence.

**Follow-up this exposes, out of this lane's surface:** `docs/guides/storage-management.md`
still calls the linkding stanza the minimum every Cluster ships and cites linkding
manifests for shapes (§5.2 matrix row, §5.5 minimal stanza). If linkding is retired,
that guide needs a different reference manifest — it is a one-file edit, not a
rewrite, but it is the guide's call and belongs to whoever retires the app.

**L6 — the follow-ups L5 named, executed in this lane (T6, added).** Two changes the
owner asked for after L5, both consequences of the linkding exclusion:

1. **`docs/guides/storage-management.md` re-anchored from linkding to miniflux.**
   Five references moved (§5.1 sizing precedent, §5.2 matrix precedent row, §5.3
   Barman schedule, §5.5 "minimal stanza", §5.4 snapshot wiring example) and one
   stale fact fixed while there: §5.6 still said Velero ran at 11:00, contradicting
   §5.3's own 14:30 after the schedule moved. Miniflux is the right anchor on every
   count — 5Gi + 3Gi WAL, both identity labels, a real `ScheduledBackup` at
   `0 0 10 * * *`, and it is **deployed**.
2. **`apps/atuin/base/storage/cluster-postgresql.yaml` gained the two identity
   labels** `athanor.io/db-engine: "postgresql"` and `athanor.io/requires-s3: "true"`,
   with the reason in-line. That closes the single gap §4 measured: atuin is not
   deployed, so the change has zero live effect today and prevents the Cluster from
   starting outside the clusterwide CNPG baseline on its first deploy. Verified by
   render, not by trust: `kustomize build apps/atuin/base` emits both labels,
   `validate-kustomize.sh` 291 PASS / 0 FAIL, `validate-kubeconform.sh` 2485 valid /
   0 invalid / 0 errors, `check-base-integrity.sh` PASS.
