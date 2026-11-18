# Radicale — CalDAV/CardDAV internal-only (fase 1)

Internal: `radicale.athanor.local` → internal-gateway websecure → ClusterIP 5232.
Sin auth en este slice: probar sync DAVx5/Thunderbird primero.
Follow-up: ESO users file bcrypt vía contract (`secret-contract-proposal`), nunca SOPS.

Datos: PVC 1Gi `longhorn-strict-local`, `helm.sh/resource-policy: keep`, Recreate.
RustFS lane: PROVISIONAL — el label recurring-job no propaga del PVC al Volume
(medible en `apps/linkding/base/storage/recurring-jobs.yaml:1-16`); anotar enrolamiento imperativo.

Sin `/metrics` → NO scrape, declarado. Sin egress (CNP `egress: []`).
Puertos: 5232 TCP. Probes tcpSocket (listener garantizado).
Imagen: `tomsquest/docker-radicale:3.9.2.0`, digest pendiente de primer pull k3d.
