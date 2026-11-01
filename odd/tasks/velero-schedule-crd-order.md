# velero-schedule-crd-order — unblock layer-03: Schedule out of the chart's Kustomization

Branch `fix/velero-schedule-crd-order`, base `forgejo/main`. Status: Active. Lane: post-merge-live (fix lands via normal PR; proof runs against the live single-node cluster, throwaway objects only).

## Problem

#264 uncommented `./velero/production`, pulling the pilot `Schedule/velero/headscale-daily-file-offsite` (`velero.io/v1`) into `layer-03-controllers-extended` — the same Flux Kustomization that installs the velero chart whose CRDs the Schedule needs. Server-side dry-run fails (`no matches for kind "Schedule"`), the Kustomization goes `False`, the velero HelmRelease is never created, CRDs never land → deadlock. Blast radius: `layer-04-configs` stalled on the dependency. Velero ns exists, empty. T5 backup/restore proof blocked until the chart deploys.

## Decision

Split, don't duplicate: remove `schedules/` from `velero/base/kustomization.yaml`; new Flux Kustomization `layer-03b-velero-schedules` (`clusters/athanor/03b-velero-schedules.yaml`, path `./infrastructure/controllers/extended/storage/velero/base/schedules`, `dependsOn: layer-03-controllers-extended`) so Schedules apply only once the chart (and its CRDs) is Ready. Rejected: vendoring velero CRDs layer-01-style (dual ownership with the chart's own CRDs — the external-snapshotter pattern does not transfer, nothing manages those CRDs).

## Specs

- **S1** (user, verbatim): "ya active el rootfull service, podes hacer toda la ejecucion de T4 y T5 vos ahora?"
- **S2** (user, verbatim choice): "Solo validación T2+T5" (T4 migration explicitly out; still gated on T5 proof)
- **S3** (user, verbatim): "si, fixealo de puinta a punta"
- **S4** (constraints): `forgejo` canonical; `wt` only (no native worktree ops); no manual `kubectl apply` on live to unstick Flux — fix rides git; throwaway live objects only, never touch prod workloads; secrets named never printed; merge waits for fresh review + human order (never merge from the execution session).

## Tasks

| ID | Spec | Route | Risk | State |
| ---- | ---- | ---- | ---- | ---- |
| T1 | S3 | inline (3 files: base kustomization, new layer file, clusters kustomization) | **5** (delivery/environment) | done — schedules split to `layer-03b-velero-schedules` (dependsOn layer-03); base tree has zero velero.io refs |
| T2 | S4 | inline | none | done — kustomize 172/0, kubeconform 0 invalid, adr 7/7, base-integrity PASS, secrets-contract PASS; schedules dir builds standalone |
| T3 | S2 | inline (live) | **1** (data) | pending — post-merge: layer-03 Ready, velero deploy + BSL Available, then T5 backup scratch ns + restore to new ns, verify marker, delete all |

## Log

- L1 (user, verbatim): "ya active el rootfull service, podes hacer toda la ejecucion de T4 y T5 vos ahora?"
- L2 (T2 live, 2026-11-01): `snapshot-controller` 1/1; throwaway `snap-proof-t2` (1Gi longhorn-distributed + writer) → `proof-snap` (longhorn-snap) `readyToUse=true` + bound Content; teardown verified (Content pruned, ns deleted). Evidence: Engram obs 1329.
- L3 (T5 blocked, 2026-11-01): layer-03 `False` on pilot Schedule dry-run (velero.io CRDs absent — ordering deadlock from #264); velero ns empty, zero HelmRelease; layer-04 stalled on dependency. Fix-forward options recorded; this doc executes option B(split).
