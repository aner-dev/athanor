# Slice A — ABS deploy: verdict table (WHAT, sin authoring)

Provenance: prior art ADR-121 + `docs/research/audiobook-engine-curation.md`
§1-§3 (noviembre, con file:line), re-censado hoy contra `storage-classes.yaml`
(8 clases) y shape sibling `apps/media/navidrome/base/`. WHAT decide, HOW
delegado a owner skills en el commit de authoring.

| Decisión | Veredicto | Evidencia | Owner HOW |
|---|---|---|---|
| Namespace | `media/` | ADR-121 + curation §2; pivot se cumple: el feeder (Job youtube-vendor) escribe el mismo volumen | namespace-contract |
| Chart vehicle | bjw-s app-template, pin compartido | ABS no publica chart (solo docker); ADR-113: vendor si existe, si no app-template | helmrelease-baseline + app-template-workload |
| Storage /config | PVC propio RW, `longhorn-strict-local` | sqlite canónico de ABS; curation §1 "/config retain" | app-template-workload |
| Storage library | existingClaim del volumen único, subPath `audiobooks`, RW | ADR-114 "/data/media/audiobooks, nunca segundo PVC"; Q2e single-volume (Job escribe, ABS lee+progreso); Q2c RW justificado (ABS escribe progreso/metadata, a diferencia de Navidrome RO) | app-template-workload |
| Backup | snapshots Longhorn (library re-vendoreable pero takedowns la vuelven semi-canónica; /config sqlite canónico) | Q2b; lane RustFS = follow-up si el engine lo requiere en fase 2 | storage skill |
| CNP | matchLabels con prefijo de ns; peers: gateway-ingress, dns, interno | ADR-040/061; sibling `navidrome/base/networking/` como molde | design-cilium-policy |
| Probes | liveness + readiness sobre `GET /ping` → `{"success": true}` | doc oficial `api.audiobookshelf.org` (verificado fase 1) | app-template-workload |
| Scrape | ausente salvo que el probe muestre `/metrics` (declarar + README) | media apps usualmente sin endpoint | vm-crd-standard |
| Resources | cap memoria 1-2Gi + `max-old-space-size`, scans batch off-peak | curation §1 (OOM #2793/#2750/#3770) | app-template-workload |
| Secrets | ninguno en v1 salvo que materialice credencial (entonces ESO + contrato; SOPS nunca en apps/) | ADR-088; internal-only | bao-operator |
| Exposure | interna únicamente | internal-app-exposure; sin superficie pública | internal-app-exposure |
| PriorityClass | `app-stateful` (sqlite propio) | tier mapping ADR-120 | helmrelease-baseline |
| Image | `advplyr/audiobookshelf` tag exacto al momento de authorear | ADR-009/015 pinning | app-template-workload |
| Trust PKI | label `trust.athanor.io/root-ca` solo si habla HTTPS a endpoints tras Gateway | ADR-070 | namespace-contract |

## Preguntas abiertas (al authoring, no assumptions)

1. `existingClaim` exacto del volumen único (¿`qbittorrent-data`?) y subPaths vigentes — verificar en `apps/media/qbittorrent/base/storage/`.
2. Tag exacto de ABS al authorear + digest si la fuente OCI lo soporta.
3. `/metrics`: probe de puerto en authoring; si existe, scrape.
4. Init del root user: ¿requiere password inicial (→ ESO) o arranca sin auth interna?
