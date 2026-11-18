# app-template Values Subset Standard

**Status:** doctrine. **Decided:** 2026-10-20 (odd/tasks/app-template-5x-migration.md, decision S4).
**Audience:** any agent or human authoring or bumping the bjw-s-labs app-template
chart in this repo. Read this whole file first.
**Chart pin:** `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml`
(bjw-s-labs, digest-pinned; preflight M1).

## WHY

app-template >= 5.3.0 can render CiliumNetworkPolicy objects directly from
HelmRelease values (top-level `networkpolicies` key). This repo has an
established Cilium policy track — ADR-081 as the format authority, proven
per-workload `cnp.yaml` files, the `design-cilium-policy` skill — and these
values-rendered policies would create a second, competing mechanism for the
same spec objects. Both would reconcile on the same CiliumNetworkPolicy GVK
from the same namespace; edit intent becomes ambiguous and audit collapses.

The schema cannot express repo policy, so the NEVER rule is enforced by a
procedural gate instead: `scripts/check-values-subset.sh`, wired as the
values-subset (GATE) job in `.forgejo/workflows/pr-gate.yaml`.

## Normative rules

0. **Default vehicle (ADR-113).** A workload with no vendor chart uses this chart; a non-app-template raw manifest requires a recorded reason (CronJob/static-route class, `docs/conventions/chart-vehicle.md`).

1. **NEVER key: `networkpolicies`.** No app-template HelmRelease values anywhere
   in `apps/`, `clusters/`, `infrastructure/` may contain it, at any nesting
   depth or chart version. Network policy for a workload is authored as a
   standalone CNP manifest of its own — one `networking/` file per workload, never a
   values key — per the Cilium track.
2. **Chart consumers stay where the gate scans.** The gate roots are
   `apps/`, `clusters/`, `infrastructure/`. A new root for app-template
   consumers requires extending both the script constants and this file in the
   same PR — otherwise the guard loses its denominator and fails closed.
3. **Identity policy is ADR-085, not chart policy.** Workload identity comes
   from the ADR-085 knob (`global.nameOverride` branch B); it is never
   expressed through chart-rendered policy objects or label workaround keys.
4. **Values reference survives the bump.** Since 5.x the chart no longer ships
   a `values.yaml`; the vendored `infrastructure/controllers/core/system/
   app-template/base/values.schema.json` (verbatim from the pinned chart) is
   the authoritative reference, plus a repo-curated surface summary in the
   sibling `values.yaml`. Keep both in sync with the digest pin at every bump.
