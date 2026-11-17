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
