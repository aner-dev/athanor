# ADR-162: Provider-Agnostic CI — One Contract, Signal Anywhere, Authority Local

## Status

**Proposed**

- **Date:** 2026-11-30
- **Deciders:** Aner
- **Technical Domain:** CI / Delivery

## Context

`pr-gate.yaml` is a 1070-line Forgejo Actions workflow with 19 jobs. Measured
2026-11-30: roughly ten jobs carry `continue-on-error: true` (SIGNAL), the rest
are GATE; the workflow already separates signal from authority *within one
provider* but has no provider-independent definition of a check. The repository
is also mirrored to GitHub and Codeberg; both are currently read-only backups.
A Forgejo outage (2026-11-30, SSH down + Flux GitRepository `False` 51d) blocked
all PR/merge work while the mirrors were healthy but unusable for gates.

Analysis of the coupling found exactly three provider-specific dependencies:

1. `uses: forgejo_admin/athanor/.forgejo/actions/checkout@main` — vendored
   checkout action addressed by repo path (every job repeats it).
2. Base-ref resolution: `BASE_REF="${{ github.base_ref }}"` then
   `origin/$BASE_REF`, plus the literal `forgejo/main` convention baked into
   `check-base-integrity.sh` invocations and branch protection.
3. Runner contract: `runs-on: debian-slim` with mise + gate tools baked into
   `apps/forgejo-runner/Containerfile`, and `ATHANOR_CI_GATE=1` so `mise.toml`
   never reads workstation key material in the job shell.

Everything else — kubeconform with vendored schemas, kubelinter, flux schema,
doc/ADR/coverage checks, the anti-rot census — is repo-resident bash/Python and
is already portable. Provider choice was being conflated with check definition.

## Decision

1. Introduce **L0.5 — check manifest**: a single repo file (`ci-manifest.yaml`)
   declaring each check's id, script, tier (`GATE` / `SIGNAL`), trigger paths,
   cluster/credential requirement and baseline policy. This is a registry, not
   a runner: it contains no code, starts no process, and adds no fifth execution
   layer. It exists for one reason — today the definition of each check is
   duplicated inside a 1070-line provider-specific workflow; with three
   providers that becomes three copies that drift. The manifest is the single
   source each workflow reads. Concretely, each entry looks like:

   ```yaml
   checks:
     - id: schema-render
       script: scripts/validate-kustomize.sh
       tier: GATE
       trigger: ["apps/**", "infrastructure/**"]
       needs_cluster: false
     - id: base-integrity
       script: scripts/check-base-integrity.sh --base <base-ref>
       tier: GATE
       trigger: ["**"]
       needs_cluster: false          # needs the true base REF, not a cluster
       base_ref_required: true       # provider must pass its real base ref
     - id: cluster-target
       script: scripts/check-cluster-target.sh
       tier: SIGNAL
       trigger: ["clusters/**"]
       needs_cluster: true           # kubeconfig + internal CA + OpenBao
   ```

   Adding or changing a check happens once, in this file. Each provider
   workflow is a thin renderer that filters the manifest by `trigger`,
   `needs_cluster` and tier. No runtime behavior changes in this ADR.
2. Keep four execution layers: **L0** executable contract (scripts + schemas),
   **L1** quality signal, **L2** GitOps authority (ancestry/tree-drift,
   branch-name, cluster-target), **L3** delivery outside CI (fresh review,
   human merge token, Flux). Do not add a fifth execution layer.
3. **"Provider-agnostic" is defined here as: identical contract, identical
   check definitions, adaptive execution.** It is NOT defined as "the same
   jobs execute byte-for-byte on every provider" — that definition would
   require exporting the cluster kubeconfig, the age key and the OpenBao token
   to a public runner, which is exactly the exposure ADR-133 exists to prevent.
   No check is deleted or weakened on a public provider: every check has one
   definition in the manifest, and its result is visible in every provider's PR
   through the external-check reporting described in decision 5a.
4. **Execution placement follows capability, not preference:**

   | Check class | Example | GitHub / Codeberg | Forgejo local |
   | ----------- | ------- | ----------------- | ------------- |
   | Pure repo checks | kubeconform, kustomize, ADR, doc-links, render | runs natively (free on public FOSS repo) | runs natively |
   | Base-ref authority | `check-base-integrity --base <ref>` | runs with the **provided base ref**; on mirrors this is `origin/main`, a provable ancestor chain of the mirror, not the Forgejo SHA | runs with the canonical `forgejo/main` ref |
   | Cluster-bound | `cluster-target`, SOPS decrypt, PKI checks | cannot run: no kubeconfig, CA or OpenBao; reported as an **external check** whose verdict is produced locally | runs natively with the real credentials |

   The two cluster-bound checks are not "skipped because GitHub": they are
   reported on the mirror PR as external checks signed by the local runner,
   so the reviewer sees the same check names on all three providers. What a
   public provider cannot do is *hold the credentials* — that is a security
   boundary, not a CI design limitation. Asking for "100% of layers executing
   identically everywhere" would mean copying secrets to a public runner;
   this ADR rejects that interpretation explicitly.
5a. **External check reporting:** the local authority runner publishes its
   verdict for cluster-bound checks to the mirror provider's commit-status API
   using a least-privilege token, keyed by commit SHA. The check name, tier and
   verdict in the mirror PR match the authoritative local run. Contract
   identical, evidence identical, execution location different by necessity.
5. **Signal CI runs anywhere** (GitHub Actions and Codeberg Forgejo Actions on
   the public FOSS repo, free): L0 + L1 only, no secrets, no kubeconfig. Green
   signal never authorizes delivery. A visible badge is a portfolio artifact.
6. **Authority CI stays local** on Forgejo self-hosted runners: L2 needs the
   internal CA, OpenBao-backed tokens and the true base ref. Moving L2 to a
   public provider would not grant it those assets.
7. Parameterize the three couplings: checkout becomes `actions/checkout@sha`
   (GitHub), native checkout (Codeberg) or plain clone; base ref becomes a
   manifest/workflow input passed to `check-base-integrity.sh --base <ref>`;
   runner toolchain becomes a published OCI image used by all providers with
   `ATHANOR_CI_GATE=1` fixed in env.
8. CircleCI is **deferred**: its larger free-minute allowance has no value while
   jobs measure in seconds and the workflow uses provider syntax. Re-evaluate
   only on measured job-duration growth, through the manifest (one-file
   change). GitLab/Bitbucket/SourceHut follow the same rule.
9. Keep the ratchet: GATE = zero NEW failures against a recorded baseline;
   stale baseline entries fail too. SIGNAL = `continue-on-error`, never a gate.
   Path-scoped jobs and the nightly anti-rot schedule are preserved.

## Consequences

### Positive

- A Forgejo outage no longer stops L1: signal keeps running on public mirrors.
- Adding a check happens once in the manifest; no workflow drift between providers.
- Clear audit boundary for interviews and reviewers: signal ≠ authority.
- Base-ref parameterization also unblocks replay/PR work from mirror branches.

### Negative / Trade-offs

- Three thin provider workflows replace one file; total YAML may grow before
  it shrinks. The manifest is the compensation.
- Publishing the runner image is new plumbing (registry already exists).
- Tier classification of 19 existing jobs is manual and must be evidence-based
  (each `continue-on-error` and promotion comment is a signal).
- Public CI exposes build logs of the public repo; secret-free by construction.

## Related ADRs

- **Related:** [ADR-133](133-commit-history-cutover.md) — publication waits for history cutover; this ADR designs CI for the post-cutover tree.
- **Related:** [ADR-161](161-weather-proxy-nginx-bff.md) — first workload whose gates were run locally during the Forgejo outage.
- **Related:** [ADR-113](113-chart-vehicle-default.md) — chart/OCI conventions for publishing the runner image.
