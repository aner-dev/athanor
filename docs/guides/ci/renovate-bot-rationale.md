# Dependency bot rationale: why Renovate for this homelab

Date: 2026-10-14. Status: decision record (not an ADR). Scope: read-only research, no installation.

## Context

- Canonical remote is `forgejo` (`forgejo.athanor.local`); `github` and `origin` (codeberg) are mirrors/backups. Feature work and PRs target forgejo only.
- CI lives in `.forgejo/workflows/` (`pr-gate.yaml`: L2 kustomize render + L3 kubeconform gates; `openbao-ci.yaml`: version-bump guardrail). No `.github/workflows`.
- `renovate.json` exists but is 0 bytes (unconfigured).
- Pin surfaces: 26 `kind: HelmRelease` files, OCI tags (e.g. cilium `1.20.2`), Helm chart versions (e.g. longhorn `1.12.0`), container image tags (e.g. forgejo-runner `13.2.0`), 30+ pinned tools in `mise.toml`/`mise.lock`, tofu `required_providers`, Forgejo Actions pins (`actions/checkout@v4`, `fluxcd/flux2/action@main`).

## Alternatives considered

### 1. Renovate — RECOMMENDED (self-hosted, `platform=forgejo`)

- Officially supports Forgejo via `platform=forgejo` with a dedicated PAT (scopes: `repo` Read+Write, `user` Read, `issue` Read+Write, `organization` Read). Gitea platform docs explicitly redirect Forgejo users to the Forgejo platform.
- Runs everywhere via npm CLI or Docker images; hourly schedule recommended. Forgejo Actions `on.schedule` with cron exists for the runner side.
- Autodiscover ignores repositories that are mirrors or where push/PR permissions are missing — this protects the github portfolio mirror from noise.
- Covers ~90 managers, matching this repo: helm, docker, mise, terraform/tofu, github-actions.
- Tradeoffs: self-hosting burden (infra, global config, hourly runs, keeping Renovate itself updated); AGPL-3.0 for the core (irrelevant when consumed as a self-run tool); needs a `RENOVATE_GITHUB_COM_TOKEN` for changelogs/rate limits even when the platform is Forgejo.
- Sources (checked 2026-10-14): `docs.renovatebot.com/modules/platform/forgejo/`, `docs.renovatebot.com/modules/platform/gitea/`, `docs.renovatebot.com/getting-started/running/`, `docs.renovatebot.com/bot-comparison/`.

### 2. Dependabot — REJECTED for canonical, optional for github mirror only

- Officially supported platforms: GitHub and Azure DevOps only (Renovate bot-comparison table, primary source).
- Self-hosting on other platforms is explicitly unofficial: `dependabot-core` supports opening PRs against GitHub/Enterprise, Azure, GitLab, BitBucket, CodeCommit as a library base, while `dependabot-script` starters are community-maintained and flagged broken since March 2023.
- Consequence for this repo: Dependabot cannot serve the forgejo-canonical workflow. It could only automate the github mirror, which is portfolio, not source of truth — low value, possible confusion.
- Sources (checked 2026-10-14): `docs.renovatebot.com/bot-comparison/` (table + self-hosting section).

### 3. buddy-bot — REJECTED as unverified

- Claim (via DeepSeek, unverified): lighter modern alternative with TypeScript-based config and automatic migration from Renovate/Dependabot.
- Verification attempt 2026-10-14: web search returned no results; no repo URL, no docs URL, no verifiable Forgejo support statement found from primary sources.
- Decision: do not adopt without a repo URL plus docs showing Forgejo support, manager coverage, and maintenance pulse. Hype without evidence is not a dependency strategy.

## Decision

Use self-hosted Renovate against Forgejo when dependency automation is wanted. Keep Dependabot out of the canonical path. Keep buddy-bot out until it provides verifiable primary sources.

## Minimal pilot (proposed, not implemented)

1. Fill `renovate.json` with `platform=forgejo`, narrow `repositories` allowlist, and 2–3 managers first: `github-actions` (`actions/*` pins) + `helmv3` (one chart, e.g. longhorn) + one OCI/image tag.
2. Run on schedule via container/VM with `RENOVATE_TOKEN` (forgejo PAT) plus `RENOVATE_GITHUB_COM_TOKEN` for changelogs.
3. Observe PR volume against the existing L2/L3 gates before expanding to `mise` and tofu managers.

## Risks

- PR noise if autodiscover or grouping is left at defaults — mitigate with repository allowlist and grouped updates.
- Self-hosted runner maintenance — mitigate by pinning the Renovate image and scheduling hourly.
- `fluxcd/flux2/action@main` is a floating ref — pilot should pin or exclude it explicitly.

## Repro

- `cat renovate.json; echo bytes:$(wc -c < renovate.json)` → 0 bytes.
- `rg -l "kind: HelmRelease" apps/ infrastructure/ clusters/ | wc -l` → 26.
- `rg --no-heading "uses:" .forgejo/workflows/` → `actions/checkout@v4` dominant.
