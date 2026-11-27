# T3 handoff — per-app DB ingress

- Added apps/miniflux/base/storage/cnp-db.yaml: CiliumNetworkPolicy miniflux-db-cnp, endpointSelector athanor.io/db-engine=postgresql, ingress fromEndpoints app.kubernetes.io/name=miniflux + k8s:io.kubernetes.pod.namespace=miniflux to port 5432/TCP.
- Registered the document in apps/miniflux/base/kustomization.yaml.
- Mirrors apps/forgejo/base/networking/cnp.yaml:215-243 and respects ADR-081 gates A/B/C and ADR-040/061 selector forms.
- No env-bound IP in base; no secret values.
