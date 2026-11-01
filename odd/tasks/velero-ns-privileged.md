# velero-ns-privileged — admit the chart's host-access workloads under PSS

Branch `fix/velero-ns-privileged`, base `forgejo/main`. Status: Active. Lane: post-merge-live.

## Problem

#267 unblocked layer-03 ordering; the velero chart now installs but its pre-install `upgrade-crds` Job never schedules: pods forbidden by PSS `restricted:latest` (no allowPrivilegeEscalation=false, no drop ALL, no runAsNonRoot, no seccomp). Chart defaults ship empty `podSecurityContext`/`containerSecurityContext` (server, node-agent, kubectl hook alike), and node-agent runs as `runAsUser: 0` with hostPath data movement. Namespace `velero` enforces `restricted`.

## Decision

Namespace enforce `restricted` → `privileged` (warn likewise), matching the repo's host-access precedent (`longhorn-system`, `node-exporter`): a restic-class node-agent with hostPath + root + chart-default hook contexts cannot satisfy `baseline` (hostPath/root), let alone `restricted`. Rejected: per-workload values contexts under `baseline` (node-agent proves host access; one namespace = one enforce level; chart-version coupling for zero gain).

## Specs

- **S1** (diagnosis, verbatim events): `Error creating: pods "velero-velero-upgrade-crds-*" is forbidden: violates PodSecurity "restricted:latest"` + ESO `velero-backup`: `Secret does not exist` (key `k8s/velero/velero`) — second, independent blocker owned by the human (live secret values).
- **S2** (user, verbatim): "si, fixealo de puinta a punta"

## Tasks

| ID | Spec | Route | Risk | State |
| ---- | ---- | ---- | ---- | ---- |
| T1 | S1 | inline (1 file) | **2** (security — PSS guard relaxation) + **5** (delivery/environment) | done — enforce/warn privileged with precedent comment |
| T2 | S2 | inline | none | done — kustomize 172/0, kubeconform 0 invalid, adr 7/7, base-integrity PASS |
| T3 | S2 | inline (live) | **1** (data) | pending — post-merge: layer-03 Ready, velero deploy + node-agent DS + BSL Available; ESO still pending human secret, so T5 proof stays gated |

## Log

- L1 (2026-11-01): #267 merged (`c088568d`); layer-03 applies again, chart pre-install Job stuck on PSS. Census: baseline 6, privileged 3, restricted 7 namespaces; hook-job charts (cert-manager, external-secrets) live under baseline, host-access daemons (longhorn, node-exporter) under privileged — velero node-agent belongs to the second class.
