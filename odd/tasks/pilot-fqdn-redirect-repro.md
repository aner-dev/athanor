Lane `pilot/fqdn-redirect-repro` — reproducir el blackhole FQDN en K3D descartable y decidir fix-path vs parked.

Scope: time-boxed, report-only. Cluster K3D efímero con el pin de Cilium de prod, CNP sintética `toFQDNs` + `rules.dns` de prueba, probe pod, y medición received/cache/hand-off. Nada del clúster vivo. `lane: k3d-disposable-scoped` (bootstrap Flux salteado a propósito: repro sintético, no validación de slice; isolation model + teardown agent-owned según skill k3d-local-dev §6).

## Specs

S1: "quizás inclusive spinear up un K3D clúster y crear un DNS rule de test y replicar o reproducir el issue de vuelta para ver si el caché se fixea o no se llena, y posterior a eso, no deberíamos crear un análisis deeply para un ODD de configuración y fixing the data path, ya que el consumidor del Redirect está roto."
S2: "K3D flow ya esta able de ser hecho, estas autorizado."
S3: "ejecutá y abrí todo"

## Tasks

- T1 lane + tracker commit #1 — cubre S3 — route: parent inline — commit: pendiente
- T2 k3d repro: Cilium prod-pin + CNP sintética rules.dns + probe; medir received/cache/hand-off — cubre S1 — route: subagent `gentle-ai-worker`, surface: `odd/pilot-fqdn-redirect-repro/` — commit: pendiente
- T3 bundle upstream + veredicto (fix-path vs parked) — cubre S1 — route: parent synthesis desde evidencia T2 — commit: pendiente

## Log

- L1 (2026-11-25, pedido verbatim): "Ok, la verdad que el Watch Dog Script me parece espectacular y muy funcional. Pero inclusive podríamos extender su funcionalidad para que cubra todo el reporte y observability que está haciendo de Cilium y Cube System relacionado. Es decir, quizá extenderlo a incluso a Core DNS y demás. No quiero crear un monstruo innecesariamente y hacer over engineering. Simplemente quiero analizar si podemos explotar un poco más del juego de su potencialidad. Que actualmente está siendo implementado óptimamente." + "K3D flow ya esta able de ser hecho, estas autorizado. ejecutá y abrí todo"
- L2 autorización + scoping (2026-11-25): humano levantó `podman-rootful-k3d` y autorizó el flow K3D; teardown del cluster agent-owned según skill §6 (a/b/c). Cilium version parity contra `infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml` la verifica T2 antes de instalar. Sin SOPS/flux bootstrap: el repro no toca secretos ni ramas.
