# ODD: mylar3-comics-acquisition — adquisición de cómics por torrent

Status: Closed. Date: 2026-11-20 (implementation closed; last Status change).
Branch `feat/mylar3-comics-acquisition`. Base: `forgejo/main@919e2896d`.
Lane: disposable-full
Delivery: implementation slice for Mylar3 cómics only; manga alternative is research-only here; metadata, provider tick, VPN purchase and qBit `replicas: 1` stay out of scope.

## Specs

- **S1**: `No entiendo lo de autorización. ¿A qué te referís con autorización de qué? Mi autorización para instalarlo o qué?` — la autorización de instalación/ejecución está dada; el tick de provider, la obra/edición y la compra de VPN siguen siendo decisiones del operador, no del agente.
- **S2**: `la VPN paga y todo eso ya va a estar setupado. Así que la idea es construir toda la infraestructure para antes de ese step tener todo setupado.` — construir el workload, mounts, CNP y wiring listos para cuando exista VPN/provider; sin habilitar ninguno de los dos.
- **S3**: `Ambas, en 2 slices` y `Diferir (recomendado)` — se eligió Mylar3 para cómics y Suwayomi para manga con metadata diferido; el hallazgo de que Suwayomi no integra Prowlarr/qBit derivó en `Buscar alternativa torrent`, por lo que este branch implementa sólo Mylar3.
- **S4**: `¿puedes planear ese ODD y empezar a ejecutarlo de punta a punta? Así ejecutamos la implementación.` — ejecutar el slice de infraestructura de cómics, validar con gates y dejar PR; sin merge sin token.

## Tasks

- T1 (S1-S4): commit #1 con este tracker y `odd/mylar3-comics-acquisition/testing-plan.md` en `T0 skeleton`. Route: parent.
- T2 (S2,S3,S4): `apps/media/mylar3/base/` — HelmRelease app-template con imagen `lscr.io/linuxserver/mylar3:0.11.0` + digest, puerto 8090, `PUID/PGID/UMASK`, PVC `/config` `longhorn-strict-local`, shared `qbittorrent-data` en `/data` sin `subPath`, CNP y README. Route: worker.
- T3 (S2,S3): ingress recíproco en qBittorrent/Prowlarr/gost y adopción en `apps/media/production/kustomization.yaml`, sin HTTPRoute ni secrets nuevos. Route: worker.
- T4 (S4): plan `post-exec full`, pair `testing:contract`/`testing:workload`, k3d `disposable-full` para CNP, `check-base-integrity`, `git diff --check`; sin claims live. Route: parent.
- T5 (S1,S4): commits `-S -s`, rebase privado, push `forgejo`, PR `type:feature` con template; merge sólo tras revisión fresca y token. Route: parent.
- T6 (S3): registrar en Log que la pata manga quedó en research de alternativa torrent; no implementar Suwayomi en este branch. Route: parent.

## Log

- L1: usuario 2026-11-20 (verbatim): `No entiendo lo de autorización. ¿A qué te referís con autorización de qué? Mi autorización para instalarlo o qué? Luego, la VPN paga y todo eso ya va a estar setupado. Así que la idea es construir toda la infraestructure para antes de ese step tener todo setupado. Entonces, si ya sabes el próximo slide natural, ¿puedes planear ese ODD y empezar a ejecutarlo de punta a punta? Así ejecutamos la implementación.`
- L2: selecciones del usuario 2026-11-20: `Ambas, en 2 slices`, `Diferir (recomendado)` y, tras el hallazgo Suwayomi, `Buscar alternativa torrent`. No se tildó ningún proveedor ni se autorizó compra de VPN.
- L3: evidencia upstream 2026-11-20 — Mylar3 community fork `MylarComics/mylar3`, release `v0.11.0`, imagen `lscr.io/linuxserver/mylar3:0.11.0` con digest de índice OCI `sha256:1964a63fbb7f95e45923e74cf5174e78c8fda92f567f261e51bf8de535418a15`; UI `:8090`, `/config`, `/comics`, `/downloads`, `PUID/PGID/UMASK`, Prowlarr Torznab y qBit WebUI API v2. Suwayomi no expone Prowlarr/qBit en la documentación observada y descarga por extensiones en `/home/suwayomi/.local/share/Tachidesk/downloads`; por eso manga se difiere a research.
- L4: pattern repo — app-template 5.3.0 desde `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml`; config PVC `longhorn-strict-local` con `helm.sh/resource-policy: keep`; writers montan `/data` sin `subPath` para hardlinks (`apps/media/lidarr/base/helm-release.yaml:220-232`); CNP con selectores namespace-prefixed y egress directo a qBit `:8080`, Prowlarr `:9696`, gost `:8888`, sin `world`.
- L5: research manga torrent 2026-11-20: no se implementa Suwayomi. Candidatos con Prowlarr Torznab + qBit WebUI + salida CBZ: Tankarr (`Renzodef/tankarr`, v0.16.0, creado 2026-09-27, actividad 2026-11-20) y Librarr (`JeremiahM37/librarr`, v1.5.0, actividad 2026-11-15, `MANGA_DIR`); Lire/Taberna son demasiado nuevos, Kapowarr no tiene Prowlarr verificado, HakuNeko/Mango/Readarr no cierran el caso. Ninguno fue probado contra `20th Century Boys`, releases, categorías ni el mount contract; el slice manga queda para otro ODD con decisión de madurez, no autorizado acá.
- L6: cierre 2026-11-20: `validate-kustomize` PASS 271/FAIL 0 y `validate-kubeconform` PASS 271 overlays (2543 recursos, 0 invalid). `check-odd-plan` PASS 1/0; `check-workload-plan` PASS 1/0 con `FILLED` (sólo forma); `testing:contract` `INCOMPLETE` offline; `testing:workload` global `INCOMPLETE` por el plan T0 de Komga aún presente en `forgejo/main` (PR #759 no mergeado), con el plan de este slice en PASS. `check-doc-links` scoped PASS 3 files/0 findings tras corregir una referencia de path en el README. k3d `disposable-full` **no ejecutado**: no existe `/run/podman-rootful/podman.sock` y el socket Docker por defecto no responde; no se iniciaron servicios privilegiados. `cilium-dbg preflight validate-cnp` queda pendiente de lane con socket, no se afirma verde.
- L7: the implementation commit holds T2–T5. Slice boundary: one cohesive Mylar3 app + plan + tracker unit, 492 authored changed lines (over the ~400 advisory); delivery shape is a single PR with the overage stated, not a `size:exception` label (protected label needs operator instruction).
- L8: cierre 2026-11-20 en el límite del PR: implementación entregada, plan `FILLED` y gates locales corridos; k3d CNP GATE sigue pendiente por socket inexistente, por lo que no se afirma aprobación pre-merge completa. Sin provider, VPN, secretos ni manga implementados; merge sujeto a revisión fresca y token humano.
