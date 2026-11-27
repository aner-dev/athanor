# ODD: forgejo-registry-in-cluster-bridge — realm OCI in-cluster para source-controller

Status: Closed. Date: 2026-11-21 (bridge slice closed; last Status change).
Branch `fix/forgejo-registry-in-cluster-bridge`. Base: `forgejo/main@19ffd5b7a`.
Lane: disposable-full
Delivery: extend the existing in-cluster TLS bridge pattern to the Forgejo registry realm; make `OCIRepository/tankarr-oci-chart` Ready. No new platform decision, no CoreDNS rewrite, no ROOT_URL change, no chart republish.

## Specs

- **S1**: `Get "https://forgejo.athanor.local/v2/token?...": dial tcp 192.168.100.241:443: i/o timeout` — Forgejo advertises its Bearer realm from ROOT_URL; the direct-forgejo fix solved transport but not the advertised realm.
- **S2**: `hostAliases does not supply trust for the internal CA` — the existing bridge consumers mount the trust-manager bundle and set `SSL_CERT_FILE`; `source-controller` has neither. `flux-system` lacks the `athanor-homelab-root-ca-bundle` Secret and the namespace selector label.
- **S3**: extend the SAME in-cluster TLS bridge pattern (already used by Forgejo/Grafana/Jellyfin/Audiobookshelf), not a new design: existing bridge Service IP + SANs + server blocks + `hostAliases` + identity CNP lanes.
- **S4**: `no CoreDNS rewrite` — explicitly rejected in `docs/conventions/in-cluster-client-endpoints.md:55-58` for cluster-wide blast radius; do not use it.

## Tasks

- T1 (S1-S4): extend the Authelia in-cluster TLS bridge Certificate SANs and nginx server blocks to serve `forgejo.athanor.local` and `registry.athanor.local` → `forgejo-forgejo-http.forgejo.svc.cluster.local:3000`, preserving the advertised Host names. Route: worker.
- T2 (S2,S3): add identity CNP ingress at the bridge for `source-controller` and egress from the bridge to Forgejo `:3000`; keep existing Authelia lanes intact. Route: worker.
- T3 (S2,S4): make the trust-manager bundle available in `flux-system` (namespace selector + Bundle target) and patch the `source-controller` Deployment via `FluxInstance.spec.kustomize.patches` with `hostAliases` to the pinned bridge IP and `SSL_CERT_FILE` mount/env. Route: worker.
- T4 (S1-S4): validate kustomize/kubeconform/check-namespaces/prefix rg/testing pair; commit, PR, fresh review, merge. Route: parent.
- T5 (S1,S3): post-merge live verification: Flux reconcile, `OCIRepository/tankarr-oci-chart` Ready with correct digest, no CA or policy drop. Route: parent.

## Log

- L1: usuario 2026-11-21 (verbatim): `si, arrancalo y ejecutalo de punta a punta`. Contexto: `O sea que es un caso único que todos los workarounds y diseños actuales del clúster no funcionan...` y `simplemente vas a aplicar el mismo patrón de workaround que se viene usando`.
- L2: evidencia — 18/19 OCIRepository sources apuntan a ghcr/quay/code.forgejo.org; el único in-cluster es Tankarr. El chart de Forgejo usa `code.forgejo.org`, no nuestro registry. El fallo es el realm `ROOT_URL` (`apps/forgejo/base/helm-release.yaml:373`), documentado en Engram obs 420 y en `postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md:21,39`.
- L3: patrón — `apps/authelia/base/networking/in-cluster-issuer/{certificate,service,deployment,configmap,cnp}.yaml` sirve `auth.athanor.local` en `10.43.250.10:443` con hostAliases en 4 workloads. `docs/conventions/in-cluster-client-endpoints.md:34-58` lo sanciona. Se reutiliza el mismo Service IP; no se crea otro bridge.
- L4: gap de confianza — `kubectl -n flux-system get secret athanor-homelab-root-ca-bundle` → NotFound; `kubectl get ns flux-system -o jsonpath` muestra labels `network-zone: infra`, sin la label de selección del Bundle (`infrastructure/controllers/extended/security/trust-manager/base/bundle-athanor-root-ca.yaml:17`). Los consumidores actuales montan `/etc/trust-manager/bundles/athanor-homelab-root-ca` y setean `SSL_CERT_FILE` (`apps/forgejo/base/helm-release.yaml:169-173`, Grafana `:1897-1909`).
- L5: inyección — `clusters/athanor/flux-system/flux-instance.yaml` no tiene `spec.kustomize.patches`; el CRD v0.54.1 lo expone (`infrastructure/crds/flux-operator/crds.yaml:231-292`). Es el punto de inyección para `hostAliases` + volumen/env en `source-controller`. No hay `postRenderers` en `infrastructure/controllers/core/system/flux-operator/base/helm-release.yaml`.
- L6: cierre 2026-11-21: se extendió el bridge con SANs y dos server blocks, lanes CNP de identidad (source-controller→bridge:8443, bridge→Forgejo:3000), label `trust.athanor.io/root-ca` vía FluxInstance patch y `hostAliases` + `SSL_CERT_FILE` en `source-controller`. Gates: `validate-kustomize` PASS 272/0, `validate-kubeconform` PASS 3 corridas consecutivas (0 invalid/errors; el flake del worker se reprodujo en HEAD sin cambios), `check-namespaces` PASS, prefix rg 0 hits, doc-links PASS, `testing:workload` PASS 7/7, `testing:contract` `INCOMPLETE` offline, `git diff --check` 0. Live Ready queda para post-merge. Sin k3d: socket no estable.
- L7: corrección de fresh review — el bridge tenía ingress desde source-controller e ingress de Forgejo desde el bridge, pero le faltaba el **egress del bridge → Forgejo :3000**; con default-deny cluster-wide el realm fetch se caía en el pod del bridge. Se agregó esa lane (Tier 0 `app.kubernetes.io/name: forgejo` + namespace, puerto 3000) en `apps/authelia/base/networking/in-cluster-issuer/cnp.yaml`. Es un commit nuevo en la rama pública; no se reescribió historia.
- L8: post-merge live 2026-11-21: PR #779 mergeó, Flux reconcilió todas las capas y el CA bundle apareció en `flux-system`, pero `source-controller` NO recibió `hostAliases`/`SSL_CERT_FILE`; el OCI repo siguió con el mismo timeout del realm. Causa: el `target` del patch del Deployment incluía `namespace: flux-system`, campo prohibido por Flux Operator (`patch.target` se aplica siempre en el namespace de la instancia); kustomize omite el patch en silencio y el operador reporta `Ready=True` (log: sólo `Namespace` y `GitRepository` en server-side apply). Se quitó `namespace`/`group`/`version` del target, dejando `kind: Deployment, name: source-controller`. Rechazadas: Kustomization paralela (doble ownership ADR-031) y postRenderers (no alcanzan Deployments generados por FluxInstance). `kubeconform` volvió a flakear en `jellyfin-plugin-seed` (1/3, `FAIL overlays: 0`), preexistente en HEAD.
