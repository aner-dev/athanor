# Empty CNP Manifest Templates

| Target File Path | Primary Ingress / Egress Rules |
| :--- | :--- |
| `infrastructure/ingress/blocky/base/cnp.yaml` | Ingress: DNS (53/UDP+TCP) from cluster. Egress: Upstream DNS to World. |
| `apps/forgejo-runner/base/networking/cnp.yaml` | Egress: Forgejo instance, K8s API server, and World (for job fetching/deps). |
| `infrastructure/controllers/observability/node-exporter/base/networking/cnp.yaml` | Ingress: Scrape port (9100/TCP) from `victoriametrics`. |
| `infrastructure/controllers/observability/black-exporter/base/networking/cnp.yaml` | Ingress: Probe port (9115/TCP) from `victoriametrics`. Egress: Cluster & World. |
| `infrastructure/configs/security/openbao/base/networking/cnp.yaml` | Ingress: Vault API (8200/TCP) from `external-secrets` & App pods. |
| `infrastructure/controllers/system/atlas/base/networking/cnp.yaml` | Egress: Postgres database endpoints & K8s API server. |
| `apps/observability/ntfy/base/networking/cnp.yaml` | Ingress: Alertmanager / HTTP (80/TCP) from cluster. Egress: Push providers (World). |

---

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

