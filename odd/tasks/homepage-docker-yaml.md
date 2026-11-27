# ODD: fix homepage docker.yaml EROFS crash

Branch: `fix/homepage-docker-yaml`. Status: Active. Lane: fix lane off `forgejo/main` (51baaae59, post-#582).

## Specs

- S1: Homepage v2.3.0 al arrancar copia scaffolds faltantes a `/app/config` (`copyfile skeleton/docker.yaml -> /app/config/docker.yaml`). `/app/config` es ConfigMap `ro` → `EROFS` → el proceso sale → CrashLoop (pod 1 restart cada ~2-3 min). Ventanas sin endpoints = Envoy `upstream connect error ... remote connection failure` 503; UI cargada en ventana caída = cards en API Error. Fix: declarar `docker.yaml` (vacío + comentario) en el ConfigMap — si existe, no copia nada.

## Tasks

- [x] T1 (S1): `base/config/docker.yaml` + alta en `configMapGenerator` — este commit
- [ ] T2: gates, PR + merge, verify por efecto (pod estable >5 min, sin EROFS, cards verdes)

## Log

- L1: "upstream connect error or disconnect/reset before headers. reset reason: remote connection failure ... Y cuando carga, API ERROR 3 titles" en https://homepage.athanor.local/
- L2 (evidencia): `kubectl logs --previous` → `Failed to initialize required config: /app/config/docker.yaml / EROFS read-only file system`; pod con 1 restart; CNP ingress OK (Envoy→3000 permitido), no es policy.
- L3: "dale" (autoriza lane + fix + PR)
