# CI pipeline — interview explanation

Target: DevOps / SRE / Platform Engineer conversations. One topic, spoken form.
Last revised 2026-11-30. Keep this honest against the repo: the CI described is
the homelab's Forgejo pipeline; the provider-agnostic design is the target,
labelled as such.

## The 45-second version

> "My homelab CI is a four-layer pipeline with an explicit separation of
> authority. L0 is an executable contract: shell and Python checks plus
> vendored JSON schemas, independent of any forge provider. L1 is quality
> signal — render, schema conformance, ADR and doc links — running as a ratchet:
> zero **new** failures against a recorded baseline, not absolute green, because
> the repo carries historical debt. L2 is GitOps authority: ancestry and
> tree-drift against the base branch, branch naming, cluster-target checks.
> L3 — merge and deploy — is outside CI: a fresh-session review, a human token,
> then Flux reconciles. The checks are repo scripts, so the provider is
> swappable. What is coupled today is only three things: a vendored checkout
> action, the base-ref resolution, and the runner image with its toolchain.
> All three are parameters, not architecture."

## The layers (what each one guarantees)

| Layer | Guarantee | Mechanism | Tool names (second, never first) |
| ----- | --------- | --------- | -------------------------------- |
| L0 Contract | A check is defined once, with its tier and inputs | repo scripts + vendored schemas | `scripts/validate-*.sh`, `scripts/check-*.sh`, `schemas/` |
| L0.5 Manifest (target) | Adding a check cannot silently diverge between providers | one registry drives thin workflows | `ci-manifest.yaml` (planned, ADR-162) |
| L1 Signal | A change does not introduce new structural defects | render + kubeconform + kubelinter + flux-schema + doc-link/ADR checks, zero-NEW vs baseline | `validate-kustomize.sh`, `validate-kubeconform.sh`, `check-adr.sh`, `check-doc-links.sh` |
| L2 Authority | The change descends from the real base and drops nothing | ancestry + tree-drift + branch-name + cluster-target | `check-base-integrity.sh --base <ref>` |
| L3 Delivery | A human-approved, reviewed change reaches the cluster | fresh-session review, merge token, Flux | `gt pr merge`, Flux Kustomization |

## Properties to say out loud

- **Syntactic validity ≠ safe pattern.** A manifest can be schema-perfect and
  still encode a privileged container or a missing namespace-scoped selector.
  That is why L1 has two distinct families: conformance (kubeconform, flux
  schema) and policy (kube-linter, media/Cilium/rule-contract checks).
- **Ratchet, not perfection.** Baseline-relative gating is what lets a repo with
  years of history keep strict gates: the baseline records known findings, the
  gate blocks only `NEW`. A stale baseline also fails — so a moving base cannot
  hide debt silently.
- **Signal never authorizes delivery.** `continue-on-error` jobs are
  informational; a green signal run does not mean mergeable. Say this when
  asked "why do some checks fail but the PR merges?"
- **No CI job touches the cluster.** No kubeconfig, no `flux diff` in any job.
  Live verification is post-merge, single-writer. That boundary is deliberate.
- **"Provider-agnostic" has a precise meaning here.** It is identical contract
  and identical check definitions, adaptive execution — NOT byte-identical jobs
  everywhere. Cluster-bound checks (kubeconfig + internal CA + OpenBao) cannot
  run on a public runner without exporting secrets, which is the one thing the
  history-cutover work exists to prevent. They run on the local authority
  runner and their verdict is posted to the mirror PR as an external check
  keyed by commit SHA, so a reviewer sees the same check names in all three
  providers. The boundary is a security decision, not a CI limitation.
- **Path-scoped checks.** Some jobs fire only when their guard paths change;
  the nightly schedule keeps them from rotting on a quiet tree. That is
  cost-discipline, not laziness.

## Why it is not provider-agnostic *yet* (precise answer)

Three dependencies, all replaceable:

1. `uses: forgejo_admin/athanor/.forgejo/actions/checkout@main` — a vendored
   checkout action pinned by repo path. Any provider can use its own checkout,
   or a plain `git clone && git checkout $SHA`; the scripts only need a tree.
2. Base-ref resolution reads `github.base_ref` and checks `origin/forgejo/main`.
   `check-base-integrity.sh` already accepts `--base <ref>`; the workflow must
   pass the provider's base ref instead of a hardcoded name.
3. `runs-on: debian-slim` with `mise` + gate tools baked into the runner image,
   plus `ATHANOR_CI_GATE=1` so `mise.toml` never reads workstation key material.
   This is reproducible as a container image on GitHub, Codeberg or CircleCI.

Everything else — schemas, checks, policies, even the anti-rot census — is
plain files in the repo. So the migration is parameterization plus thin
per-provider workflows, not a rewrite.

## Target design (say "target", not "we do")

- **Public signal CI** (GitHub / Codeberg, free on public FOSS repos): L0 + L1.
  No secrets, no cluster, no credentials beyond checkout. Visible badge for a
  hiring manager.
- **Authority CI** (self-hosted Forgejo runners): L2 only. Needs the internal
  CA, OpenBao-backed tokens and the real base ref. This is why moving *all* CI
  to a public provider would not help — those gates cannot run there.
- **One manifest, three renderers.** `ci-manifest.yaml` lists check id, script,
  tier, trigger paths and needs-cluster flag. Each provider workflow is a thin
  loop over that manifest. Adding a check happens once.

## If they ask "which provider would you pick?"

Avoid naming one without the axis: "For L1 signal, GitHub Actions is the
lowest-friction because the public repo already lives there and reviewers see
the badge; Codeberg runs the same contract for the FOSS mirror. CircleCI offers
more free minutes, but our jobs measure in seconds, so paying in vendor-specific
YAML for unused minutes is a bad trade. I would re-evaluate only if job duration
grows — the contract makes that a one-file change."

## Honest gaps (say them before they ask)

- The check manifest does not exist yet (ADR-162 is Proposed; T11-T14 pending).
- Today L1 and L2 share one 1070-line workflow with mixed tiers.
- `ATHANOR_CI_GATE` depends on a runner image built in-repo; portability means
  publishing that image, not just copying YAML.
- Gitleaks full-history has operator-only follow-ups; public visibility waits
  for the history cutover (ADR-133), not for CI.

## Revision prompts

After each interview, append to `INDEX.md`: which of these sentences landed,
what the interviewer challenged, and the sharper wording you wished you had.
That log is the progressive-rationale loop — better than re-reading this file.
