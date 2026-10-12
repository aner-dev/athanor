# ADR-074: Monorepo `src/` Lane for First-Party Apps

- **Status:** Proposed
- **Date:** 2026-10-12
- **Deciders:** Aner
- **Technical Domain:** GitOps / Platform Conventions
- **Amends:** AGENTS.md `no application code` rule (exception lane, not deletion)

## Context

This repo is a declarative GitOps monorepo (Flux, 5 layers) whose `no
application code` rule fit its history: every workload ships a third-party
chart, so there was nothing to compile and nowhere for source to live. That
identity is changing: the operator is becoming a dev-team-of-one (first
case: `voice-notes`, a thin FastAPI + embedded faster-whisper ingest for
phone voice notes into the `.md` vault). Without a governed home, first-party
code lands as folklore — or the rule gets deleted outright and every future
script dumps into the IaC tree.

Flux documents this exact shape as "repo per app" (`src` + `deploy` in one
repository, fluxcd.io/flux/guides/repository-structure); its best-practices
checklist covers monorepos that mix code and manifests. Verified 2026-10-12:
no Flux Kustomization in this repo references anything outside `./apps` and
`./infrastructure/...`, so a top-level `src/` is invisible to reconciliation
by construction.

Full rationale lives in `docs/guides/src-lane-monorepo-draft.md` (D1–D10,
to be chunked/retired after this ADR lands).

## Decision Drivers

- One clone, one flow: app and deploy evolve together, as today for charts.
- Flux must never see `src/` (no Kustomization path overlap, verifiable).
- CI per app must not trigger IaC validation and vice versa (path filters).
- Reuse existing substrate: Forgejo + runner, digest pinning (ADR-015),
  overlay contract (ADR-072).

## Decision

1. Adopt top-level `src/<app>/` as the sole home for first-party code.
   `src/` layout per app: nested `AGENTS.md`, `Dockerfile`, sources, tests,
   operator `README.md`.
2. `src/AGENTS.md` is normative for the lane: path-filtered CI per app
   (lint→test→build→push OCI); per-app exit contract (digest-pinned image +
   operator README + declared resources per `hardware-limits.md`); single OCI
   registry (Forgejo first); no secrets in code.
3. Record, without implementing now: **5-layer topology stays** (merge saves
   no churn — same bytes rebuilt, coarser failures; rename cost touches the
   CCNP baseline + `check-namespaces.sh` + label docs; contradicts Accepted
   ADR-067); **ArtifactGenerator is phase 2** (CRDs live in-cluster,
   `source-watcher` installed, `flux-instance.yaml` untouched; rollout one
   layer at a time after layer-05 is green); **OCI lane is for images/charts
   mirroring only, never own manifests** (manifests already sync from internal
   Forgejo git + Codeberg fallback — OCI would move them from one internal
   cabinet to another; orphan `*-oci.yaml` sources go to separate cleanup).
4. Rewrite the AGENTS.md rule as default-with-exception: *no application code
   outside `src/`; inside `src/`, each app follows the lane contract.*

## Consequences

### Positive

- First-party projects (starting with `voice-notes`) have a governed path
  from code to digest-pinned deploy without polyrepo overhead.
- Flux churn is unaffected (`src/` commits touch no artifact); future
  ArtifactGenerator work has a clean topology to split.
- Review stays scoped: app PRs (code + tests) separate from IaC PRs.

### Negative / Trade-offs

- One more lane to govern; scope creep ends in `src/` without the exit
  contract enforced in review.
- CI minutes run on the single node (runner capacity 2 — builds serialize).
- Pre-existing ADR number collisions (072×2, 073×2) untouched by this ADR;
  recorded as numbering debt, not fixed here.

## Related ADRs

- ADR-001 (repository structure), ADR-010 (Flux layers), ADR-014 (tofu/GitOps split), ADR-015 (version pinning), ADR-040/041 (network policy), ADR-045 (label SSOT), ADR-053/055 (ADR lifecycle/governance), ADR-067 (core vs extended — constrain any future merge), ADR-072 (overlay contract).

## References

- Flux repository structure guide (monorepo + repo-per-app): https://fluxcd.io/flux/guides/repository-structure/
- Flux GitOps best practices (ArtifactGenerator split): https://github.com/fluxcd/agent-skills/blob/main/skills/gitops-repo-audit/references/best-practices.md
- Session draft (to chunk/retire): `docs/guides/src-lane-monorepo-draft.md`
- ODD track: `odd/tasks/src-lane-monorepo.md`
