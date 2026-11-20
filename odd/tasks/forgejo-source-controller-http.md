# ODD: forgejo-source-controller-http — puerto 3000 para source-controller

Status: Closed. Date: 2026-11-20 (fix closed; last Status change).
Branch `fix/forgejo-source-controller-http`. Base: `forgejo/main@7af79900f`.
Lane: disposable-full
Delivery: one additive CNP port; no workload, chart, provider, VPN or secret change.

## Specs

- **S1**: `failed to pull artifact from 'oci://forgejo-forgejo-http.forgejo.svc.cluster.local:3000/athanor/charts/tankarr': ... dial tcp 10.43.122.247:3000: i/o timeout` — live source-controller cannot reach the Forgejo HTTP/registry port after the URL fix.
- **S2**: `source-controller is the pod that fetches GitRepository` — the existing Forgejo CNP grants source-controller only `:2222`; the OCIRepository path also needs `:3000`.
- **S3**: `io.cilium.k8s.policy.serviceaccount` + `k8s:io.kubernetes.pod.namespace: flux-system` — keep Tier 1 SA + namespace pin (ADR-086), no namespace-wide or world widening.

## Tasks

- T1 (S1-S3): add `3000/TCP` to the existing source-controller ingress rule in `apps/forgejo/base/networking/cnp.yaml`; preserve `:2222` and all other rules. Route: inline.
- T2 (S1-S3): Gate A exact matchLabels, Gate B whitelist trace of Cilium SA/namespace keys, Gate C Tier 1; run `check-namespaces.sh`, prefix rg, kustomize/kubeconform and testing pair. Route: parent.
- T3 (S1-S3): commit `-S -s`, PR, fresh review, merge, then wait for `OCIRepository/tankarr-oci-chart` Ready. Route: parent.

## Log

- L1: usuario 2026-11-20 autorizó ejecutar el slice OCI de punta a punta; PR #775 y #777 mergearon, pero el OCIRepository siguió en `FetchFailed` con el error de S1.
- L2: evidencia — `kubectl -n flux-system describe ocirepository tankarr-oci-chart` mostró timeout al Service DNS; `apps/forgejo/base/networking/cnp.yaml` rule 1b sólo permitía `source-controller:2222`; `design-cilium-policy` exige SA + namespace pin para platform actors sin app name.
- L3: validación 2026-11-20: Gate A exact matchLabels sin cambios; Gate B selector keys trazadas a defaults de Cilium; Gate C Tier 1 SA + namespace. `check-odd-plan` PASS, `check-namespaces` PASS 38 namespaces, rg PCRE2 `--glob '*.yaml'` de namespace sin prefijo 0 hits (el scan sin glob tiene un hit preexistente de prosa en `infrastructure/controllers/core/networking/cilium/README.md`), `validate-kustomize` PASS 272/0, `validate-kubeconform` PASS 272 overlays/0 invalid, `testing:workload` PASS 7/7, `testing:contract` `INCOMPLETE` offline, doc-links PASS y `git diff --check` exit 0. Sin k3d: socket no estable. Live Ready se verifica post-merge.
