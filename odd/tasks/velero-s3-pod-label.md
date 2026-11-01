# velero-s3-pod-label — admit the lane the CNP already defined

Branch `fix/velero-s3-pod-label`, base `forgejo/main`. Status: Active. Lane: post-merge-live.

## Problem

With credentials working, BSL validation fails with `dial tcp <rustfs-ClusterIP>:9000: i/o timeout` — a Cilium drop, not DNS (svc + endpoints healthy, pod Running). The `ccnp-rustfs-s3-access` contract requires BOTH the namespace label (`athanor.io/s3-client`, present on `velero`) AND the pod label `athanor.io/requires-s3: "true"` (absent — live velero pods carry only helm/app labels). Zero-trust default-deny does the rest. Precedents set the label via values: longhorn `helm-release.yaml`, victoriametrics CronJob.

## Decision

Set top-level `podLabels: {athanor.io/requires-s3: "true"}` in the velero HelmRelease. The chart honors it in BOTH the server Deployment and the node-agent DaemonSet templates (verified), so one block covers BSL validation and kopia data movement. Rejected: touching the CCNP (the contract is correct; the workload was unenrolled).

## Tasks

| ID | Route | Risk | State |
| ---- | ---- | ---- | ---- |
| T1 | inline (helm values) | **5** (delivery/environment) | pending |
| T2 | inline | none | pending — gates green |
| T3 | inline (live) | **1** (data) | pending — post-merge: pods carry the label, BSL Available; then T5 |

## Log

- L1 (2026-11-01): fourth velero fix-forward link (deadlock → PSS → hook payload → credentials → lane label). Each prior link verified live before moving on; this one isolated by endpoint health (svc/endpoints/pod all green) + live pod-label inspection.
