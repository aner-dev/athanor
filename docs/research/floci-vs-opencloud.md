# floci vs OpenCloud — Deep Research para cloud selfhosted en homelab

**Fecha:** 2026-11-06
**Status:** done (research read-only + informe, sin deploys)
**Tags:** floci, opencloud, selfhosted-cloud, file-sync-share, aws-emulator, k8s, homelab-fit
**Fuentes primarias:** `floci-io/floci` README + `floci.io`, `opencloud-eu/opencloud` README + `opencloud-eu/docs` requirements + `opencloud-eu/helm` README, comparativas 2026 (ComputingForGeeks, SelfHost Atlas, wg/all, Innoframe)

---

## TL;DR

No son dos opciones para lo mismo. Es un error de categoría:

- **`opencloud-eu/opencloud` = tu cloud selfhosted de archivos.** Reemplazo de Dropbox / Google Drive / OneDrive: file sync & share, WebDAV, clientes desktop/móvil, links públicos, Collabora/OnlyOffice. Fork de ownCloud Infinite Scale (oCIS), reescrito en Go, sin base de datos, Apache-2.0. **Esta es la respuesta a "tirar mi propia cloud".**
- **`floci-io/floci` = emulador local de AWS, no una nube personal.** Reemplazo de LocalStack Community (archivado en marzo 2026): emula ~68 servicios AWS en un solo contenedor en `:4566` (S3, DynamoDB, SQS, Lambda, etc.) para dev/test/CI sin cuenta ni bill. MIT, Quarkus + GraalVM native, ~90 MB, arranque ~24 ms. No guarda tus fotos, no tiene UI de archivos, no tiene usuarios ni sharing.

**Recomendación final:** desplegá **OpenCloud** como workload de archivos del homelab; usá **floci** solo como herramienta efímera de dev/CI (k3d + `compat-terraform`/`compat-opentofu`, Testcontainers) cuando necesites probar tofu contra AWS sin tocar la cuenta real. No van juntos en el cluster permanente y no se comparan en "robustez" porque miden cosas distintas.

Si tu "cloud" incluye calendario/contactos/talk/tareas/200 apps → ninguno de los dos: eso es **Nextcloud** (PHP + DB + Redis + cron), a costa de ~1.2-2 GB RAM y más operación. Para file-only lean en single-node, OpenCloud gana.

---

## Contexto homelab (por qué importa)

Single-node k8s, GitOps con Flux, Cilium como CNI + Gateway API, SOPS + Teller (nunca imprimir valores), 4-bucket taxonomy (`athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public`) sobre RustFS/S3, Longhorn para PVC, Velero para backup, Keycloak/LDAP ya como patrón de identidad, Collabora como editor esperado. Cualquier "cloud" tiene que encajar en:

1. Kustomization SSOT para labels (ADR-045), overlays `base/` env-agnostic.
2. Cilium CNP con matchLabels namespaced (ADR-040).
3. Storage POSIX con xattrs si usa `posix`/`decomposed`, o bucket S3 si usa `decomposeds3`.
4. Exposición vía Gateway API, no NodePort directo.
5. Backup y restore probados (Velero + S3), sin DB si se puede evitar.

---

## Preguntas de investigación

1. ¿Qué problema resuelve cada proyecto y para quién?
2. ¿Arquitectura, lenguaje, storage, auth, recursos mínimos?
3. ¿Soporte K8s/Helm/compose, madurez, licencia, comunidad?
4. ¿Qué implica cada uno en este homelab (storage driver, IdP, office, backup, CNP)?
5. ¿Son comparables o hay error de categoría? ¿Cuál se recomienda y con qué plan?

---

## Findings

### 1. Qué es cada uno (VERIFIED)

**OpenCloud (VERIFIED — README + docs):**
- Fork de ownCloud Infinite Scale (oCIS), co-desarrollado con CERN, ahora liderado por Heinlein Group / OpenCloud GmbH desde 2025.
- Backend en Go, microservicios sobre gRPC, modo `opencloud server` single-binary para installs chicos.
- **Sin base de datos:** archivos como árbol normal en disco + metadata en extended attributes (xattrs). Drivers: `posix`, `decomposed`, `decomposeds3` (este último suma bucket S3).
- Auth vía OIDC: Keycloak externo o LibreGraph Connect embebido. Soporta LDAP.
- Web frontend + apps desktop/móvil + WebDAV + Spaces + share links. Office vía módulo compose: Collabora o OnlyOffice + WOPI collaboration service. Calendario/contactos solo como Radicale headless, no groupware full.
- Licencia Apache-2.0. Reqs oficiales: Linux en prod; mínimo 1 GHz single-core + **512 MB RAM hasta 10 usuarios** (ej. Raspberry Pi 3); medio hasta 1000 usuarios 2 GHz dual + 8 GB. Idle medido en labs 2026: ~75-350 MB según setup (vs Nextcloud 1.2-2 GB).
- Deploy: `opencloud-compose` (Traefik + LE, Keycloak, LDAP, Collabora, Tika, ClamAV), Helm **community** `opencloud-eu/helm` (no oficial, no soportado por GmbH): OpenCloud + Keycloak + PostgreSQL (para Keycloak/OnlyOffice) + MinIO + Collabora/OnlyOffice + Redis + RabbitMQ, todo ClusterIP + Gateway API propia.

**floci (VERIFIED — README + floci.io):**
- Familia de emuladores: `floci` (AWS `:4566`), `floci-az` (`:4577`), `floci-gcp` (`:4588`), `floci-oci` (`:4599`). El repo pedido es solo el miembro AWS.
- Drop-in LocalStack: mismo puerto `4566`, `AWS_ENDPOINT_URL=http://localhost:4566`, `eval $(floci env)`, funciona con AWS CLI/SDK/Terraform/CDK/OpenTofu/Testcontainers. Guía oficial `migrate-from-localstack`.
- Java Quarkus compilado a native vía GraalVM Mandrel. Imagen ~90 MB (vs LocalStack ~1 GB), arranque ~24 ms (vs ~3.3 s), idle ~13 MiB (vs ~143 MiB).
- 4 modos de storage, todos gratis en core (LocalStack puso `PERSISTENCE=1` como Pro): `memory` (solo RAM, CI), `hybrid` (flush async, dev sweet spot), `persistent` (sync a disco), más overrides por servicio.
- Web console en `/_floci/ui` como sidecar. MIT, ~27k stars, release 2.3.0 (oct 2026). Nació 2026-02/03 justo cuando LocalStack archivó Community.
- **No es storage personal:** no hay usuarios, ni sync, ni WebDAV, ni UI de archivos, ni sharing, ni office. Su "persistencia" es estado efímero de mocks AWS para tests.

### 2. Tabla comparativa (no son sustitutos)

| Dimensión | OpenCloud | floci (AWS) |
|---|---|---|
| Categoría | File sync & share personal (Dropbox-like) | Emulador API AWS local (LocalStack-like) |
| Lenguaje / runtime | Go, single binary, sin intérprete | Java Quarkus native (GraalVM Mandrel) |
| Storage real | Sí: POSIX/decomposed en disco o S3 (`decomposeds3`) | No: mocks en RAM/disco efímero, 4 modos |
| DB requerida | No (xattrs). Solo PG si sumás Keycloak/OnlyOffice del chart | No |
| Auth / multiusuario | Sí: OIDC (Keycloak o embebido), LDAP, Spaces, shares | No: cualquier `AWS_ACCESS_KEY_ID` vale |
| Clientes | Web + desktop + móvil + WebDAV + Cyberduck | AWS CLI/SDK/tofu/CDK/Testcontainers |
| Office | Collabora / OnlyOffice vía WOPI | N/A |
| Calendario/contactos/chat | Solo Radicale headless; Talk no (eso es Nextcloud/OpenTalk separado) | N/A |
| Licencia | Apache-2.0 | MIT |
| RAM idle típica | 75-350 MB (file-only); full-compose con Keycloak+Collabora sube a ~1-2 GB | ~13 MiB + sidecars de Lambda si usás Docker runtimes |
| Imagen | `opencloudeu/opencloud-rolling` + deps | `floci/floci:latest` ~90 MB |
| K8s | Helm community + Gateway API; compose oficial | `docker compose up` / CLI `floci start`; en K8s solo como fixture de CI efímera |
| Madurez | Fork 2025 de oCIS (años de rodaje CERN), GmbH detrás, whitepapers perf/estabilidad | Proyecto 2026, tracción enorme post-LocalStack pero joven; compat medida por `compatibility-tests/` (bats + CDK/tofu/AWSCLI) |
| Para qué sirve en homelab | Workload permanente de archivos | Job/pod efímero en `k3d-local-dev` o CI Forgejo para testear tofu sin AWS real |

### 3. Fit homelab

**OpenCloud — encaja, con 3 decisiones:**
- **Storage driver:** `posix`/`decomposed` exige filesystem totalmente POSIX + xattrs y `noac` si es NFS. Longhorn sobre ext4/XFS lo da; CephFS/NFS solo si cumplís eso. Si querés S3-nativo, `decomposeds3` apunta a tu taxonomy existente (ej. bucket dedicado, no reusar `athanor-media` para datos internos). Decidir antes del overlay: `production/` lleva solo el driver + endpoint S3 vía ExternalSecret (nombres/refs, nunca valores).
- **Identidad:** el chart community trae Keycloak + PG; si ya tenés IdP, usá OIDC externo + IDM embebido para no duplicar Keycloak. Menos piezas = menos RAM y menos backup.
- **Office + bordes:** Collabora vía compose-module o chart; exponer `cloud.*`, `collabora.*`, `keycloak.*` (si aplica) por Cilium Gateway HTTPRoute + cert-manager; CNP default-deny con allowlist namespaced (ADR-040); backup Velero del PVC de datos + versión del bucket si usás `decomposeds3`. Sin DB propia, el restore es copiar árbol + xattrs — ventaja operativa enorme vs Nextcloud.
- **Riesgo conocido:** Helm no es oficial. Tratalo como SIGNAL, no GATE: pineá el chart por SHA/chart-version vendoreado, probalo en `k3d-local-dev` (disposable-full por CNP + Gateway), y no lo ates a Latest.

**floci — no va al cluster permanente:**
- Su lugar es `k3d-local-dev` y CI Forgejo: levantás `floci/floci:latest` como servicio efímero, corrés `tofu plan/apply` contra `localhost:4566`, validás, destruís. Ideal para `tofu/` (OpenTofu provisioning) sin tocar AWS y para agentes que no deben romper la cuenta real.
- En el repo ya hay precedente de buckets S3 (`athanor-*`): floci te permite testear políticas/buckets sin crearlos en RustFS real.
- No necesita PVC, ni Gateway, ni backup, ni CNP permanente. Si alguien lo propone como Deployment fijo, es misroute: es como dejar un mock de tests corriendo en prod.

### 4. El tercero que falta en la comparación

Si necesitás groupware (calendario, contactos, Talk, Tables, 200+ apps, AI) en un login, la respuesta 2026 sigue siendo **Nextcloud** (AGPL-3.0, PHP + MariaDB/PG + Redis + cron, 1.2-2 GB RAM típica, majors cada 4 meses con 1 año de soporte). OpenCloud elige a propósito no hacer eso: file-cloud lean, office vía Collabora, extensiones vía app-registry. No elijas OpenCloud esperando Nextcloud y no elijas floci esperando cualquiera de los dos.

---

## Recomendación final

1. **Para "mi propia cloud" (archivos, sync, shares, office): desplegá OpenCloud.** Es la opción robusta y la única de las dos que responde a la necesidad. Empezá con `opencloud-compose` en k3d para validar storage driver + OIDC + Collabora, luego portá a Kustomize/Helm pineado con overlays `base/`/`production`, Gateway API + CNP, ExternalSecrets, Velero.
2. **Para IaC/AWS-local (tofu, CI, agentes): adoptá floci como herramienta, no como cloud.** Úsalo en dev/CI (`floci start`, `eval $(floci env)`, modos `memory` en CI y `hybrid` en dev). No lo despliegues como workload permanente.
3. **No compares "robustez" entre ellos:** es como comparar un NAS contra un mock de S3. Si el debate real es OpenCloud vs Nextcloud, la regla es: file-only + poca RAM + sin DB → OpenCloud; suite colaborativa full → Nextcloud con su costo operativo.
4. **Próximo paso concreto:** definir `deployment-intent` (usuarios estimados, ¿Collabora sí/no?, ¿IdP existente o Keycloak nuevo?, ¿driver `decomposed` en Longhorn o `decomposeds3` en bucket nuevo?) y abrir ODD con lane `disposable-full` para validar CNP + Gateway antes de cualquier merge. Sin ese intent, no cortar slice.

**Veredicto en una línea:** OpenCloud para tu nube, floci para tus tests; no son rivales, son capas distintas y así hay que tratarlos.

---

## Decisión (2026-11-06) — floci rechazado, OpenCloud va a deploy

- **floci: RECHAZADO como workload.** Motivo ROI/CV del 2026-11-06: el `tofu/` del homelab no usa `provider aws` (solo Cloudflare, flux-bootstrap, openbao, codeberg-recovery — verificado por grep); RustFS ya da S3 real mejor que el mock de floci; OpenCloud da file-cloud real. Floci solo aporta API AWS mock (`:4566`, ~68 servicios) para `tofu` con `aws_*`, SDK/CLI/CDK/Testcontainers sin cuenta. Sin `resource "aws_*"` en el repo, suma cero funcionalidad nueva. Queda como herramienta efímera opcional en `k3d-local-dev`/CI el día que exista un `main.tf` con `provider aws`, nunca como Deployment permanente. No se instala por FOMO.
- **OpenCloud: ACEPTADO, va a deploy.** Motivo: única de las dos que responde a "mi propia cloud" (sync/share/WebDAV/office), Go sin DB, 512 MB mínimo, Apache-2.0, encaje homelab (Gateway API + CNP ADR-040, overlays ADR-007, backup Velero, S3 `decomposeds3` o Longhorn `decomposed` con xattrs). No es groupware full (eso sería Nextcloud con su costo PHP+DB+Redis); se acepta el scope file-only + Collabora.
- **Próximo paso bloqueado hasta `deployment-intent`:** usuarios estimados, Collabora sí/no, IdP existente vs Keycloak nuevo, driver `decomposed` vs `decomposeds3` + bucket nuevo. Sin ese bloque no se abre ODD ni slice (`disposable-full` por CNP + Gateway).

---

## Fuentes

- `floci-io/floci` README (What is Floci, ports, migrate-from-localstack, storage modes, Testcontainers).
- `floci.io` — compare vs LocalStack, `env`, `/_floci/ui`, familia az/gcp/oci.
- Hector Ventura / MartianLee / Quarkus Insights #256 — arquitectura 3 capas, descriptor-driven, 68 servicios, Quarkus native.
- `opencloud-eu/opencloud` README (Go, sin DB, OIDC, Spaces).
- `opencloud-eu/docs` requirements (512 MB hasta 10 users, Pi 3; POSIX + xattrs + `noac`; `decomposeds3` + bucket).
- `opencloud-eu/helm` README community-maintained (Keycloak + PG + MinIO + Collabora/OnlyOffice + Redis + RabbitMQ, Gateway API).
- `opencloud-eu/opencloud-compose` (Traefik + LE, Keycloak/LDAP, Tika, ClamAV).
- Comparativas 2026: ComputingForGeeks lab test (75 MiB idle, plain files), SelfHost Atlas (file-only vs suite), wg/all (gRPC microservicios + single-binary), Innoframe (Go sin DB vs PHP + DB, delta sync sí/no).
- Homelab: `docs/conventions/ubiquitous-language.md`, `docs/conventions/kustomize-overlays.md`, ADR-040/045/047/087, buckets RustFS, Cilium Gateway, Velero.

*Risk: none — research read-only + informe en `docs/research/`, sin cambios en workloads.*
