# ntfy 
- [x] rotate bear token because it was leaked in the ODD session of `feat/ntfy` (done in `6fe9009`; live rollout pending merge/Forgejo, see `odd/tasks/fix-alerts-pipeline.md` T10.3; phone re-provision stays out-of-band)
# AI skills 
## keepassxc-secrettool
- [ ] create `keepassxc-secrettool` SKILL.md 
## chezmoi dotfiles `SKILL.md`
- [ ] have `Gentleman` agent doing changes automatically upon `chezmoi cd` directory
## testing 
- learn, think & define a testing standard for the homelab

# rustfs s3 backend in `tofu/openbao/`
- enable s3 backend for `.tfstate` data in `tofu/openbao/`
# AI performance (gentleman programming approaches)
- "medi tu piso"
- measure tokens, system prompt, MCP, etc; from where I'm starting in the AI session
## switch from `opencode` to `gentle-shell` (pay API key chinese)

# longhorn backup logic & `VolumeSnapshot` for stateful workloads
- [ ] pending 
# homelab future improvements & ideas 
- nvim autocompletion but with `images` for pkm system 
- [ ] Kata Containers isolation for CI jobs — deferred, criterion + gates in [docs/guides/future-improvements/kata-containers-isolation.md](docs/guides/future-improvements/kata-containers-isolation.md); cheaper first step (gVisor via the host Podman) is in that file's §8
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
- [ ] **vmsingle scrapes the same targets as vmagent** — every series is stored twice (the database's copy has no `cluster`/`datacenter` external labels). Track: `odd/tasks/victoriametrics-self-scrape-dedup.md` (belongs to the ADR-016/ADR-060 collection model; needs its own worktree)
- [ ] **LLM usage observability** — contract + Grafana dashboard + `VMRule` alerts landed on `feat/llm-usage-observability`; still open: (a) merge it (Flux tracks `main`, so it is not live yet), (b) the host-side producer that pushes `usage.db` into the contract belongs to `~/sysadmin/odd/tasks/openrouter-harness.md`. Track: `odd/tasks/llm-usage-observability.md`
- [ ] alerting stack (cluster-scoped) (`VMAlertmanager, VMAlert, VMRule` manifests)
  - [ ] auth & access (`VMAuth, VMUser` manifests)
  - [ ] probing (`VMProbe` manifests)
- [ ] **CI integration**: integrate `mise-tasks` with victoriametrics (`pushgateway` logic, short-lived jobs)
  - future: integrate the `centralized CI workflow in mise` with victoriametrics & observability
    - `stevearc/overseer.nvim` "A task runner and job management plugin for Neovim"
# labels selectors 
- [ ] refactor `CiliumClusterwideNetworkPolicy` manifests to use namespace-prefixed `matchLabels` (ADR-0013)
- I've been using just `equally-based` type (`matchLabels`)
# cluster policy noise (hubble, 2026-10-10, L6 headscale — future worktrees, one per owner)
- cilium agent `cilium-vl6km` ~3 restarts/hour (734 in 10d) — find why
- pre-existing DENIEDs: cnpg-operator -> forgejo-db:8000, vmagent -> longhorn-manager:9500 — missing CNP rules in their own files?
- flux check lies on operator-managed Flux (label selector) — document kubectl-CR inspection instead

