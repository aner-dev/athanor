# fix/decloud-adoption — registrar radicale+tiles en el floor de apps

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-adoption — branch fix/decloud-adoption off forgejo/main

## Specs

S1 — Post-merge testing de PR #620: `kubectl get helmrelease -n radicale/tiles` = No resources found. Causa: `apps/kustomization.yaml` nunca listó `./radicale/production/` ni `./tiles/production/`. Sin línea no hay reconcile.
S2 — Parent track: `odd/tasks/decloud-geo-cal.md` (merged #620). Este lane es el slice de adopción.

## Tasks

- T1 [x] Lane + 2 líneas en apps/kustomization.yaml
- T2 [ ] Gates locales + push + PR
- T3 [ ] Post-merge testing real tras merge (flux layer-05-apps, helmreleases Ready, pods, rutas 302)

## Log

L1 — 2026-11-18: post-merge #620 detecta adopción faltante. Slice mínimo, 2 líneas + tracker.
