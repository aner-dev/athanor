# ODD: fix homepage proxmox.yaml — último scaffold

Branch: `fix/homepage-proxmox-yaml`. Status: Active. Lane: fix lane off `forgejo/main` (437e04b10, post-#586).

## Specs

- S1: set skeleton v2.3.0 verificado contra el repo upstream = 9 archivos (settings/services/widgets/bookmarks/kubernetes/docker/custom.css/custom.js/proxmox). Teníamos 8/9; falta `proxmox.yaml` → EROFS → CrashLoop (pod 4 restarts). Con este queda 9/9: no hay más archivos que pueda exigir. Evidencia: `logs --previous` con el EROFS exacto + lista del tag v2.3.0.

## Tasks

- [x] T1 (S1): `proxmox.yaml` placeholder + alta en generator — este commit
- [ ] T2: gates, PR + merge, verify por efecto (pod estable >5 min, cards)

## Log

- L1: pod post-#586 con 4 restarts; `logs --previous` → EROFS `proxmox.yaml`. Continúa el CrashLoop de la misma clase (autorización vigente: testear todo bien, sin limpiar lanes).
