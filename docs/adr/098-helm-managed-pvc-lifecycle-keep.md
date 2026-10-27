# ADR-098: Helm-Managed PVC Lifecycle — `keep` Is Mandatory, Upgrades Prune

- **Status:** Proposed
- **Date:** 2026-10-27
- **Deciders:** Aner
- **Technical Domain:** Storage, GitOps (Flux + Helm)
- **Supersedes:** none (corrects Helm-3-era assumptions wherever written, without editing those records, per ADR-053 §3)
- **Related:** ADR-097 (rustfs operator deferred — the switch that exposed this), ADR-012 / ADR-023 (storage classes), ADR-047 (bucket taxonomy), ADR-053 §3 (append-only ADR edits)

## Context

On 2026-10-27 the staged rustfs chart switch (cloudpirates `0.10.6` → upstream
`1.0.4`, PR #162 + #164) deleted the live 100 Gi data PVC on **every** upgrade
attempt (3/3). Each attempt timed out (new pod `Pending`, claim "being
deleted"), Flux rolled back, and the rollback — whose manifest still contains
the PVC — asked the provisioner for a claim that no longer existed, so
local-path provisioned a **new empty volume**. Live S3 ended up serving an
empty store. The original data survived only because the PV is `Retain`: PV
`pvc-9c87618b` sits `Released` with the bytes intact on node disk. The release
was frozen (`spec.suspend=true`) pending a standards-first recovery.

Forensics (release secrets `sh.helm.release.v1.rustfs-rustfs.v574–v578`,
controller source) established the exact mechanism:

- The old chart templated PVC `rustfs-data` **with zero annotations** — no
  `helm.sh/resource-policy: keep` (proven from the v577 stored manifest).
- The new chart with `mode.standalone.existingClaim.dataClaim: "rustfs-data"`
  renders **no PVC at all** (`templates/pvc.yaml` is gated on an empty
  `dataClaim`; proven from v574/v576/v578 stored manifests: kinds are
  ConfigMap, Deployment, Service, ServiceAccount only).
- The cluster runs Flux helm-controller **v1.6.4**, which vendors Helm SDK
  **v4** (`helm.sh/helm/v4 v4.2.4`). Helm 4's kube client prunes on upgrade:
  `pkg/kube/client.go`, `update()` iterates
  `originals.Difference(targets)` and calls `deleteResource` on everything
  present in the old release but absent from the new one — **unless** the
  object carries `helm.sh/resource-policy: keep`.
- Rollback re-applies the old manifest *with* the PVC, but a `Released` PV
  never auto-rebinds (claimRef reset is manual), so the provisioner minted
  empty volumes instead.

The folk rule "helm never deletes on upgrade" was true for Helm 3's three-way
merge and is **false** under the Helm 4 SDK path Flux now uses. The staged
change's own values comment ("the chart reuses it in place — NEVER deleted")
was written under the old mental model and never verified against controller
behavior; the T3 template-diff compared topology and values but not
release **resource-set membership**. Notably, upstream's own `pvc.yaml`
carries `helm.sh/resource-policy: keep` — the chart authors know; our
`existingClaim` values bypassed that shield through a different door. Orphan
`Released` PVs elsewhere (`rustfs-rustfs-data` ×2 at 60d, openbao/forgejo-db
strains) show this failure class recurred before.

## Decision

1. **Every helm-managed PVC template in this repo MUST carry
   `helm.sh/resource-policy: keep`.** No exceptions, no "the chart handles
   it". `keep` is respected by both uninstall and prune-on-upgrade. A PVC
   without `keep` is a latent data-loss bug; review treats it as one.
2. **Chart switches MUST diff the release resource set, not just values.**
   `helm template` old-vs-new (or stored-manifest kinds) compared on
   `kind/name` membership: any stateful object (PVC first, but the rule is
   general) present in the old release and absent from the new one **will be
   deleted at upgrade** unless `keep`-annotated. Topology/values diffs alone
   do not gate a storage-touching switch.
3. **`existingClaim`-first for storage switches.** A new chart must reuse the
   live claim by name; it must never template a fresh PVC over live data.
   (Necessary, not sufficient: D2 still applies — the old release's PVC needs
   `keep` regardless, because prune acts on the *old* manifest's orphans.)
4. **Pre-window proof for storage-affecting changes.** Before reconcile:
   latest restorable backup verified per consumer, PV `reclaimPolicy:
   Retain` confirmed on the live volume, and the rollback plan names the PV
   (not just the chart version). "PVC Retain" alone is not a plan; a Released
   PV needs manual claimRef work to rebind.
5. **Released PVs are manual-recovery objects.** Document the rebind path
   (recreate the PVC with `spec.volumeName`, or clear the PV claimRef) in the
   runbook; never assume the provisioner or a rollback will find old data.
6. **Helm-3 assumptions are retired where they touch lifecycle.** Wherever an
   older record asserts upgrade-never-deletes, this ADR corrects the rule for
   the Helm 4 SDK path without editing that record (ADR-053 §3).

The normative pre/post checklist is
`docs/conventions/storage-pvc-lifecycle.md`. This ADR is the authority; the
checklist is the procedure.

## Consequences

- Adding `keep` to existing PVC templates is a safe, annotation-only change
  (no pod restarts, no immutable-field churn) and should be swept repo-wide.
- Storage-touching PRs carry a resource-set diff as evidence; reviewers
  reject the PR without it.
- `helm template` (or stored-release kind lists) becomes part of the T3-style
  go/no-go for any chart lineage switch — membership, not just shape.
- Recovery from a prune remains a deliberate, human-authorized data operation,
  never an automatic retry: the incident loop (upgrade → prune → rollback →
  empty reprovision) is the thing `suspend` exists to freeze.
