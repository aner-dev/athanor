# ODD: tankarr-chart-oci — publicar chart Tankarr como artefacto OCI

Status: Active. Date: 2026-11-20 (OCI slice opened; last Status change).
Branch `build/tankarr-chart-oci`. Base: `forgejo/main@ec781ed5f`.
Lane: disposable-full
Delivery: packaging/build slice. Publishes the first-party Tankarr chart to Forgejo OCI registry, pins the Flux source, and records evidence. No HelmRelease, workload, provider, VPN, secret value or library write.

## Specs

- **S1**: `si, autorizo` — autorización explícita del operador para publicar en `registry.athanor.local/athanor/charts` con PAT Forgejo `write:package`; destino, operación y credencial quedan acotados a este slice.
- **S2**: `ADR-113 ... vendor chart ...` — Tankarr publica chart first-party `contrib/helm/tankarr`; la doctrina exige chart nativo, no copiar source al repo ni app-template.
- **S3**: `crear el mirror y pushearlo al 4. container registry` — empaquetar `tankarr-0.1.0.tgz`, pushear a `oci://registry.athanor.local/athanor/charts`, capturar digest y crear `OCIRepository` con tag + digest.
- **S4**: `decime todas las acciones necesarias posteriores ahora mismo para el slice natural ejecutarlo de punta a punta` — ejecutar publicación, pin, validación, PR y post-merge; dejar para otro lane UID/GID, PVC sizing, auth/secret y workload.

## Tasks

- T1 (S1-S4): abrir este lane y commitear tracker como commit #1. Route: parent.
- T2 (S1,S3): empaquetar chart upstream `v0.16.0` en scratch, autenticar registry con PAT autorizado, `helm push`, capturar digest con `crane digest`. Route: parent.
- T3 (S2,S3): `apps/media/tankarr/base/repository-oci.yaml` con URL `oci://registry.athanor.local/athanor/charts/tankarr`, layer selector Helm, `ref.tag: 0.1.0` y `ref.digest`. Route: parent.
- T4 (S3,S4): gates — `helm lint`, `check-base-integrity`, `validate-kustomize`, `validate-kubeconform`, testing pair, doc-links, `git diff --check`; k3d `disposable-full` si hay socket. Route: parent.
- T5 (S4): commits `-S -s`, push `forgejo`, PR `build`, revisión fresca, merge con token y post-merge. Route: parent.

## Log

- L1: usuario 2026-11-20 (verbatim): `si, autorizo`. Autorización previa: mensaje `decime todas las acciones necesarias posteriores ahora mismo para el slice natural ejecutarlo de punta a punta` y alcance explicado: push a `registry.athanor.local/athanor/charts`, operación `helm push`, credencial Forgejo PAT con `write:package`.
- L2: doctrina — ADR-113 elige chart nativo cuando el vendor publica chart; `docs/conventions/chart-vehicle.md:7-8`. ADR-065 retira values/source upstream copiados; el repo consume OCI con `OCIRepository` + `chartRef` (`apps/forgejo/base/repository-oci.yaml`, `apps/observability/grafana/base/repository-oci.yaml`). `flux-mirror` no puede tomar un directorio Git de chart: `charts[]` necesita repo Helm HTTP con `index.yaml`; `artifacts[]` es OCI-a-OCI.
- L3: piloto previo — `docs/research/tankarr-manga-pilot.md` cerró `semantic PASS / deployment NOT READY`. Bloqueantes asignados a este slice: artefacto OCI del chart y digest; imagen `ghcr.io/renzodef/tankarr:0.16.0` sin patrón de digest en el chart helper; decisión de pinning de imagen. UID/GID, PVC sizing y auth/secret quedan para el lane workload.
