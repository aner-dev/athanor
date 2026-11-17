# ODD: fix homepage skeleton rest + todos los namespaces

Branch: `fix/homepage-skeleton-rest`. Status: Active. Lane: fix lane off `forgejo/main` (fedb7e7c0, post-#584).

## Specs

- S1: tras `docker.yaml` (#584), Homepage pide el siguiente scaffold (`custom.css`, luego vendría `custom.js`) y muere con EROFS → CrashLoop eterno. Fix: declarar los 2 restantes. Set completo: settings/services/widgets/bookmarks/kubernetes/docker/custom.css/custom.js = 8/8, no hay más que pueda exigir.
- S2: `kubernetes.yaml` listaba 3 namespaces (media/dashboard/longhorn-system). El usuario pide los 36 namespaces live del cluster (`kubectl get ns` 2026-11-17). Fix: lista completa.

## Tasks

- [x] T1 (S1,S2): `custom.css` + `custom.js` + alta en generator + 36 namespaces — este commit
- [ ] T2: gates, PR + merge, verify por efecto (pod estable, sin EROFS, k8s widget con todos)

## Log

- L1: "upstream connect error ... remote connection failure / API ERROR 3 titles" + "hasta que no testeemos todo bien, no limpies nada" + pregunta 302 Authelia (respondido: por diseño para anónimos, con sesión pasa 200).
- L2 (evidencia): `logs --previous` → EROFS `custom.css`; pod 4 restarts; backends media todos 1/1.
- L3: "si, mandale, pero agrega todos los namespaces, nose porque tenemos 3 nomas"
