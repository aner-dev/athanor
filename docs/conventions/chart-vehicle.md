# Chart Vehicle Convention (HARD CONSTRAINT)

Status: doctrine. Decided: ADR-113. Audience: any agent or human onboarding a workload.

## Rule

1. Vendor ships a chart → native path (`helmrelease-baseline` envelope + `values:` from `helm show values` at the pin, ADR-065).
2. NO native chart → bjw-s app-template path (shared OCI `app-template`, single digest pin at `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml`; `values:` via `app-template-workload`).
3. Raw manifests (no HelmRelease) ONLY for the CronJob/static-route class (e.g. `renovate`, `ddns-updater` CronJobs, `quartz-website` route-only) with the reason recorded in the app README. Anything else raw is a defect.

Vendor chart wins when it exists. Identity for every app-template workload follows ADR-085 (`extraSelectorLabels` on >=5.3.0, `global.nameOverride` on 3.7.3); CNP is NEVER rendered from values (`app-template-values-subset.md` NEVER `networkpolicies` — standalone `networking/cnp.yaml` per `design-cilium-policy`/ADR-081).

4. **Render is not runtime for a startup CLI.** A chart that runs a command in an `initContainer` (Forgejo's `gitea admin auth add-oauth`, and the same class as any bootstrap script) is validated by **executing** that command with the pinned image: a throwaway container when it is self-contained, the k3d lane when the flow touches DNS, TLS, egress or policy. `helm template` only proves the flag was emitted, never that the binary accepts it — and a rejected flag there is an outage, not a warning. Precedent and the two measured traps (case-sensitive provider name surfacing as a bogus "auth source is not activated"; `--use-custom-urls` ignored for OpenID Connect): `docs/til/2026-11-13-init-cli-render-vs-runtime.md`.

## Decision order (workload-decision-review)

Chart vehicle is decided BEFORE storage/CNP/secret shapes: it fixes who owns `values:` and which skill authors them (`helmrelease-baseline` envelope always; `app-template-workload` values only on path 2).
