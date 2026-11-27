---
name: resource-management
description: >
  Trigger: resource sizing, rightsizing, tier choice, overprovisioned requests,
  pending Insufficient cpu, total requests over cap, workload without resources.
  Procedure for reading requests vs real usage from VictoriaMetrics, choosing a
  hardware-limits.md tier, and detecting oversizing on this single-node cluster.
license: Apache-2.0
---

# Resource Management

Scope: homelab repo only. Procedure skill (read-only analysis; mutations go in
small per-workload PRs, never big-bang). No secret MATERIAL. No live mutation.

## Authority order

`docs/conventions/hardware-limits.md` (node budget + absolute caps + tiers) →
live `kubectl describe node` Allocated (what the scheduler sees) →
`scripts/capacity-vm-inventory.sh` method (manifest-derived, extend cluster-wide)
→ this skill.

## Budgets (do not restate from memory — cite the doc)

- Workload budget: 8000m CPU / 28Gi (12 hilos − 4 reserva; 32 GB − 4 GB).
- Absolute caps: total requests ≤ 7000m CPU / 24Gi memoria.
- Per-workload max: 6000m / 16Gi.

## Procedure (every sizing question)

1. Live truth: `kubectl describe node | grep -A6 "Allocated resources"`.
   Requests is what blocks scheduling; limits overcommit (hoy ~480%) is
   esperado y no bloquea. Si un pod está Pending con `Insufficient cpu`,
   es requests, no uso real.
2. Manifest scope: censar TODOS los planos (apps + infra + system +
   flux-system + geocode + CronJobs). Lección 2026-11-25: un censo solo de
   `apps/` dio 6130m contra 11950m live — faltaban flux controllers 8×100m,
   kube-system, Longhorn instance-manager 1440m, nominatim 500m/3Gi y media
   nuevos (audiobookshelf/chaptarr/gost/komga/mylar3/romm). Excluir `artx3/`
   (árbol duplicado) o duplica el conteo.
3. Uso real (VictoriaMetrics, 48h estables antes de bajar requests):
   - CPU promedio: `avg_over_time(container_cpu_usage_seconds_total[48h])`
     o `rate(...[5m])` agregado por workload/namespace.
   - CPU p95: `quantile_over_time(0.95, ...[48h])`.
   - Memoria max: `max_over_time(container_memory_working_set_bytes[48h])`.
   - Requests declarados: `kube_pod_container_resource_requests{resource="cpu"}`.
   Regla hardware-limits.md: requests = promedio + 20% (redondear a tier);
   limits = p95 + 30%; memoria limits = max + 50%.
4. Elegir tier (Nano 50m/64Mi → Pequeño 200m/256Mi → Mediano 500m/512Mi →
   Grande 1000m/1024Mi → Máximo 4000m/14G solo nocturno). Los jobs del runner
   corren en el host vía podman (fuera del cgroup): el pod solo acota el
   daemon Go (~+50-100m por capacity extra), nunca reserva para jobs.
5. Detectar sobredimensionamiento: requests > 3× promedio 48h, o limits > 5×
   p95, o workload Pequeño declarado como Mediano sin p95 que lo sostenga.
   Caso librarr 2026-11-25: 500m/512Mi Mediano en Pending por requests
   globales 11950m, no por su propio uso — la cura es bajar el total, no
   subirle el tier. PVC WFFC solo aplica a `/config` (longhorn-strict-local);
   el dataset media es Immediate — no culpar al storage del Pending.

## DaemonSets — dimensión aparte, no usar la tabla de apps

cilium-agent, cilium-envoy, node-exporter, otel-collector, velero node-agent,
longhorn instance-manager: request = reposo sostenido, limit absorbe pico.
Si el limit es muy ajustado el agente se reinicia justo en el incidente.

## Contrato obligatorio (hardware-limits.md § Integración con GitOps)

Todo `resources:` lleva comentario citando el doc + % del budget:

```yaml
resources:
  requests:
    cpu: 200m   # Ver docs/conventions/hardware-limits.md: carga pequeña, 2.5% de CPU disponible
    memory: 256Mi # Ver docs/conventions/hardware-limits.md: <1% de RAM disponible
```

Sin comentario = tier injustificado = el gate falla.

## Gate CI (el script falla; el cableado CI gradúa SIGNAL → GATE)

- Total requests manifests (replicas contadas, CronJobs excluidos del
  steady-state pero reportados) > 7000m CPU o > 24Gi → FAIL.
- Workload sin `resources.requests` declarado → FAIL (excepción: Job/CronJob
  efímero documentado, DaemonSet con sección propia).
- Tier sin comentario hardware-limits.md → FAIL (tier injustificado).
- Generado, no editado a mano: el snapshot se regenera con el script (patrón
  `--check`), se corrigen los manifiestos y se re-ejecuta.
- Cableado: SIGNAL primero (doctrina del repo — un gate nuevo no bloquea
  ningún PR hasta probar estable en CI), promoción a GATE cuando el árbol
  cumpla (`--gate` exit 0) tras los PRs chicos por workload. El script ya
  falla correctamente; lo que gradúa es el job, no la regla.

## Method honesty

Manifest→md cluster-wide no tiene precedente exacto (piloto VM-plane sí);
kube-capacity es la tabla live más cercana (runtime, no manifiestos);
OpenCost/Kubecost se juzgaron TOO HEAVY para un nodo. Decirlo, no sobrerreclamar.
