# velero-kubectl-pin — chart default kubectl tag does not exist upstream

Branch `fix/velero-kubectl-pin`, base `forgejo/main`. Status: Active. Lane: post-merge-live.

## Problem

Post-#269 the `upgrade-crds` Job schedules but never runs: `docker.io/bitnami/kubectl:1.34: not found` (404 verified via registry API + `crane manifest`). The chart (7.1.0) leaves `kubectl.image.tag` empty, which renders the cluster minor (`1.34` from server `v1.34.5+k3s1`) — a tag bitnami never publishes (same defect class as the `velero-plugin-for-csi:v1.10.0` pin from the ADR-082 context). Verified live: `registry.k8s.io/kubectl:v1.34.5` resolves (real manifest list) and matches the server exactly; it is also the registry family the cluster already pulls (snapshot-controller).

## Decision

Pin `kubectl.image.repository: registry.k8s.io/kubectl` + `tag: v1.34.5` in the HelmRelease values. Rejected: bitnami `latest` (mutable — the `:latest` precedent burned openbao for 24d), guessing `1.34.x` bitnami tags (none verified to exist).

## Tasks

| ID | Route | Risk | State |
| ---- | ---- | ---- | ---- |
| T1 | inline (helm-release values) | **5** (delivery/environment) | pending |
| T2 | inline | none | pending — gates green |
| T3 | inline (live) | **1** (data) | pending — post-merge: CRD Job completes, server + node-agent Running, BSL Available; T5 proof still gated on human bao secret |

## Log

- L1 (2026-11-01): fourth link in the #264 deploy chain (deadlock → PSS → nonexistent kubectl tag). Evidence: kubelet `Failed to pull image ... not found`; hub API 404 on tag `1.34`.
