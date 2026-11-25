# capacity-citations — cerrar citas de tier + 6 missing (contract batch)

Batch mecánico, cero cambios de valores (salvo los 6 missing con evidencia): agregar el comentario obligatorio `hardware-limits.md` donde el gate lo exige. Sin reformatos, sin snapshots (el parent regenera una vez al final).

## Specs

- S1: "42 manifests declaran requests sin cita hardware-limits.md; 6 containers sin requests" (gate 2026-11-26, `scripts/capacity-cluster-inventory.sh --gate`)
- S2: "comentario obligatorio citando hardware-limits.md con tier + % del budget" (contrato § Integración con GitOps; moldes: `apps/media/librarr/base/helm-release.yaml`, `apps/geocode/base/helm-release.yaml`)
- S3: "tier = el menor que cubre los valores existentes (Nano 50m/64Mi, Pequeño 200m/256Mi, Mediano 500m/512Mi, Grande 1000m/1024Mi); si CPU y mem caen en tiers distintos, nombrar ambos"
- S4: "los 6 missing llevan Nano 10m/32Mi (limits 100m/64Mi) por doctrina efímera, EXCEPTO transit (48h 8m/148Mi) y snapshot-controller (48h 1m/203Mi): 50m/256Mi + limits 500m/512Mi con evidencia citada"
- S5: "edits quirúrgicos que preservan estilo; quien ya cita, se salta; NUNCA yq-rewrite (churn), NUNCA snapshot, NUNCA commits"

## Tasks

- [ ] T1 (S1-S3/S5, route: worker): citas media (apps/media/** + apps/linkding/**)
- [ ] T2 (S1-S3/S5, route: worker): citas observabilidad+infra (apps/observability/** + infrastructure/controllers/extended/observability/** + extended/storage/** + blocky + trust-manager + core/system/flux-operator + core/security/{external-secrets,cert-manager,openbao helm-release})
- [ ] T3 (S1-S3/S5, route: worker): citas apps misc (apps/{atuin,dashboard,routing,x402-facilitator,tiles,ente,miniflux,headscale,radicale,suggest,headplane}/** + authelia in-cluster-issuer deployment + openbao transit-deployment CITAsolamente — sus VALUES van en T4)
- [ ] T4 (S1/S4-S5, route: worker): los 6 missing con valores Nano/evidencia

## Log

- L1 (2026-11-26, request verbatim): "limpiá y ejecuta todo lo que queda para despues. O no se puede?"
- L2 (2026-11-26, gate actual): 42 uncited + 6 missing + totales 7500m > 7000m (el gate SIGNAL lo reporta; la promoción a GATE sigue bloqueada hasta bajar del cap — ESO no se puede aún).
- L3 (2026-11-26, evidencia missing): transit 48h 8m CPU / 148Mi max; snapshot-controller 48h 1m / 203Mi max (VMetrics 2026-11-26) → 50m/256Mi. Efímeros (x402-reconcile, photon fetch-jar, rustfs aws-cli, openbao s3-uploader): Nano 10m/32Mi por doctrina.
