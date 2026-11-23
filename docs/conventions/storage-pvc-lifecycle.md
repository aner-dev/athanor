# Storage PVC Lifecycle Checklist

Normative procedure for ADR-098. Any change that touches a helm-managed PVC —
chart switch, values reshaping volumes, StorageClass moves, new stateful
workload — runs this list. Paste the evidence into the PR; a storage PR
without it does not merge.

## Pre-change (all read-only, all required)

- [ ] **Resource-set diff.** Render old and new manifests and compare
  `kind/name` membership, not just values:
  ```bash
  helm template <rel> <old-chart> -n <ns> -f old-values.yaml \
    | grep -E '^kind:|^  name:' | paste - - | sort > /tmp/old-set
  helm template <rel> <new-chart> -n <ns> -f new-values.yaml \
    | grep -E '^kind:|^  name:' | paste - - | sort > /tmp/new-set
  comm -23 /tmp/old-set /tmp/new-set   # present in old, absent in new
  ```
  Every stateful line in the `comm` output (PVC first, Secret/rfcVAULT
  explicit-excludes aside) is a **deletion at upgrade** under Helm 4
  prune-on-upgrade — unless it carries `helm.sh/resource-policy: keep`.
  For already-live releases the same check works off stored manifests:
  decode `sh.helm.release.v1.<rel>.v<N>` (double-base64 + gunzip) and list
  `kind`s per revision.
- [ ] **`keep` audit.** Every PVC template in the final manifest set carries
  `helm.sh/resource-policy: keep`:
  ```bash
  rg -l 'kind: PersistentVolumeClaim' <chart-or-base>/ | while read -r f; do
    rg -q 'helm.sh/resource-policy:\s*keep' "$f" || echo "MISSING keep: $f"
  done
  ```
  Empty output required. Upstream charts that manage their own PVC usually
  ship `keep` themselves — verify, never assume; `existingClaim` values
  bypass the chart's shield through a different door.
- [ ] **Ownership map.** State who owns the live claim: helm release (which
  revision templated it?), kustomize (in some layer inventory?), or manual.
  `kubectl -n flux-system get kustomization <layer> -o json` → `.status
  .inventory.entries` must NOT list a claim the HelmRelease also manages —
  dual ownership plus prune is how claims die twice.
- [ ] **Pre-window proof.** Latest restorable backup verified per consumer of
  the store; live PV `reclaimPolicy: Retain` confirmed
  (`kubectl get pv -o jsonpath` on the bound volume); rollback plan names the
  **PV**, not just the chart version. A `Released` PV needs manual claimRef
  work — "rollback will find it" is false.

## During reconcile (first upgrade attempt)

- [ ] **Watch, don't walk away.** First sign of `FailedScheduling` with
  `persistentvolumeclaim "<name>" is being deleted` → the prune fired:
  `suspend` the HelmRelease immediately
  (`spec.suspend=true`, reversible, stops the upgrade → prune → rollback →
  empty-reprovision loop) and move to Recovery. Do not let `retries` cycle.
- [ ] **Confirm the live binding after success.** PVC UID/age predates the
  upgrade AND `kubectl get pvc -o jsonpath='{.spec.volumeName}'` still points
  at the pre-change PV. A fresh young PVC after an upgrade is not success —
  it is an empty reprovision.

## Post-change

- [ ] Data presence check through the consumer path (list a known bucket/key,
  not just pod Running).
- [ ] No stray `Released` PVs younger than the change (each one is an empty
  volume minted by a prune+rollback cycle — delete the PV objects only after
  confirming nothing binds them; the bytes were never written, there is
  nothing to salvage).

## Freeze rule: suspend lives in git, never as a live patch

`kubectl patch helmrelease … suspend=true` does **not** hold on Flux-managed
objects: the owning Kustomization re-applies the git manifest on every
reconcile and server-side apply drops the out-of-band field (live-proven
2026-10-27 — suspend vanished ~90s after patching, timestamp-matched to a
layer-03 reconcile reporting the HelmRelease `configured`). To freeze a
release, commit `spec.suspend: true` to the HelmRelease manifest and merge
it; use a live patch only as a seconds-long bridge while the merge lands,
and expect it to be reverted.

## Recovery sketch (prune already fired — human-authorized, step by step)

1. `spec.suspend=true` on the HelmRelease. Verify the loop stopped (no new
   upgrade/rollback actions in helm-controller logs).
2. Identify the data PV: the pre-change `Released` volume (match capacity,
   age, old claimRef). Confirm `reclaimPolicy: Retain`.
3. Quarantine the empty strays: note their names; touch nothing yet.
4. Recreate the claim bound to data: new PVC, same name/namespace, with
   `spec.volumeName: <data-PV>` (or clear the PV's `claimRef` first so it can
   bind). Verify `Bound` to the data PV, pod starts, data visible.
5. Only then unsuspend — and only after the new chart values/manifests pass
   this checklist's pre-change section, otherwise the next upgrade prunes
   again.
6. Delete the empty stray PV objects last, after confirming no binding.

## Why this exists

2026-10-27, rustfs chart switch: Helm 4 SDK prune deleted an unannotated
helm-managed PVC on all 3 upgrade attempts; rollbacks reprovisioned empty.
Full forensics in ADR-098. The one-line version: **no `keep`, no data
guarantee.**

## Restore-drill gates (2026-11-23)

A restore drill is not ready until the consumer path is proven:

1. Read the Longhorn Node CR and the two floor settings before interpreting
   `insufficient storage`: `storageAvailable`, `storageReserved`,
   `storageScheduled`, `storage-minimal-available-percentage`,
   `storage-reserved-percentage-for-default-disk`. The frozen per-disk
   reservation and the scheduled window matter more than `df`.
2. Delete orphan `Released` PVs only after proving no live PVC binds them.
   Never delete Bound PVCs or protected snapshots in the same step.
3. For `WaitForFirstConsumer` classes, create the reader pod before waiting for
   PVC `Bound`; otherwise the claim never provisions.
4. Ownership verification requires gid 568; uid 0 is an advisory legacy case,
   not a restore failure. Any other uid:gid still fails.
5. Close with the exact objects deleted, original PVC UUIDs, retained snapshot
   UIDs and the metadata verdict. Evidence:
   `docs/research/postmortem-2026-11-23-romm-restore-drill.md`.
