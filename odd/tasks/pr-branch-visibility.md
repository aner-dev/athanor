# docs/pr-branch-visibility

Objective: make branch visible in Forgejo PR list despite upstream removal of source branch (#5009/#6522).

## Specs

- S1: User verbatim: "Solo veo 'opened by forgejo_admin', lo que no sirve de casi nada." + "me gustaria ver el nombre de la rama en el PR"
- S2: User verbatim: "podemos cambiar el PULL_REQUEST_TEMPLATE.md o alguna otra .md file para cambiar el standard de PR creation por los agentes para incluir este refining?"
- S3: User verbatim: "si, implementalo de la forma mas optima posible" + "añadi una linea al AGENTS.md para integrar este behavior en el lane del PR refactor" + "te autorizo y ordeno a que intentes por API"
- S4: Constraint: PR title is merge subject (--no-ff), must stay Conventional Commits `^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9\._-]+\))?!?: .+`; suffix `[<type>/<slug>]` allowed via trailing `.+`, gate-safe (no title job in pr-gate.yaml).

## Tasks

- [x] T1 (S1,S2,S4, route:inline): pr-standard.md + forgejo-pr-body.md — mandate `Title: <type>(<scope>): <subject> [<type>/<slug>]`, commit: 59a19f3e
- [x] T2 (S2,S4, route:inline): gt-pr-workflow SKILL.md — update `pr create --title` example + verification note, commit: 59a19f3e
- [x] T3 (S3, route:inline): AGENTS.md — one-line pointer in PR lane (remotes-canonical bullet), commit: 59a19f3e
- [x] T4 (S3, route:inline): upstream Codeberg issue attempt — GET /repos/forgejo/forgejo 200 OK; POST /issues without token 401 `token is required`; no host-plane Codeberg token exists (gt=Forgejo-only, gh=github.com-only, mise codeberg token commented out), so no authenticated POST attempted — manual command below, commit: (this update)

TDD: off (docs-only, no runner). Checks: branch-name GATE + base-integrity (machine-verified); L1-L4 n/a (docs-only, no manifests).

## Log

- L1 verbatim original: "Esa es forgejo UI, pero al trabajr en paralelo en multipels worktrees, me gustaria ver el nombre de la rama en el PR, lo que NO puedo ver ahora. Solo veo 'opened by forgejo_admin', lo que no sirve de casi nada. Se puede cambiar eso through config? O deberiamos abrir issue en forgejo?"
- L2 decision: suffix `[<type>/<slug>]` in title (not body/template) because list shows title only; template/body invisible in list. Tracker commit d28b3a2c; standards commit 59a19f3e. Upstream: Codeberg GET 200, POST-noauth 401, no host PAT — manual create required.
- L3 2026-11-13 pending-ops: created `docs/codeberg-pending-operations.md` (P1 PAT `codeberg-issue-filer` pending, P2 upstream POST pending-policy per Codeberg 2026-07 AI-repo motions; `tea` retired → `gt`).
