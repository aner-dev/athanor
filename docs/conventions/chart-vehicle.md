# Chart Vehicle Convention (HARD CONSTRAINT)

Status: doctrine. Decided: ADR-113. Audience: any agent or human onboarding a workload.

## Rule

1. Vendor ships a chart → native path (`helmrelease-baseline` envelope + `values:` from `helm show values` at the pin, ADR-065).
2. NO native chart → bjw-s app-template path (shared OCI `app-template`, single digest pin at `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml`; `values:` via `app-template-workload`).
3. Raw manifests (no HelmRelease) ONLY for the CronJob/static-route class (e.g. `renovate`, `ddns-updater` CronJobs, `quartz-website` route-only) with the reason recorded in the app README. Anything else raw is a defect.

Vendor chart wins when it exists. Identity for every app-template workload follows ADR-085 (`extraSelectorLabels` on >=5.3.0, `global.nameOverride` on 3.7.3); CNP is NEVER rendered from values (`app-template-values-subset.md` NEVER `networkpolicies` — a standalone CNP file per workload per `design-cilium-policy`/ADR-081).

4. **Render is not runtime for a startup CLI — and a startup step that needs the network is not proven until a pod connects.** A chart that runs a command in an `initContainer` (Forgejo's `gitea admin auth add-oauth`, and the same class as any bootstrap script) is validated by **executing** that command with the pinned image: a throwaway container when it is self-contained, the k3d lane when the flow touches DNS, TLS, egress or policy. `helm template` only proves the flag was emitted, never that the binary accepts it — and a rejected flag there is an outage, not a warning.

   **The network dependency is the same rule, one layer down.** When the startup step reaches outward (OIDC discovery, token exchange, a bootstrap API through the internal Gateway), the proof is an **end-to-end connection from a pod carrying that workload's `CiliumNetworkPolicy` `endpointSelector` labels**, run before merge — the labels are the policy, so an unlabelled probe reports a false negative. `helm template`, `kustomize build` and a k3d `cilium-dbg preflight validate-cnp` are form checks: k3d installs no Cilium Gateway, so a pod→Gateway datapath cannot be closed there at all. A blocked dial is not a flag bug, and no render or syntax check can see it.

   Precedents: `docs/til/2026-11-13-init-cli-render-vs-runtime.md` (the two measured CLI traps: case-sensitive provider name surfacing as a bogus "auth source is not activated"; `--use-custom-urls` ignored for OpenID Connect) and `docs/til/2026-11-13-no-pod-route-to-internal-gateway.md` (second outage: DNS, CA and flags all verified good, only the TCP path to the internal Gateway VIP on :443 was closed — with `toEntities: [world]` allowed on that port).

## Decision order (workload-decision-review)

Chart vehicle is decided BEFORE storage/CNP/secret shapes: it fixes who owns `values:` and which skill authors them (`helmrelease-baseline` envelope always; `app-template-workload` values only on path 2).
