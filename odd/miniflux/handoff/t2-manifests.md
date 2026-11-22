# T2 handoff — Miniflux manifests

- Created `apps/miniflux/**`: namespace, two app-template HelmReleases (Miniflux + gost), two CNPs, HTTPRoute with Authelia ext-authz, VMServiceScrape, CNPG Cluster, base/production kustomizations and README.
- Parent-owned additions: Authelia ReferenceGrant entry for namespace `miniflux`, and aggregator adoption line in `apps/kustomization.yaml` (deploy action, flagged in PR).
- Fixed before commit: removed nonexistent `initdb.secret.name: miniflux-db-creds`; CNPG generates `miniflux-db-app` and the app reads `uri`.
- Deliberate gaps recorded in README: Miniflux image digest unverified (Docker Hub 401 / GHCR 404), Barman deferred (no `k8s/miniflux` payload in contracts/contract.yaml), Tor chain deferred (no verified image pin or leak proof). Proxy is gost HTTP CONNECT fail-closed but NOT anonymous.
- App-level OIDC deferred; edge protection via Authelia HTTPRoute filter.
- Validation: kustomize 2/2 PASS; kubeconform 16/16 valid; no forbidden `networkpolicies|toFQDNs|external-gateway` hits; diff check clean; no secret values.
- Covered S2-S6 in the declared partial form; no commit by the writer.
