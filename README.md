<div align="center">

<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/media/banner-light.svg" />
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/banner.svg" />
  <img src="docs/media/banner.svg" alt="Athanor — home operations. Steady heat, sealed vessel." />
</picture>

## ⚗️ Athanor — Home Operations Repository 🚧

_... a GitOps single-node K8s homelab, managed with FluxCD — kept at steady heat_ 🤖

╌ ╌ ╌ 🔥 ╌ ╌ ╌

</div>

---

## 💡 Overview

This is a mono repository for home infrastructure and a single-node Kubernetes cluster
(`athanor`). It follows Infrastructure as Code (IaC) and GitOps practices using
<img src="docs/media/logos/flux.svg" height="20" alt="Flux"/> [Flux](https://github.com/fluxcd/flux2),
<img src="docs/media/logos/opentofu.svg" height="20" alt="OpenTofu"/> [OpenTofu](https://github.com/opentofu/opentofu),
<img src="docs/media/logos/kustomize.png" height="20" alt="Kustomize"/> [Kustomize](https://github.com/kubernetes-sigs/kustomize),
<img src="docs/media/logos/cilium.svg" height="20" alt="Cilium"/> [Cilium](https://github.com/cilium/cilium),
and <img src="docs/media/logos/forgejo.svg" height="20" alt="Forgejo"/> [Forgejo Actions](https://codeberg.org/forgejo/forgejo) for continuous integration.

The rule that shapes everything here:

> **Tofu provisions, GitOps reconciles.** Never manage the same resource from both.

> **Why _athanor_?** In alchemy, the athanor is the slow furnace that holds a steady
> heat over a sealed vessel. That is all it is here: a name and a motto —
> *steady heat, sealed vessel* — for infrastructure that reconciles itself.
> Component descriptions below stay literal; no workload is transmuting anything.

---

## 🌱 Kubernetes

The cluster is a single-node Kubernetes deployment, fully reconciled from git by Flux.
There is one Flux entrypoint:

```sh
📁 clusters
└── 📁 athanor   # single-node production cluster
```

### Layered bootstrap

Flux reconciles the cluster in ordered layers (each layer waits on the previous one):

| Layer | Path | Contents |
|-------|------|----------|
| `layer-01-crds` | `infrastructure/crds` | Base custom resource definitions for platform controllers |
| `layer-02-controllers-core` | `infrastructure/controllers/core` | Core networking, security, storage, system controllers |
| `layer-03-controllers-extended` | `infrastructure/controllers/extended` | Extended networking, observability, security, storage, system |
| `layer-04-configs` | `infrastructure/configs` | Shared platform configuration (networking, storage) |
| `layer-05-applications` | `apps` | User workloads (HelmRelease + Kustomize per service) |

### GitOps

[Flux](https://fluxcd.io/) watches the `clusters/athanor` entrypoint and reconciles
cluster state from this repository. Sources live in `clusters/athanor/sources/`
(OCI + git), and each layer is a `Kustomization` with explicit `dependsOn` ordering,
interval, retry, prune, and wait semantics.

### Directories

```sh
📁 clusters        # Flux entrypoints, sources, bootstrap layers
📁 apps            # Workloads (HelmRelease + Kustomize per service)
📁 infrastructure  # Shared platform pieces (CRDs, controllers, configs)
📁 tofu            # OpenTofu provisioning (bootstrap, OpenBao, Cloudflare, recovery)
📁 docs            # ADRs, conventions, guides, TILs
📁 src             # First-party app code (governed lane, ADR-074; Flux never references it)
📁 tests           # Smoke tests and validation manifests
📁 scripts         # Operational helpers
📁 mirrors         # HTTP mirror configs for external resources
📁 secrets         # Secrets contract (forma only — never cleartext values)
```

Current workloads under `apps/`:

| | App | Upstream |
|---|---|---|
| <img src="docs/media/logos/atuin.svg" height="20" alt="Atuin"/> | `atuin` | [atuinsh/atuin](https://github.com/atuinsh/atuin) |
| <picture><source media="(prefers-color-scheme: light)" srcset="docs/media/logos/coder-dark.svg" /><img src="docs/media/logos/coder-light.svg" height="20" alt="Coder"/></picture> | `coder` | [coder/coder](https://github.com/coder/coder) |
| | `ddns-updater` | custom in-cluster CronJob, no upstream |
| <img src="docs/media/logos/forgejo.svg" height="20" alt="Forgejo"/> | `forgejo` | [forgejo/forgejo](https://codeberg.org/forgejo/forgejo) |
| <img src="docs/media/logos/forgejo.svg" height="20" alt="Forgejo"/> | `forgejo-runner` | [forgejo/runner](https://code.forgejo.org/forgejo/runner) |
| <img src="docs/media/logos/headplane.svg" height="20" alt="Headplane"/> | `headplane` | [tale/headplane](https://github.com/tale/headplane) |
| <img src="docs/media/logos/headscale.svg" height="20" alt="Headscale"/> | `headscale` | [juanfont/headscale](https://github.com/juanfont/headscale) |
<!-- linkding deshabilitado hasta su deployment | <img src="docs/media/logos/linkding.svg" height="20" alt="linkding"/> | `linkding` | [sissbruecker/linkding](https://github.com/sissbruecker/linkding) | -->
| <picture><source media="(prefers-color-scheme: light)" srcset="docs/media/logos/opentelemetry.svg" /><img src="docs/media/logos/opentelemetry-white.svg" height="20" alt="OpenTelemetry"/></picture> <img src="docs/media/logos/ntfy.png" height="20" alt="ntfy"/> | `observability` | [open-telemetry](https://github.com/open-telemetry) · [binwiederhier/ntfy](https://github.com/binwiederhier/ntfy) |
| | `portfolio-site` | first-party, no upstream |
| | `quartz-website` | [jackyzha0/quartz](https://github.com/jackyzha0/quartz) |

### Flux workflow

```mermaid
graph TD
    L1[Kustomization: layer-01-crds] --> L2[Kustomization: layer-02-controllers-core]
    L2 --> L3[Kustomization: layer-03-controllers-extended]
    L3 --> L4[Kustomization: layer-04-configs]
    L4 --> L5[Kustomization: layer-05-applications]
    L5 --> A(HelmRelease per app in apps/)
```

A workload is never deployed until its layer dependencies are installed and healthy —
e.g. an app needing storage or networking waits on the controller layers first.

---

## 🔐 Secrets

Secrets are encrypted at rest with [SOPS](https://github.com/mozilla/sops) and projected into the cluster from
<picture><source media="(prefers-color-scheme: light)" srcset="docs/media/logos/openbao-black.svg" /><img src="docs/media/logos/openbao-white.svg" height="20" alt="OpenBao"/></picture> [OpenBao](https://github.com/openbao/openbao) via
<img src="docs/media/logos/external-secrets.svg" height="20" alt="External Secrets"/> [External Secrets](https://github.com/external-secrets/external-secrets) — the rule is cleartext values never land in git.
Contract: [`docs/guides/homelab-secret-management.md`](docs/guides/homelab-secret-management.md).

---

## 🌐 Networking

- <img src="docs/media/logos/cilium.svg" height="20" alt="Cilium"/> [Cilium](https://github.com/cilium/cilium) provides eBPF-based networking; every
  `CiliumNetworkPolicy` uses namespace-prefixed `matchLabels`.
- Gateway API resources and wildcard TLS certificates are consolidated per ADR-026.
- Private wildcard DNS uses the `.internal` TLD (ADR-027).
- Kustomization is the SSOT for labels — never duplicate label declarations in
  resources (ADR-045).

---

## ⚙️ Provisioning

`tofu/` owns what GitOps must not touch:

```sh
📁 tofu
├── 📁 cloudflare
├── 📁 codeberg-recovery
├── 📁 flux-bootstrap
└── 📁 openbao
```

- `flux-bootstrap` creates the cluster entrypoint Flux then reconciles.
- `openbao` owns mounts, policies, auth backends, and Kubernetes auth roles — <picture><source media="(prefers-color-scheme: light)" srcset="docs/media/logos/openbao-black.svg" /><img src="docs/media/logos/openbao-white.svg" height="20" alt="OpenBao"/></picture> [OpenBao](https://github.com/openbao/openbao);
  everything else stays in YAML for Flux.
- `cloudflare` and `codeberg-recovery` cover DNS/edge and mirror recovery — <img src="docs/media/logos/cloudflare.svg" height="20" alt="Cloudflare"/> [Cloudflare](https://www.cloudflare.com/), <img src="docs/media/logos/codeberg.svg" height="20" alt="Codeberg"/> [Codeberg](https://codeberg.org/).

---

## 🖥️ Workstation

Linux-first since day one: the operator seat is
<picture><source media="(prefers-color-scheme: light)" srcset="docs/media/logos/arch-dark.svg" /><img src="docs/media/logos/arch-light.svg" height="20" alt="Arch Linux"/></picture> [Arch Linux](https://archlinux.org/) with
<img src="docs/media/logos/omarchy.png" height="20" alt="Omarchy"/> [Omarchy](https://omarchy.org/) — systemd, because the ecosystem runs on it.
Previously Artix + OpenRC (still the personal preference); that era is history,
kept in git — not in the live config.

---

## 📦 Hardware requirements

Single node = the cluster. These numbers come from the reference box (`docs/guides/hardware-inventory.md`) and the workload budget (`docs/conventions/hardware-limits.md`).

| | Item | Reference build | Minimum to run it | Why |
|---|---|---|---|---|
| ⚙️ | CPU | Ryzen 5 5600GT, 6C/12T | 6C/12T (8 threads floor) | 2 cores / 4 threads + 4 GB are reserved for the system; ~8000m left for workloads |
| 🧠 | RAM | 32 GB (27 GiB usable) | 32 GB; 16 GB only for a trimmed stack | 4 GB reserve → 28 GB workload budget; VM plane alone is 1100m / 2 Gi + 24 Gi PVCs |
| 💾 | Storage | 1 TB NVMe (953 GB) | 1 TB NVMe SSD | `/var/lib/longhorn` bind-mount (ADR-012) + Longhorn needs shared mounts + `open-iscsi` |
| 🚫 | GPU | none (integrated Vega) | none | CPU-only by design |
| 🌐 | Network | Realtek 1 GbE wired | 1 GbE wired | Cilium L2 announcements / Gateway LB |
| 🐧 | OS / init | Arch Linux + Omarchy, systemd, cgroup v2 | Any Linux, kernel ≥ 5.4, cgroup v2, systemd **or** OpenRC | Checked by `mise/tasks/k3d/up` preflight |
| 🔒 | Firmware | UEFI, LUKS/LVM | UEFI, LUKS/LVM layout recommended | Matches `hardware-inventory.md` disk layout |

What doesn't matter: GPU, Wi-Fi, Bluetooth. What does: wired Ethernet, fast NVMe, enough RAM.

---

## 🚀 Setup instructions (Linux)

> **Linux-only.** This repo pins `lockfile_platforms = ["linux-x64"]` in `mise.toml`. There is no Windows adaptation and none is planned. WSL is not supported — you need a real Linux host with cgroup v2 and BPF.

### 0. 🔍 Host preflight

```sh
uname -r
# want: >= 5.4

mount | rg -- ' /sys/fs/bpf '
# want: type bpf

mount | rg -- ' /sys/fs/cgroup '
# want: type cgroup2
```

If BPF or cgroup v2 is missing, stop here — k3s/Cilium won't run.

### 1. 🧰 Install the toolchain

All versions are pinned in `mise.toml` / `mise.lock`. Never `mise install --bump`.

```sh
mise install --locked
mise exec -- flux check --pre
mise exec -- podman --version
mise exec -- k3d --version
```

You get: `helm`, `kubectl`, `kustomize`, `flux2`, `opentofu`, `sops`/`rage`, `k3d`, `podman`, `cilium-cli`, `kubeconform`, `yamllint`, `shellcheck`, plus Python 3.13 for the `yamllint` backend. See `docs/conventions/tooling-mise.md`.

### 2. 📥 Clone

`forgejo` is canonical. `main` is a read-only mirror — work happens on feature branches in worktrees.

```sh
git clone <forgejo-url>/athanor.git
cd athanor
git fetch forgejo
```

Before pushing, verify base integrity:

```sh
scripts/check-base-integrity.sh --base forgejo/main --all
```

See `docs/conventions/update-strategy.md` (rule 4) and ADR-087.

### 3. 🔑 Secrets bootstrap (minimum, names only)

You need three age identities in `~/.config/sops/age/` (see `docs/guides/sops-implementation-manual.md`):

- `aner-artix-athanor`
- `flux-operator-athanor`
- `athanor-backup-key`

`.sops.yaml` uses a multi-recipient rule. Export the key file location:

```sh
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
```

And `mise.toml` injects the Flux age key via `TF_VAR_age_private_key` (empty under `ATHANOR_CI_GATE=1`, so CI never touches workstation keys).

Default secret vehicle is ESO + OpenBao, not SOPS (SOPS is the alerting-path exception). Contract lives in `contracts/contract.yaml` — propose changes via the `secret-contract-proposal` skill, never edit it directly. Payload shape: `docs/conventions/external-secrets-contract.md` (ADR-088).

Never print secret values. Never read live `Secret` `.data`.

### 4. ✅ Validate without a cluster (L1–L4)

```sh
./scripts/validate-changed.sh
```

This runs the scoped L1–L3 fail-fast chain (`validate-yaml`, `validate-kustomize`, `kubeconform`, `kube-linter`, `flux-schema`). Full ladder L1→L6: `docs/guides/testing-and-validation.md`.

### 5. 🧪 Disposable cluster first (recommended)

Podman-first. Rootless for the runner socket, rootful on-demand for k3d (ADR-099).

```sh
mise run k3d:up
mise run k3d:validate
mise run k3d:down
```

What `up` does: creates a per-branch k3d cluster (`rancher/k3s:v1.34.5-k3s1`), installs Cilium, and waits for Cilium plus `local-path-provisioner` readiness. `validate` keeps `cilium-dbg preflight validate-cnp` and SOPS decrypt as gates, and reports `cilium connectivity test` as INFORMATIONAL (rc + log/JUnit artifacts visible), per `.agents/skills/k3d-local-dev/SKILL.md`. The current loop does NOT run `flux bootstrap git`; stage 2 is explicitly skipped, so P7 (secrets projection) remains a SIGNAL, not a PASS.

Pre-session socket recipe (rootful):

```sh
export DOCKER_HOST=unix:///run/podman-rootful/podman.sock
```

See `docs/k3d/session-start.sh` and `docs/adr/099-persistent-rootful-socket-k3d-validation.md`.

### 6. 🏭 Production bootstrap

Only after the disposable loop is green:

```sh
mise run tofu:flux:init
mise run tofu:flux:plan
mise run tofu:flux:apply
```

This reconciles `clusters/athanor` via `clusters/athanor/flux-system/flux-instance.yaml` (Flux 2.9.1, sync from Forgejo SSH). Then converge OpenBao payloads:

```sh
mise run bao:converge
mise run bao:audit
```

Rationale: ADR-030 (cluster entrypoint), `tofu/flux-bootstrap/`.

### 7. 🌙 Day-2 checks

```sh
mise run bao:audit
scripts/check-base-integrity.sh --base forgejo/main --all
mise run ci:watch
```

### ✅ Checklist

- [ ] Linux, kernel ≥ 5.4, `/sys/fs/bpf` type `bpf`, cgroup v2
- [ ] `mise install --locked` green + `flux check --pre` green
- [ ] Three age keys present, `SOPS_AGE_KEY_FILE` exported
- [ ] `validate-changed.sh` green
- [ ] `k3d:up → validate → down` green
- [ ] `tofu:flux:apply` + `bao:converge` + `bao:audit` green (prod only)

---

## 📚 Docs

Start at [`docs/`](docs/) — two doors, per [`docs/README.md`](docs/README.md):

| Path | Contents |
|------|----------|
| [`docs/adr/`](docs/adr/) | Architecture decision records + [index](docs/adr/INDEX.md) — check `Status` before changing anything load-bearing |
| [`docs/conventions/`](docs/conventions/) | Naming, labels, file structure, manifest patterns, [mise toolchain](docs/conventions/tooling-mise.md) |
| [`docs/guides/`](docs/guides/) | Runbooks, references, [testing and validation](docs/guides/testing-and-validation.md) |
| [`docs/til/`](docs/til/) | Dated learnings and gotchas |

Key conventions: [ubiquitous language](docs/conventions/ubiquitous-language.md),
[kustomize overlays](docs/conventions/kustomize-overlays.md)
(`base/` holds shape, env overlays hold values only),
[external-secrets contract](docs/conventions/external-secrets-contract.md),
and the [4-bucket taxonomy](docs/conventions/) (`athanor-backups`, `athanor-vault`,
`athanor-media`, `athanor-public`).

Pre-merge Kubernetes validation runs through the disposable `k3d-local-dev` loop
(create branch-named cluster → validate CNPs/connectivity/SOPS → destroy). Flux
bootstrap from a test branch is NOT performed by the current wrapper; P7 remains a
SIGNAL because ESO is intentionally absent from this lane. The live cluster is
post-merge, single-writer only.
