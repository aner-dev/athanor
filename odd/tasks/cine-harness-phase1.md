# Cine Harness Fase 1 — Radarr + Jellyfin L4 + Bazarr

Fase 1 del Cine Harness: writers P0/P1 + reader + subs. Pre-merge, sin tocar clúster live.

## Specs
- S1: "Radarr como writer P0/P1 de movies/ (naming SSOT, metadata Kodi/Emby mínima), un solo writer por subtree"
- S2: "Jellyfin L4 como reader RO de media/movies + media/tv + media/youtube vía subPath, HTTPRoute interna + Tailnet, Roku http:80"
- S3: "Bazarr como sidecar de subtítulos, disparado por Sonarr/Radarr, sin escanear solo; único lever learning cableado al PKM vía subs bilingües"
- S4: "Validación pre-merge por lane k3d-local-dev: create → Flux → CNP preflight → SOPS → destroy; testing:contract + workload INCOMPLETE por diseño es válido pre-merge"

## Tasks
- T1 (S1): manifests Radarr base/production + CNP + storage — route: implement, commit
- T2 (S2): manifests Jellyfin L4 + route + CNP — route: implement, commit
- T3 (S3): manifests Bazarr + wiring Sonarr/Radarr + doc learning — route: implement, commit
- T4 (S4): validación k3d + gates — route: verify, commit

## Log
- L1 (user, verbatim 2026-11-18): "Explicame un poquito más la fase 1. Vamos a desplegar Basar, pero que hace Basar. Quiero entenderlo más arquitectural y funcionalmente y de diseño. Y si podés hacer esa explicación vos mientras arrancas la fase 1 con un Gentle AI worker que esté ejecutando en paralelo sería ideal."
- L2 (2026-11-18): T1 cerrado — wiring Radarr adoptado (3 paths aprobados), k3d lane + diferencial base verdes (11/61 fails idénticos en base, ambientales). S1+S4 MET.
- L3 (2026-11-18): T2 cerrado — Jellyfin L4 manifests verdes (4/4 overlays, 15/15 recursos), adoptado en aggregator (2 líneas + census), apps/media 42/42 + 198/198. T3 Bazarr lanzado.
- L4 (2026-11-18): T3 cerrado — Bazarr manifests verdes (4/4, 15/15), wiring A aplicado (recíproca radarr lane 3 + agregador + L7 record; new=10→9, resto backlog pre-existente), comentarios obsoletos limpiados. Fase 1 manifests completa (T1+T2+T3). Pendiente T4: lane k3d del slice en branch slice (en main reconciliaría main).
- L5 (2026-11-18): T4 BLOQUEADO por base drift — forgejo/main avanzó 38146a2f0→0476af344: Komga/RomM/gost/chaptarr mergeados, Radarr adoptado upstream como idle-until-VPN-month, mitades CNP prowlarr↔radarr y qbittorrent↔radarr ya existen, L7 pinneó komga. El patch del slice no aplica limpio (5/5 archivos con drift). Worktree feat/cine-harness-phase1 creado sobre 0476af344, vacío. Requiere decisión de reconciliación antes de llevar nada.
- L6 (2026-11-18): T4 reconciliado sobre forgejo/main @ **0476af344** en el worktree `feat/cine-harness-phase1`. **DROPEADO:** el árbol `apps/media/radarr/` del slice viejo (superseded — la base ya trae Radarr maduro: storage, route con ExternalAuth, CNP con el lane gost y Prowlarr). No se recrea. **LLEVIADO** (re-aplicado sobre la base nueva, sin tocar las líneas existentes de radarr/komga/romm ni el resto del backlog L7):
  1. `apps/media/production/kustomization.yaml` — `../jellyfin/base` + `../jellyfin/base/storage` y `../bazarr/base` + `../bazarr/base/storage`, más el census de grupos (`jellyfin`, `bazarr`). Cero cambios en las entradas existentes.
  2. `apps/media/radarr/base/networking/cnp.yaml` — la base sólo tenía el lane ingress de Prowlarr, no el de Bazarr: se agregó **lane 3 Bazarr→7878**, espejando el estilo del lane vecino y nombrando su mitad recíproca (`bazarr-cnp` egress lane 1, que ya la declaraba). `description:` actualizada; egress intacto.
  3. `tests/gateway-l7/expected-routes.yaml` — sólo el record `media/bazarr` (`bazarr.athanor.local` → `bazarr:6767`, parents `internal-gateway/websecure`). Gate: new=14→13, missing=0, changed=2 (blocky/vmui, drift pre-existente de la base), exit 1 **esperado** por backlog.
  4. `docs/conventions/ubiquitous-language.md` — términos `jellyfin`, `cine-harness` y `youtube-library` (confirmed 2026-11-18), antes de `## Rejected terms`.
  5. `docs/guides/arr-stack-topology.md` — sólo los hunks `youtube/`: layout canónico + lista de reservados, mount row de Jellyfin (tres `subPath` hermanos), §`youtube/` ACTIVA 2026-11-18 (preset TV Show by Date, sin writer todavía). Komga/RomM intactos.
  CNPs de Jellyfin y Bazarr ya venían auto-consistentes en los manifests copiados (ReferenceGrant con nombre único por app, halves declaradas y ahora pareadas). Validación: `validate-kustomize.sh apps/media` 62 PASS / 0 FAIL; `validate-kubeconform.sh apps/media` 62 overlays / 291 recursos válidos / 0 inválidos; `check-gateway-l7-map.py` exit 1 por backlog (números arriba).
