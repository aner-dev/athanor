Status: Active
Lane: docs/post-headscale-vpn-setup
Base: forgejo/main

## Specs

S1. "creá una 'post-headscale VPN setup.md' nota, con esta operation, ya que tengo varias decoupled de otros worktrees que comparten las mismas caracteristicas, y hace todo de una: crea el worktree, la docs/.md file, pushea y mergeá el PR y limpiá."
S2. "¿Qué hora para la mobile integration? Es post Head Scale VPN Setup.?"

## Tasks

T1 [x] S1-S2 — Write `docs/guides/post-headscale-vpn-setup.md` as the operational contract that composes the decoupled Headscale/DNS/route/TLS lanes into a phone-to-app access path; include Miniflux/Capy Reader as the worked example; route: parent inline; commit: this slice.
T2 [x] S1-S2 — Add guide/research index links, run local gates, push and open PR; route: parent inline; commit: this slice.
T3 [ ] S1-S2 — CI, merge, post-merge proof and lane cleanup under the user's explicit `mergeá`/`limpiá` authorization in the request; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "creá una 'post-headscale VPN setup.md' nota, con esta operation, ya que tengo varias decoupled de otros worktrees que comparten las mismas caracteristicas, y hace todo de una: crea el worktree, la docs/.md file, pushea y mergeá el PR y limpiá."
L2 (prior user question, verbatim): "¿Qué hora para la mobile integration? Es post Head Scale VPN Setup.?"
L3 (scope): docs-only operational note. It does not enroll devices, change DNS, edit CNP/routes/Helm values, expose Miniflux publicly, mint credentials, install apps or migrate servers. It composes already-decided facts from ADR-137/138, ADR-141, `docs/research/rss-alternatives.md`, Headscale/Blocky/Tailscale skills and the current Miniflux route.
L4 (decision): mobile integration is post Headscale VPN setup, but more precisely post the composed path `control plane → enrollment → DNS → subnet route/TLS → app OIDC/BASE_URL`. The note keeps those phases separate so decoupled worktrees can land independently without claiming end-to-end mobile access prematurely.

L5 (T1 evidence): published `docs/guides/post-headscale-vpn-setup.md` with the composition matrix, current-state table, Option A/B access paths, end-to-end verification checklist, Miniflux worked example, explicit non-decisions and a next-step lane boundary. Added a guide index row and a cross-link from `docs/research/rss-alternatives.md`.

L6 (pre-PR gates): `git diff --check` PASS; the new guide had no dead-link or typo findings; `scripts/check-base-integrity.sh --base forgejo/main --all` PASS with ancestry and tree-drift green. The repo-wide doc-link checker keeps its pre-existing baseline-0 findings as SIGNAL and was not edited here.
