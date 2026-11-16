# ODD: homelab-dashboard — Homepage Fase 1, arr-dashboard diferido

Homepage panel único ahora. arr-dashboard Fase 2 solo con trigger. SparkBox descartado.
Branch: `feat/homelab-dashboard`. Research: `docs/research/homelab-dashboard.md`.

## Specs

- S1: Homepage Fase 1 ahora, arr-dashboard DEFER con trigger, SparkBox descartado (appliance `curl|bash`, no chart declarativo).
- S2: "la 'arr operation' voy a manejarla main through CLI y gentle-shell agentic harness commands."
- S3: Resource sizing por `docs/conventions/hardware-limits.md` + `kubectl top` real: Homepage 50m/128Mi req, 500m/512Mi lim, 0 PVC. arr-dashboard SQLite 250m/512Mi req, 1500m/1536Mi lim, 1Gi PVC.
- S4: Operador nuevo en *arr — visual día 0 = UIs nativas (Sonarr/Radarr/Prowlarr/qui) + Homepage mapa, no meta-dashboard.
- S5: "sparkbox. https://github.com/Kha-kis/arr-dashboard esos 2 los analizaste?" — arr-dashboard v2.24.1 analizado 2x, SparkBox = TomSparkBox appliance descartado.
- S6: "si, ejecutalo de punta a punta todos los steps, no solo el helmrelrease" — end-to-end: ns, helm, config, networking, authelia grant, cnp, validación L1-L4 + k3d, commits.

## Tasks

- [x] T1 (S1,S5): relevar patrón app-template + lanes — scout + lecturas navidrome/qui/linkding — no commit
- [x] T2 (S1): research doc + INDEX — `docs/research/homelab-dashboard.md` — uncommitted
- [x] T3 (S1,S6): andamiar `apps/dashboard/homepage/` (ns dashboard, helm-release app-template 5.3.0, config ConfigMap services/settings/bookmarks/widgets/kubernetes) — builds OK x3
- [x] T4 (S6): wirear route-http internal + forward-auth + reference-grant + CNP + Authelia grant dashboard + `apps/kustomization.yaml` — base-integrity PASS
- [x] T5 (S6): validar L1-L4 estático — `testing:contract` INCOMPLETE (2 PASS/5 SKIP sin cluster, fail-closed) — k3d lane pendiente post-commit
- [ ] T6 (S6): work-unit commits firmados + cierre — Risk por slice

## Log

- L1: "cree un prompt con deepseek sobre homelab dashboards. Tengo navidrome, jellyfin y tendre mas deployments relaiconados con el 'arr stack' torrent pipeline. mira el prompt y tira multi-scouting deep research: arr-dashboard (khak1s/arr-dashboard) ... [lista larga] ... Veredicto para tu caso ..."
- L2: "no, ese pormpt de deepseek tiene que ser tuyo! tira ese explore vos ahora con multi-agents"
- L3: "la 'arr operation' voy a manejarla main through CLI y gentle-shell agentic harness commands. pero, aun asi, seria worth-it deploy arr-dashboard JUNTO a homepage? 2: homepage es objetivamente el de mas ROI y potencial a largo plazo de todos? quiza deberiamos desplegar ambos? 3: hace el resource management analisis (carga skill si hay). quiero ver cuanto CPU+RAM+Storage/disk va a costar cada uno"
- L4: "nunca use el arr stack, asi que seria buena idea tener feedback visual sobre las operations y thus deploy arr operation? o no realmente? 2: sparkbox. https://github.com/Kha-kis/arr-dashboard esos 2 los analizaste?"
- L5: "dale, hace ese plan y crea docs/research files arr-dashboard postergado?"
- L6: "si, ejecutalo de punta a punta todos los steps, no solo el helmrelrease"
- L7 (2026-11-16): Fase 1 = Homepage solo. Fase 2 trigger: 2da instancia *arr, o cola trabada semanal x1 mes, o backlog limpieza, o UI para otro humano. Homepage sizing 50m/128Mi→500m/512Mi, 0 PVC. Nodo real 3948m/15220Mi uso, requests papel 8310m sobre cap 7000m → requests flacos.
