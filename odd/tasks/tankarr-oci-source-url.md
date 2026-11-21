# ODD: tankarr-oci-source-url — fix del source OCI in-cluster

Status: Closed. Date: 2026-11-20 (fix closed; last Status change).
Branch `fix/tankarr-oci-source-url`. Base: `forgejo/main@0472bc82e`.
Lane: disposable-full
Delivery: one-line Flux source correction; no chart republish, workload, provider, VPN or secret change.

## Specs

- **S1**: `failed to pull artifact from 'oci://registry.athanor.local/athanor/charts/tankarr': Get "https://registry.athanor.local/v2/": dial tcp 192.168.100.241:443: i/o timeout` — live source-controller cannot reach the public registry hostname.
- **S2**: `In-cluster Service DNS (forgejo ns, port 3000) + --insecure-registry` — registry doctrine for in-cluster consumers when the gateway path is unavailable.
- **S3**: `Same backing store; producer/consumer URLs may differ, digests are the identity` — keep the pushed chart digest unchanged while changing only the consumer URL.

## Tasks

- T1 (S1-S3): change `apps/media/tankarr/base/repository-oci.yaml` URL to `oci://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/athanor/charts/tankarr` and set `insecure: true`, preserving tag and digest. Route: inline.
- T2 (S1-S3): validate kustomize/kubeconform/testing pair and confirm digest unchanged. Route: parent.
- T3 (S1-S3): commit `-S -s`, PR, fresh review, merge and wait for live `OCIRepository/tankarr-oci-chart` Ready. Route: parent.

## Log

- L1: usuario 2026-11-20 pidió ejecutar el slice OCI de punta a punta; PR #775 mergeó pero el live `OCIRepository` quedó `FetchFailed` con el mensaje de S1.
- L2: evidencia — `kubectl -n flux-system describe ocirepository tankarr-oci-chart` mostró `FetchFailed` por timeout al gateway; `kubectl -n forgejo get svc` expuso `forgejo-forgejo-http` ClusterIP en puerto 3000; `.agents/skills/forgejo-registry/SKILL.md:26-28` prescribe Service DNS + insecure para consumidores in-cluster.
- L3: validación 2026-11-20: `check-odd-plan` PASS, `validate-kustomize` PASS 272/0, `validate-kubeconform` PASS 272 overlays/0 invalid, `check-base-integrity` PASS, doc-links PASS, `git diff --check` exit 0, `testing:workload` PASS 7/7 y `testing:contract` `INCOMPLETE` offline. Tag y digest del chart quedan idénticos; sólo cambia URL consumer e `insecure: true`. Verificación live `OCIRepository Ready` ocurre post-merge.
