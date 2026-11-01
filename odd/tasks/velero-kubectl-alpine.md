# velero-kubectl-alpine — the hook image needs a shell

Branch `fix/velero-kubectl-alpine`, base `forgejo/main`. Status: Active. Lane: post-merge-live.

## Problem

#271's pin (`registry.k8s.io/kubectl:v1.34.5`) resolves but cannot work: the image is distroless — `bin/` contains only `kubectl`, no `/bin/sh` (proven via `crane export` listing) — while the chart's upgrade-crds initContainer runs `command: [/bin/sh, -c, "cp ..."]`. Pod stuck in `PodInitializing`, Job backoff, helm retries exhausted. Evidence chain: dry-run of the CRD bundle passes server-side (the apply itself is fine); capture loop caught the pod in `PodInitializing` with the main container never starting.

## Decision

Pin `alpine/kubectl:1.34.2` (manifest resolves via `crane`; export proves `/bin/sh` + `usr/local/bin/kubectl` present). Minor skew 1.34.2-vs-1.34.5 server is irrelevant for `kubectl apply` of static CRDs. Rejected: bitnami tags (short minors 404; full-version existence unverifiable without guessing debian revs), `:latest` (mutable).

## Tasks

| ID | Route | Risk | State |
| ---- | ---- | ---- | ---- |
| T1 | inline (helm-release values) | **5** (delivery/environment) | pending |
| T2 | inline | none | pending — gates green |
| T3 | inline (live) | **1** (data) | pending — post-merge: CRD Job completes, velero deploys, BSL Available; T5 proof still gated on human bao secret |

## Log

- L1 (2026-11-01): fourth link of the #264 deploy chain (deadlock → PSS → nonexistent tag → shell-less image). Live proof per link, no invented evidence.
