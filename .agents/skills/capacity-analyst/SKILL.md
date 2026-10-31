---
name: capacity-analyst
description: >
  Trigger: fit question (does X fit in 8h/28GB?), runner capacity change,
  workload sizing against the node budget, VM-plane inventory refresh.
  Repeatable agent procedure for answering capacity questions from the
  generated manifest inventory: regenerate, read totals, compare against
  the hardware-limits budget, verdict with numbers. VM-plane pilot only;
  cluster-wide expansion follows after the method is proven.
license: Apache-2.0
---

# Capacity Analyst

Scope: homelab repo only. Procedure skill (S4 decision: SKILL.md YES,
AGENTS.md NO — boundaries doc, not data; `docs/resources/` NOT YET —
one doc + one script first). No secret MATERIAL anywhere. No cluster
mutation: manifest reads only.

## Authority order

`docs/conventions/hardware-limits.md` (node budget + absolute caps) →
`docs/guides/capacity-vm-plane.md` (generated snapshot, VM-plane only) →
`scripts/capacity-vm-inventory.sh` (generator) → this skill.

## Procedure (every fit question)

1. Regenerate: `./scripts/capacity-vm-inventory.sh --check` — must pass.
   On drift, re-run without `--check` and re-read the doc. Never hand-edit
   the snapshot; fix the manifests, then regenerate.
2. Read the Steady-state totals + Headroom lines from the snapshot.
3. Judge the delta against HEADROOM, not against VM-plane limits: the
   question is always "what does the new/changed workload add, and does
   the headroom cover it while staying under the absolute caps
   (total requests ≤ 7000m CPU / 24Gi memory)?"
4. Key fact for runner questions: CI jobs run on the host via the podman
   socket (`DOCKER_HOST` + hostPath in `apps/forgejo-runner/base/helm-release.yaml`),
   OUTSIDE the runner pod cgroup. Pod `resources` bound only the Go daemon,
   never the jobs. A capacity bump adds one poll loop (~+50–100m CPU,
   ~+64–128Mi mem per the hardware-limits.md interpolation), not a job-sized
   reservation. Heavy jobs are measured on the host, not in the pod.

## Worked answer: does runner capacity=3 fit?

Numbers (snapshot of 2026-10-31; re-run step 1 before quoting):

- VM-plane steady-state requests: **1100m CPU / 2048Mi (2.00Gi)**;
  limits **3500m / 4608Mi (4.50Gi)**; storage 24Gi.
- Headroom vs workload budget (8000m / 28Gi): **6900m CPU / 26.00Gi** free.
- Headroom vs absolute request caps (7000m / 24Gi): **5900m CPU / ~22Gi** free.
- Runner today (`capacity: 2`): requests 300m / 384Mi, limits 1000m / 768Mi.
- Estimated capacity=3 delta (daemon only, jobs on host): **+~100m CPU /
  +~128Mi** → requests ≈ 400m / 512Mi.
- Verdict: **YES, fits.** The delta is ~1.4% of CPU headroom and ~0.5% of
  memory headroom; total cluster requests stay far under the 7000m/24Gi caps.
  Caveat (from hardware-limits.md): confirm with 48h of real daemon metrics
  before raising, and watch host-level job pressure (podman on the node),
  which no pod request accounts for.

## Method honesty (cite, don't overclaim)

manifest→checked-in-md has NO exact precedent — say so. Adjacent only:
kube-capacity (closest live-CLI fit table, runtime not manifests);
kube-resource-report (closest generated-doc precedent, but runtime-scrape);
OpenCost/Kubecost TOO HEAVY for single-node (static budget + manifest
totals suffice here).
