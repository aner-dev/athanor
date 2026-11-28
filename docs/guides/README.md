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
- [Cilium L2 watchdog](cilium-l2-watchdog.md) (por qué existe la sonda ARP/TCP, contrato L4-only, mapa de VIPs, límites y vecinos)
- [Alerts pipeline](alerts-pipeline.md) (Flux + VMAlertmanager + ntfy, and every why)
- [Agent ntfy reader](agent-ntfy-reader.md) (attended, report-only reads of the four alert topics; `mise run ntfy:agent`)
- [SLO runbook — portfolio availability](slo-portfolio-availability-runbook.md) (what fires, first queries, regeneration; policy in [conventions/slo-policy.md](../conventions/slo-policy.md))
- [Testing and validation](testing-and-validation.md)
- [Secret management](homelab-secret-management.md)
- [Vaultwarden human guide](vaultwarden-human-guide.md) (internal-only daily web-vault use; KeePassXC stays local, native clients pending)
- [Vaultwarden client decision guide](vaultwarden-client-decision-guide.md) (KeePassXC-Browser vs the approved extension; config-as-code limits and one fill path per login)
- [Vaultwarden usage intent](vaultwarden-usage-intent.md) (why this deployment exists; honest ROI, KeePassXC boundary and conditional triggers)
- [GitHub credentials runbook](github-credentials-runbook.md) (provision, rotate, revoke the three credential classes)
- [Network reference and IPAM](homelab-networking.md) (Cilium + Gateway API foundation, zero-trust HOW, honest appendix, mesh future)
- [GOST egress proxy](gost-egress-proxy-human-guide.md) (human guide: media-only forward proxy, stable consumer interface, verification, rollback, and the gates that remain)
- [ARR egress proxy granularity](arr-egress-proxy-granularity.md) (which app may leave through the proxy, which may not, env var vs in-app scope, and what a VPN does or does not buy)
- [X402 operations](x402-operations.md) (testnet-only facilitator health, RPC failover, signer rotation, reconciliation and explicit non-goals)
- [X402 payment workflow](x402-payment-workflow.md) (receiver vs signer vs payer, testnet caps, Rabby Mobile handoff and OWS API boundaries)
- [Gateway backends hierarchy](gateway-backends-hierarchy.md) (every hostname → gateway → service:port, and why the layers are shaped that way)
- [Ente Photos — Android integration](ente-mobile-integration.md) (endpoint `ente-api.athanor.local`, `/ping` health, bucket CORS gate, endpoint embedded in presigned URLs)
- [Backup — qué se pierde si se muere algo](backup-failure-domains.md) (dominios de falla en lenguaje humano: pod / PVC / nodo, cómo leer un workload en treinta segundos, y el estado medido del clúster)
- [Offsite crypt layer — the flip ceremony](offsite-crypt-ceremony.md) (turn the B2 mirror ciphertext-only: the air-gapped passphrase, the /tmp contract proposal, the manifest diff, the pre-flip plaintext cleanup, the rollback)
- [Ente Photos — backup strategy](ente-backup-strategy.md) (three pieces to decrypt, Barman-only CNPG plane, restore-drill gate)
- [Ente Photos — restore drill](ente-restore-drill.md) (executable stages: PITR to a chosen second, key-material check, object-generation reconciliation, the human decrypt verdict, and the gap no lane covers)
- [Ente Photos — multi-user setup](ente-multi-user-setup.md) (one account per person, admin bootstrap, registration flip, per-person recovery keys; HOW in `.agents/skills/ente-operator/SKILL.md`)
- [Tailscale usage](tailscale-usage.md) (human guide: enroll Linux/Android, exit node, subnet routes, troubleshooting)
- [Tailnet live state](tailnet-live-state.md) (SSOT: nodes, control-plane paths, verified features — read first)
- [Tailnet mobile enroll issues](../../docs/til/2026-11-24-tailscale-mobile-enroll-discriminators.md) (discriminators: CF Upgrade, IME corruption, DNS cascade; read before debugging a phone enroll)
- [Android + Headscale enrollment research](../../docs/research/tailscale-android-headscale-enrollment.md) (vendored official sources + canonical auth-key flow)
- [Post-Headscale VPN setup](post-headscale-vpn-setup.md) (composition contract for mobile access: control plane, enrollment, DNS, subnet route/TLS, app OIDC/BASE_URL)
- [RSS vocabulary](rss-vocabulary.md) (RSS/Atom/OPML terms, feed discovery, YouTube caveat, config-as-code boundary; curated long-form note lives in the operator PKM)
- [RSS security host inventory](rss-security-host-inventory.md) (Arch/Artix/pacman inventory contract for advisory matching; read-only host commands and human-gated remediation)
- [Miniflux RSS setup](miniflux-rss-setup.md) (current identity/source baseline, political domain approach, open gaps and the next source-coverage slice)
- [Miniflux reading workflow](miniflux-reading-workflow.md) (read-only unread report, backfill vs forward rate, category links and ADR-141 overlap rules)
- [Miniflux visual language](miniflux-visual-language.md) (restrained category colors, emoji decoration, code-field contrast and media-proxy boundary)
- [Retired reference](windows-to-linux-game-workflow.md) — stub retained for older links; see ADR-139.
- [Post-VPS headscale operations](post-vps-headscale-operations.md) (runbook for after the VPS purchase: control-plane move, own DERP, exit HA, decommission)
- [Spoken source lookup](spoken-source-lookup.md) (read-only host lookup over ASR snapshots, worksheets, capture stubs and atomic notes; no Qdrant, timestamp citations)
- [Transcript pipeline starter](transcript-pipeline-starter.md) (fresh-session path: SSOT, read order, safe `--check`/`--dry-run` boundary, existing artifacts and new-source checklist)
- [CRD layer explainer](architecture/architecture-layer-crd.md)
- [PS1 dry-run](ps1-dry-run.md) (BIOS origins, `scripts/ps1-ingest.sh`, CHD/m3u pipeline, MangoHud baseline)
- [Retired reference](rom-acquisition.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-ingest-pipeline.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-ps1-adapter.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-n64-adapter.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-ps2-adapter.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-gc-adapter.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-ps3-adapter.md) — stub retained for older links; see ADR-139.
- [Retired reference](emu-config-as-code.md) — stub retained for older links; see ADR-139.
- [Retired reference](sdrl-romarr-bridge.md) — stub retained for older links; see ADR-139.

## Full index

Every file, so nothing hides. Blurbs are one line; open the file for depth.

**Architecture** (`architecture/`): [Flux dependency graph](architecture/flux-dependency-graph-mermaid.md) (system in eight nodes), [CRD layer explainer](architecture/architecture-layer-crd.md) (Boss/Manager/Workers pattern).

**CI** (`ci/`): [mise tasks vs K8s Jobs](ci/mise-tasks-vs-k8s-jobs.md) (when to use each runtime).

**Cluster architecture** (`cluster-architecture/`): [stateful/stateless split proposal](cluster-architecture/adr-001-stateful-stateless-split.md) (two-cluster future with ClusterMesh).

**Future improvements** (`future-improvements/`): [automated app environment](future-improvements/automated-app-environment.md) (per-app secret isolation proposal), [Cilium gateways](future-improvements/cilium-gateways.md) (when to enable TCP on a Gateway), [DoT notes](future-improvements/DoT-implementation.md) (encrypted DNS tradeoffs), [Kata Containers isolation](future-improvements/kata-containers-isolation.md) (VM-isolated CI jobs — deferred, with the supported-path and security-record gates), [OpenBao engine segmentation](future-improvements/openbao-engine-segmentation.md), [PKCS12/JKS note](future-improvements/pkcs12-jks-certicate-cert-manager.md) (Java keystores from cert-manager), [Flux force decision](future-improvements/01-crds.yaml.md) (decision record — ADR candidate, numbering owned by the ADR workflow, do not rewrite here).

**Infrastructure-as-code** (`infrastructure-as-code/`): [cognitive-friction Q&A](infrastructure-as-code/README.md) (structuring Tofu for readability).

**Guides root**: [AirVPN WireGuard check](airvpn-hummingbird-check.md) [Cilium policy strategy](architectural-strategy-cilium-network-policies.md) [alerts pipeline](alerts-pipeline.md) [Blocky DNS deep dive](blocky-deployment.md) [Cilium service mesh notes](cilium-service-mesh-extension.md) [Cilium options](cilium-options.md) [CloudNativePG reference](cloudnative-pg-reference.md) [mTLS connectivity table](cluster-connectivity-mTLS.md) [CNP template](controllers-CiliumNetworkPolicy-template.md) [criticality tiers](criticality-tiers.md) [Feishin desktop config](feishin-desktop-config.md) [Forgejo registry images](forgejo-container-registry-images.md) [Gateway backends hierarchy](gateway-backends-hierarchy.md) [GitHub credentials runbook](github-credentials-runbook.md) [GOST egress proxy](gost-egress-proxy-human-guide.md) [network reference + IPAM](homelab-networking.md) [secret management hub](homelab-secret-management.md) [hardware pending purchases](hardware-pending-purchases.md) [HTTPRoute notes](httproute.md) [hostPath reference](k8s-volumes.md) [identity plane second factor](identity-plane-second-factor.md) [label taxonomy](labels-taxonomy.md) [mise+tofu cheatsheet](mise-tofu-cli-cheatsheet.md) [multi-target pattern notes](multi-target-pattern-implementation.md) [Navidrome music player clients](navidrome-music-player-clients.md) [Navidrome client password Job](navidrome-client-password-gitops.md) [networking management reference](networking-management-reference.md) [node maintenance](node-maintenance.md) [observability stack](observability-stack.md) [public app hardening](public-app-hardening-standard.md) [ReferenceGrant guide](referencegrant.md) [security baseline](security-baseline.md) [storage filesystem features](storage-filesystem-native-features.md) [Supersonic desktop config](supersonic-desktop-config.md) [Tailscale usage](tailscale-usage.md) [Windows games on Linux](windows-to-linux-game-workflow.md) [Post-VPS headscale operations](post-vps-headscale-operations.md) [SSO break-glass](sso-break-glass.md) [testing and validation](testing-and-validation.md) [vault bridge decision](vault-bridge-configmap-decision.md) [Velero/Kopia done-ness verification](velero-kopia-verification.md) [VictoriaMetrics notes](victoriametrics-deployment.md) [ZeroClaw build notes](zeroclaw-deployment.md) [Vaultwarden human guide](vaultwarden-human-guide.md) (internal-only daily web-vault use; KeePassXC stays local, native clients pending) [AirVPN activation runbook](airvpn-activation-runbook.md) [Bytes source selector](bytes-source-selector.md) [spoken-library audio optimization](spoken-library-audio-optimization.md) [../conventions/audio-optimization.md](../conventions/audio-optimization.md) [Emu config as code](emu-config-as-code.md) [N64 cart adapter](sdrl-n64-adapter.md) [GameCube disc adapter](sdrl-gc-adapter.md) [PS1 disc adapter](sdrl-ps1-adapter.md) [PS2 DVD adapter](sdrl-ps2-adapter.md) [PS3 disc adapter](sdrl-ps3-adapter.md) [ROMarr config as code](romarr-config-as-code.md)
**Conventions** (`../conventions/`): [ROMarr source policy](../conventions/romarr-source-policy.md) (operator-owned enablement, class-level catalog, seccomp mandatory, FlareSolverr as a separate decision), [SDRL acquisition contract](../conventions/acquisition-sdrl.md) (source-driver layer: seven sub-functions, `Candidate`/`Artifact`, provenance recorded and not duplicated, admission by registry config, ROMarr as design reference only), [ntfy topics and auth](../conventions/ntfy-topics-and-auth.md) (topic naming, ACL/token model, rotation), [SLO policy](../conventions/slo-policy.md) (portfolio availability objective, budget policy, monthly review), [UI authentication](../conventions/ui-authentication.md) (which door protects a route, the never-protect list, the verification matrix), [identity plane coverage](../conventions/identity-plane-coverage.md) (per-hostname class + mandatory policy column, the four pieces of attaching a route, enforced by a baseline gate), [audio optimization](../conventions/audio-optimization.md) (normative for ABS audiobooks: `source-copy` default for YouTube-sourced audio, `opus40` as explicit storage fallback, presets SSOT, backup/guard/API read-back, rollback and hard prohibitions).

**Research** (`../research/`): retired evaluation notes remain as stable link targets ([one](../research/romarr-evaluation.md), [two](../research/gamarr-evaluation.md)); see ADR-139.
