# Renovate config notes (deviation appendix + how-do-I)

Date: 2026-11-01. ODD `renovate-bot-integration` review remediation
(docs/audits/RENOVATE_AUDIT_2026-11-01.md: Pack R). Answers every
`unverifiable` row the audit found except R-H6 (human verify-by-effect,
tracked separately). If a future audit asks "why is this key absent/set",
the answer lives here — not inferred, quoted.

## Why no preset (R-S1)

`renovate.json` sets no `extends` (no `config:recommended`,
`config:best-practices`). Deliberate: presets bundle dozens of defaults the
repo never reviewed (automerge flags, grouping, onboarding flows). Every key
in `renovate.json` was chosen explicitly against T3/R-G3; a preset would
reintroduce the noise the grouping policy exists to prevent. Revisit only
with a per-key diff of the preset against this file.

## Supply-chain keys (R-S2/S3/S4/S6, appendix R-G3)

| Key | Value | Why this value |
|-----|-------|----------------|
| `rangeStrategy` | `pin` | Repo doctrine is explicit pinning (ADR-015): ranges are the "ghost update" the integration exists to kill. Renovate pins any range it finds instead of updating in-range. |
| `pinDigests` | `true` | Digest pinning is the supply-chain premise: tags float, digests don't. Digest-only updates ride one grouped PR (`digests` group, never automerge — digests ship without release notes). Runtime image precedent: CronJob digest resolved by effect (`crane digest`, T2). |
| `minimumReleaseAge` | `3 days` | Quarantine against day-0 breakage with weekend coverage; short enough that security patches land within the week. Applies to all datasources (no per-datasource exception documented — add one here with reason if ever needed). Re-tune after first-month volume. |
| `prConcurrentLimit` / `prHourlyLimit` | `5` / `2` | Single-operator triage bandwidth: at most 5 open bot PRs, at most 2 new per hour — matches the "patches first, oldest-first" order (T3) without flooding the gate queue. Re-tune after first-month volume. |

Nothing here is "absent without reason": every key the audit grepped for
(`rangeStrategy`, `pinDigests`, `minimumReleaseAge`, `prConcurrentLimit`,
`prHourlyLimit`, `extends`) is now either set above or explicitly rejected
(R-S1). No further deviation appendix needed unless a new key is proposed.

## Dashboard + `rate-limited` (R-S5, R-H4)

- The Dependency Dashboard lives as a pinned issue on the Forgejo repo
  (`forgejo_admin/athanor`, opened by `renovate-bot` on first run with
  `dependencyDashboard: true`). Triage owner: the human (T5 triage section).
- A `rate-limited` dashboard entry means Renovate deferred a lookup because
  `RENOVATE_GITHUB_COM_TOKEN` is unset by design (changelogs fetch
  unauthenticated). Expected, not a defect: note it and move on. If
  rate-limiting starts blocking releases notes systematically, the fix is a
  read-only GitHub token via contract + ESO — a new T1-style exception, not
  a config tweak.

## Lockfile scanning (R-A1)

Managers in `enabledManagers` (`github-actions`, `flux`, `mise`, `terraform`)
scan their manifests automatically — a new `HelmRelease`, `uses:` pin,
`mise.toml` tool, or tofu provider is picked up without touching
`renovate.json`. The native `flux` manager (Renovate 44.199.0, the pinned
image) is what actually sees the 69 `helm-release*.yaml` and 12
`repository-oci.yaml` files: `helmv3`/`helm-values` were removed because
their default `managerFilePatterns` only match `Chart.yaml`/`values.yaml`,
which in this repo hold none of the real pins. `flux.managerFilePatterns`
must keep matching every tracked file — `tests/scripts/test-renovate-coverage.sh`
asserts that offline, plus the first-party dedup (ignorePaths). Touching `renovate.json` is only needed
for: new grouping, new ignore/exception, lane changes. Manager addition =
firewall-rule review (T3): config key → group → required checks → CNP
egress review (`apps/renovate/base/networkpolicy.yaml` must already allow
the registry the new manager talks to; registries beyond the current list
land with the manager, T2).

## Manual trigger (R-H2)

Hourly schedule is the steady state. For a human-triggered run (after
fixing a broken bot PR, or to validate config changes pre-adoption):

```sh
kubectl -n renovate create job --from=cronjob/renovate renovate-manual-<yyyymmdd>
kubectl -n renovate logs job/renovate-manual-<yyyymmdd> -f
kubectl -n renovate delete job renovate-manual-<yyyymmdd>
```

Use when: config changed and you want signal before the `:23` run; a
`RenovateStale` alert needs a same-day confirmation. Delete the manual job
after reading logs (history limits are 1/3 — don't clog them).

## Override recipe (R-H3)

To block one update without touching the pipeline (major held back, broken
upstream release) — copy the working disable-pattern already in
`renovate.json:10-15` (portfolio-site `matchPaths`, `enabled: false`):

```json
{
  "description": "Hold <dep> at <version>: <reason + link>. Revisit: <trigger>.",
  "matchPackageNames": ["<dep>"],
  "allowedVersions": "<constraint>",
  "automerge": false
}
```

Review rule: every hold carries reason + revisit trigger in its
description; a hold without a trigger is tech debt. Holds live in
`renovate.json` (Git-reviewed), never as dashboard checkboxes alone.

## CI-debug checklist (R-A2)

Bot PR red? In order: (1) read the failing gate log (L2 render vs L3 schema
vs contract job — each names a different owner); (2) read the upstream
changelog for breaking changes; (3) pin to the last green version via the
override recipe above; (4) if the gate itself is broken by the bump
(red L2/L3 on every PR), pause adoption (re-comment
`apps/kustomization.yaml`) before reverting (T5); (5) re-arm per T3 only
after green + notes.

## New-manager checklist (R-A4)

1. Add to `enabledManagers` + group in `packageRules` (T3 grouping).
2. Confirm required checks cover it (L2 render + L3 schema run on every PR;
   contract jobs if it touches a contracted payload).
3. Review CNP egress: the registry/API the manager calls must be in
   `apps/renovate/base/networkpolicy.yaml` — extend the FQDN list with
   justification, never `*`.
4. First PR watched end-to-end (triage lane per update type), then normal flow.

## Out of scope (R-G1)

Never automerge, never group: Forgejo server chart + image itself (server
upgrades are their own ODD, e.g. `forgejo-server-17` — a bot PR must never
carry them); `fluxcd/flux2/action@main` floating ref (T5 exception — pin or
exclude explicitly, no silent float); anything under
`apps/portfolio-site/base/**` (Flux image-automation owns it, T7 dedup).

## Limitations (R-G2)

Covered ecosystems: the 5 enabled managers. Out: npm/pip/go-direct
(no first-party app code in repo per ADR-074 — nothing to update);
Terraform Cloud workspaces; Forgejo itself (see out-of-scope). Revisit
trigger: a new pin surface appears in the repo (new manager = new lane +
CNP review, R-A4).

## Known failures (R-G4)

None recorded pre-adoption (nothing has run yet). Populate on first
incident: date, failing update, gate log link, fix (revert/pin/disable),
follow-up. Owner: whoever triages the incident (human until adoption,
then per T6 skill).
