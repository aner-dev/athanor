# feat/dashboard-komga — tile Komga en homepage

Agrega la tarjeta Komga a `apps/dashboard/homepage/base/config/services.yaml` con el molde Navidrome (link + ping) y corrige el conteo del header.

## Specs
- S1: «no deberiamos comunicarle que incluya komga en ese dashboard? o no?» → sí: slice nuevo, los lanes homepage ya mergearon (#590/#591/#593/#596), no hay a quién avisar.
- S2: tile = `icon komga.png`, `href https://komga.athanor.local`, ping a `komga.media.svc.cluster.local:25600` (SVC verificado 10.43.50.61:25600); header: 28 routes live (komga incluida), 23 cards + Komga = 24.

## Tasks
- T1 (S1-S2, route feat/dashboard-komga): tile + conteo, commit.
- T2: `validate-kustomize.sh` + `validate-kubeconform.sh` en el worktree.
- T3: push forgejo + `pr create` con body-file del template.

## Log
- L1 (2026-11-17, operador): «no deberiamos comunicarle que incluya komga en ese dashboard? o no?» → respuesta «Sí, armá el slice». Komga mergeó en #587; `services.yaml` no la tiene; routes live 28, cards 23.
- L2 (T1-T2, ejecución): tile Komga agregado tras Jellyfin (molde Navidrome, ping `komga.media.svc.cluster.local:25600`) y header corregido a 28 routes / 24 cards. Recuento repo-side: 24 claves de card (23 + Komga) y 30 objetos `HTTPRoute` en `apps/`+`infrastructure/` — los 28 del header son la medición live del operador con komga incluida, no derivados del árbol. `validate-kustomize.sh` PASS 233 / FAIL 0 / SKIP 4 (exit 0); `validate-kubeconform.sh` 2029 válidos / 0 invalid / 0 errors, 233 overlays (exit 0).
