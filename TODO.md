#TODO:
- k3s debugging:
  - `traefik LoadBalancer service` is active on `k3s`
# homelab future improvements & ideas 
- nvim autocompletion but with `images` for pkm system 
- anki & flashcards system deployment
# backup (velero)
- set up `kopia` on `velero`
- `restic` was discarded; I'll use `kopia` in `velero`
# automation (`renovate bot` & `flux image automation controller`)
- check these 
## In Progress
- [x] Configure dedicated Longhorn StorageClass for CNPG
#TODO: read longhorn's docs `data locality` page & cloudnativepg docs 
  - this because of the customized `StorageClass` resource created for CloudNativePG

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

