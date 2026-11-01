<div align="center">

<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/media/banner-light.svg" />
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/banner.svg" />
  <img src="docs/media/banner.svg" alt="Athanor — home operations. Steady heat, sealed vessel." />
</picture>

## ⚗️ Athanor — Home Operations Repository 🚧

_... a single-node homelab, kept at steady heat — managed with Flux, OpenTofu, and Forgejo Actions_ 🤖

╌ ╌ ╌ 🔥 ╌ ╌ ╌

</div>

---

## 💡 Overview

This is a mono repository for home infrastructure and a single-node Kubernetes cluster
(`athanor`). It follows Infrastructure as Code (IaC) and GitOps practices using
[Flux](https://fluxcd.io/),
[OpenTofu](https://opentofu.org/),
[Kustomize](https://kustomize.io/),
[Cilium](https://cilium.io/),
and [Forgejo Actions](https://forgejo.org/) for continuous integration.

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

```sh
📁 apps
├── 📁 atuin
├── 📁 coder
├── 📁 ddns-updater
├── 📁 forgejo
├── 📁 forgejo-runner
├── 📁 headplane
├── 📁 headscale
├── 📁 linkding
├── 📁 observability
├── 📁 portfolio-site
└── 📁 quartz-website
```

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

Secrets follow SOPS + Teller, with OpenBao as the live secret store projected via
External Secrets:

- **Forma is readable, material is not.** `secrets/contract.yaml` (and the allowlist)
  plus `ExternalSecret` manifests describe names and references only. Never print
  SOPS-encrypted manifests, `.sops.yaml`, `.teller.yaml`, or live `Secret` `.data`.
- **OpenBao payloads** follow the normative shape in
  [`docs/conventions/external-secrets-contract.md`](docs/conventions/external-secrets-contract.md)
  — change the contract, run `mise run bao:converge`, then land the manifest.
- **OpenBao root token:** never fetch one without explicit authorisation for that
  specific operation. Never leave one on disk and never print one.
- Home reference: [`docs/guides/homelab-secret-management.md`](docs/guides/homelab-secret-management.md) §6.

---

## 🌐 Networking

- [Cilium](https://cilium.io/) provides eBPF-based networking; every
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
- `openbao` owns mounts, policies, auth backends, and Kubernetes auth roles;
  everything else stays in YAML for Flux.
- `cloudflare` and `codeberg-recovery` cover DNS/edge and mirror recovery.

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
(Flux bootstrap from a test branch → validate → destroy). The live cluster is
post-merge, single-writer only.

---

## 🙏 Gratitude and thanks

Thanks to the [Home Operations](https://discord.gg/home-operations) community and to
[onedr0p/home-ops](https://github.com/onedr0p/home-ops), whose README structure this
file is modelled on. Check out [kubesearch.dev](https://kubesearch.dev/) for ideas on
what to deploy next.
