# Guides — start here

Two doors, one repo. Pick yours.

## Door 1 — Evaluating this homelab (hiring)

The fastest path to understanding how this cluster is designed and why:

1. [Flux dependency graph](architecture/flux-dependency-graph-mermaid.md) — the whole system in eight nodes: CRDs → infrastructure → configs & secrets → apps → ingress.
2. [ADR-001](../adr/001-repository-structure.md) — how the repository is organized.
3. [ADR-010](../adr/010-fluxcd-orchestration-layers-architecture.md) — the Flux layering strategy.
4. [ADR-030](../adr/030-flux-bootstrap-cluster-entrypoint.md) — how the cluster bootstraps from zero.
5. [Conventions](../conventions/) — the standards that keep the repo consistent (including the [mise toolchain standard](../conventions/tooling-mise.md)).
6. [Secret management](homelab-secret-management.md) + [TILs](../til/) — how it fails and what was learned (e.g. pinning toolchain versions after a kustomize regression).

What this demonstrates: single-node Kubernetes, fully GitOps-managed (Flux), sealed secrets (SOPS + age), Cilium networking, and every infrastructure decision recorded as an ADR.

## Door 2 — Operating this homelab

Day-to-day runbooks and references:

- [mise + tofu CLI cheatsheet](mise-tofu-cli-cheatsheet.md)
- [Hardware inventory](hardware-inventory.md) (athanor node specs + detection commands)
- [Node maintenance](node-maintenance.md)
- [Safe-poweroff operator guide](safe-poweroff-human-guide.md) (the `safeoff` rule, failure playbook, post-boot verification; normative rule in `../conventions/host-shutdown-standard.md`)
- [Observability stack](observability-stack.md)
- [Alerts pipeline](alerts-pipeline.md) (Flux + VMAlertmanager + ntfy, and every why)
- [Agent ntfy reader](agent-ntfy-reader.md) (attended, report-only reads of the four alert topics; `mise run ntfy:agent`)
- [SLO runbook — portfolio availability](slo-portfolio-availability-runbook.md) (what fires, first queries, regeneration; policy in [conventions/slo-policy.md](../conventions/slo-policy.md))
- [Testing and validation](testing-and-validation.md)
- [Secret management](homelab-secret-management.md)
- [Vaultwarden human guide](vaultwarden-human-guide.md) (internal-only daily web-vault use; KeePassXC stays local, native clients pending)
- [GitHub credentials runbook](github-credentials-runbook.md) (provision, rotate, revoke the three credential classes)
- [Network reference and IPAM](homelab-networking.md) (Cilium + Gateway API foundation, zero-trust HOW, honest appendix, mesh future)
- [GOST egress proxy](gost-egress-proxy-human-guide.md) (human guide: media-only forward proxy, stable consumer interface, verification, rollback, and the gates that remain)
- [Gateway backends hierarchy](gateway-backends-hierarchy.md) (every hostname → gateway → service:port, and why the layers are shaped that way)
- [Tailscale usage](tailscale-usage.md) (human guide: enroll Linux/Android, exit node, subnet routes, troubleshooting)
- [Windows games on Linux](windows-to-linux-game-workflow.md) (native → Proton → Wine-Staging → emulation; Raven status and launcher contract)
- [Post-VPS headscale operations](post-vps-headscale-operations.md) (runbook for after the VPS purchase: control-plane move, own DERP, exit HA, decommission)
- [CRD layer explainer](architecture/architecture-layer-crd.md)
- [PS1 dry-run](ps1-dry-run.md) (BIOS origins, `scripts/ps1-ingest.sh`, CHD/m3u pipeline, MangoHud baseline)
- [ROM acquisition engine](rom-acquisition.md) (adapters, recorded provenance, `scripts/rom-acquire.py`)
- [SDRL ingest pipeline](sdrl-ingest-pipeline.md) (byte topology `incoming/` → `verified/` → `media/games`, single writer, hardlink seeding, post-verification Enrichment handoff, emulator firmware profiles; contract in [conventions/acquisition-sdrl.md](../conventions/acquisition-sdrl.md))
- [PS1 disc adapter](sdrl-ps1-adapter.md) (own-media dumps: `SDRL_PS1_SOURCE_DIRS` + `SDRL_PS1_DAT`, size+CRC32 identity, `.cue`/`.bin` → `.chd`, `.m3u` in disc order, `promote` only with `VERIFIED`; no ROM or BIOS download)
- [N64 cart adapter](sdrl-n64-adapter.md) (own-cart dumps: `SDRL_N64_SOURCE_DIRS` + `SDRL_N64_DAT`, `.z64`/`.v64`/`.n64` magic bytes normalised to big-endian `.z64` before size+CRC32 verification, `promote` only with `VERIFIED`; no ROM or BIOS download, hardware is a cartridge plus a dumper)
- [PS2 DVD adapter](sdrl-ps2-adapter.md) (own-media DVDs: `SDRL_PS2_SOURCE_DIRS` + `SDRL_PS2_DAT`, `.iso` 2048 only — a 2352 `.bin` is rejected instead of re-sectorised — size+CRC32 verified **before** `createdvd`, `.m3u` in disc order, `promote` only with `VERIFIED`; no ROM or BIOS download, the PS2 BIOS stays outside the corpus)
- [GameCube disc adapter](sdrl-gc-adapter.md) (own-media CleanRip ISOs: `SDRL_GC_SOURCE_DIRS` + `SDRL_GC_DAT`, optional `.bca` kept as a sidecar outside the identity, size+CRC32 verified on the ISO **before** `dolphin-tool convert -f rvz -c zstd`, `dolphin-tool verify` for the container, `.m3u` in disc order, `promote` only with `VERIFIED`; no ROM or BIOS download — GameCube needs none and the adapter generates none)
- [PS3 disc adapter](sdrl-ps3-adapter.md) (own-media **decrypted** ISOs only — `CD001` at `0x8000`, an encrypted dump is rejected with the separate-key reason: `SDRL_PS3_SOURCE_DIRS` + `SDRL_PS3_DAT`, key identifiers only in `SDRL_PS3_KEY_IDS` — never bytes — size+CRC32 against the Redump PS3 DAT, no container step (the ISO is what RPCS3 opens), `.m3u` in disc order, `promote` only with `VERIFIED`; no ROM, firmware, key download and no decryption implemented; Class B residual only, PS3 titles with a PC build are Class A/Proton and out of this lane)
- [Emu config as code](emu-config-as-code.md) (an emulator's settings declared as a TOML profile in the repo, merged surgically into `settings.ini` by an idempotent applier with a `--check` drift gate and a one-time backup, and proven by effect with `scripts/emu-smoke.sh`: firmware identity → config applied → boot without `No BIOS image found`; the same mould for PCSX2/Dolphin/gopher64/RPCS3, with the gaps named)
- [ROMarr staging bridge](sdrl-romarr-bridge.md) (library-directory bridge: staged files → DAT via `sdrl_dats.verify_file` → `verified/<platform>`, hardlink/no-move, ADR-129 single writer; no measured import API)

## Full index

Every file, so nothing hides. Blurbs are one line; open the file for depth.

**Architecture** (`architecture/`): [Flux dependency graph](architecture/flux-dependency-graph-mermaid.md) (system in eight nodes), [CRD layer explainer](architecture/architecture-layer-crd.md) (Boss/Manager/Workers pattern).

**CI** (`ci/`): [mise tasks vs K8s Jobs](ci/mise-tasks-vs-k8s-jobs.md) (when to use each runtime).

**Cluster architecture** (`cluster-architecture/`): [stateful/stateless split proposal](cluster-architecture/adr-001-stateful-stateless-split.md) (two-cluster future with ClusterMesh).

**Future improvements** (`future-improvements/`): [automated app environment](future-improvements/automated-app-environment.md) (per-app secret isolation proposal), [Cilium gateways](future-improvements/cilium-gateways.md) (when to enable TCP on a Gateway), [DoT notes](future-improvements/DoT-implementation.md) (encrypted DNS tradeoffs), [Kata Containers isolation](future-improvements/kata-containers-isolation.md) (VM-isolated CI jobs — deferred, with the supported-path and security-record gates), [OpenBao engine segmentation](future-improvements/openbao-engine-segmentation.md), [PKCS12/JKS note](future-improvements/pkcs12-jks-certicate-cert-manager.md) (Java keystores from cert-manager), [Flux force decision](future-improvements/01-crds.yaml.md) (decision record — ADR candidate, numbering owned by the ADR workflow, do not rewrite here).

**Infrastructure-as-code** (`infrastructure-as-code/`): [cognitive-friction Q&A](infrastructure-as-code/README.md) (structuring Tofu for readability).

**Guides root**: [AirVPN WireGuard check](airvpn-hummingbird-check.md) [Cilium policy strategy](architectural-strategy-cilium-network-policies.md) [alerts pipeline](alerts-pipeline.md) [Blocky DNS deep dive](blocky-deployment.md) [Cilium service mesh notes](cilium-service-mesh-extension.md) [Cilium options](cilium-options.md) [CloudNativePG reference](cloudnative-pg-reference.md) [mTLS connectivity table](cluster-connectivity-mTLS.md) [CNP template](controllers-CiliumNetworkPolicy-template.md) [criticality tiers](criticality-tiers.md) [Forgejo registry images](forgejo-container-registry-images.md) [Gateway backends hierarchy](gateway-backends-hierarchy.md) [GitHub credentials runbook](github-credentials-runbook.md) [GOST egress proxy](gost-egress-proxy-human-guide.md) [network reference + IPAM](homelab-networking.md) [secret management hub](homelab-secret-management.md) [hardware pending purchases](hardware-pending-purchases.md) [HTTPRoute notes](httproute.md) [hostPath reference](k8s-volumes.md) [identity plane second factor](identity-plane-second-factor.md) [label taxonomy](labels-taxonomy.md) [mise+tofu cheatsheet](mise-tofu-cli-cheatsheet.md) [multi-target pattern notes](multi-target-pattern-implementation.md) [networking management reference](networking-management-reference.md) [node maintenance](node-maintenance.md) [observability stack](observability-stack.md) [public app hardening](public-app-hardening-standard.md) [ReferenceGrant guide](referencegrant.md) [security baseline](security-baseline.md) [storage filesystem features](storage-filesystem-native-features.md) [Tailscale usage](tailscale-usage.md) [Windows games on Linux](windows-to-linux-game-workflow.md) [Post-VPS headscale operations](post-vps-headscale-operations.md) [SSO break-glass](sso-break-glass.md) [testing and validation](testing-and-validation.md) [vault bridge decision](vault-bridge-configmap-decision.md) [VictoriaMetrics notes](victoriametrics-deployment.md) [ZeroClaw build notes](zeroclaw-deployment.md) [Vaultwarden human guide](vaultwarden-human-guide.md) (internal-only daily web-vault use; KeePassXC stays local, native clients pending) [AirVPN activation runbook](airvpn-activation-runbook.md) [Bytes source selector](bytes-source-selector.md) [spoken-library audio optimization](spoken-library-audio-optimization.md) [../conventions/audio-optimization.md](../conventions/audio-optimization.md) [Emu config as code](emu-config-as-code.md) [N64 cart adapter](sdrl-n64-adapter.md) [GameCube disc adapter](sdrl-gc-adapter.md) [PS1 disc adapter](sdrl-ps1-adapter.md) [PS2 DVD adapter](sdrl-ps2-adapter.md) [PS3 disc adapter](sdrl-ps3-adapter.md) [ROMarr config as code](romarr-config-as-code.md)

**Conventions** (`../conventions/`): [ROMarr source policy](../conventions/romarr-source-policy.md) (operator-owned enablement, class-level catalog, seccomp mandatory, FlareSolverr as a separate decision), [SDRL acquisition contract](../conventions/acquisition-sdrl.md) (source-driver layer: seven sub-functions, `Candidate`/`Artifact`, provenance recorded and not duplicated, admission by registry config, ROMarr as design reference only), [ntfy topics and auth](../conventions/ntfy-topics-and-auth.md) (topic naming, ACL/token model, rotation), [SLO policy](../conventions/slo-policy.md) (portfolio availability objective, budget policy, monthly review), [UI authentication](../conventions/ui-authentication.md) (which door protects a route, the never-protect list, the verification matrix), [identity plane coverage](../conventions/identity-plane-coverage.md) (per-hostname class + mandatory policy column, the four pieces of attaching a route, enforced by a baseline gate), [audio optimization](../conventions/audio-optimization.md) (normative for ABS audiobooks: `source-copy` default for YouTube-sourced audio, `opus40` as explicit storage fallback, presets SSOT, backup/guard/API read-back, rollback and hard prohibitions).

**Research** (`../research/`): [ROMarr evaluation](../research/romarr-evaluation.md) (ROMarr as the living SDRL reference — sandbox results measured 2026-11-19: clean offline boot, unchanged seeds, `/roms` scan, API/auth surface; Manual Import is UI-only and `/api/v1/...` remains unmeasured), [Gamarr evaluation](../research/gamarr-evaluation.md) (histórico: the first candidate, rejected and never integrated — mono-author, weaker surface).
