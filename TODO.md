# mise & CLI environment
- deploy openbao & enable `transit engine` for secrets & put github & codeberg TOKENS on it 
- then fetching them with & through `mise` in the project `mise.toml`
# athanor homelab - Roadmap & Tasks
- [ ] read `ai-prompts.md` for continuing with `label strategy`
# ADR: namespace topology refactoring
- create `storage`, `observability`, `network` & `security` namespaces.
# `type: oci` refactor & switching
- `cnpg` & `vm`
# tofu & openbao (infrastructure as code)
- refactor `tofu` code to use a single `kubernetes_service_role` for eso 
  - instead of the current `service_role-per-app` model (over-engineering for a single-node homelab).
# cilium 
- #TODO: create `kind: GatewayClass` manifest & read `cilium & gateway API integration` cilium's docs page
# rustfs
- #TODO: rustfs `k-scaffold` and directory organization
## In Progress
- [x] Configure dedicated Longhorn StorageClass for CNPG
#TODO: read longhorn's docs `data locality` page & cloudnativepg docs 
  - this because of the customized `StorageClass` resource created for CloudNativePG

## Backlog
- [ ] Implement network policies for Forgejo
- [ ] Enable S3 backup for PostgreSQL

# bash scripts 
- all the `<app>/base/kustomization.yaml` manifests should have the `recommended labels`
- create a bash scripts that searches for those manifests, reads them & if they do not have the labels the script will write them and even create the file itself
  - **creative name:** a `kustomization.yaml` 'template generator' if you will
## mise tasks `cluster:helm-audit`
- [ ] make it agnostic & idempotent
# observability
- [ ] alerting stack (cluster-scoped) (`VMAlertmanager, VMAlert, VMRule` manifests)
  - [ ] auth & access (`VMAuth, VMUser` manifests)
  - [ ] probing (`VMProbe` manifests)
- [ ] **CI integration**: integrate `mise-tasks` with victoriametrics (`pushgateway` logic, short-lived jobs)
  - future: integrate the `centralized CI workflow in mise` with victoriametrics & observability
    - `stevearc/overseer.nvim` "A task runner and job management plugin for Neovim"
# labels selectors 
- [ ] refactor `CiliumClusterWideNetworkPolicy` manifest with `set-based` **label selectors** (`matchExpressions` field)
- I've been using just `equally-based` type (`matchLabels`)

