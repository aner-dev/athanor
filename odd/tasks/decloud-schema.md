# fix/decloud-schema — persistence a nivel values

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-schema — branch fix/decloud-schema off forgejo/main

## Specs

S1 — Post-merge #621: Helm install failed `at '/controllers/tiles/persistence': false schema` (y radicale igual). app-template 5.3.0 quiere `values.persistence` top-level (moldes atuin/headplane), no bajo controllers. CI no lo agarra: kubeconform valida CRDs, no values del chart.
S2 — Parent tracks: `odd/tasks/decloud-geo-cal.md`, `odd/tasks/decloud-adoption.md`.

## Tasks

- T1 [x] Mover persistence a top-level en radicale + tiles
- T2 [ ] helm template verify (best effort) + gates + push + PR
- T3 [ ] Post-merge testing real tras merge

## Log

L1 — 2026-11-18: lección — correr `helm template` contra el chart real antes de mergear app-template nuevo; el subset guard no valida schema.
