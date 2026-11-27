# T1-T2 handoff — intento de fault en disposable-full (eyección parcial, bloqueada)

## Lo probado (verde, con evidencia)
- `mise run k3d:up` PASS en socket rootful (`/run/podman-rootful/podman.sock`, OpenRC
  `podman-rootful-k3d` iniciado por el dueño): prereqs kernel/BPF/cgroup2 OK, cluster
  `feat-cilium-envoy-ejection` creado, kubeconfig dedicada
  `.k3d-feat-cilium-envoy-ejection.kubeconfig` (nunca contexto default).
- `cilium status --wait` PASS: cilium 1/1, cilium-envoy 1/1, operator 1/1, chart 1.20.4
  (paridad con el pin vivo).
- `svc/cilium-envoy:9964` presente en k3d; `count(envoy_cluster_upstream)` = **836 series**;
  clusters `ingress-cluster` + `ingress-cluster-tls` existen por defecto → las 4 reglas
  matchean nombres de cluster reales (no hay que inventar topología).
- Teardown `mise run k3d:down` ejecutado: cluster propio eliminado y verificado
  (`k3d cluster list` ya no lo lista; queda un stale `fix-gateway-envoy-repair 0/1` de otra
  sesión, NO tocado por ser ajeno).

## Lo bloqueado (con causa exacta, no reintentar a ciegas)
- La ruta Gateway murió en el controller: `cilium upgrade --set gatewayAPI.enabled=true`
  (sin `--reuse-values`: con reuse falla el schema en `/endpointPolicyUpdateTimeoutDuration`)
  deja `enable-gateway-api: "true"` en `cilium-config`, CRDs estándar v1.2.0 aplicadas,
  GatewayClass `cilium` creada manual (path documentado), Gateway + HTTPRoute + backend
  nginx creados — pero GatewayClass queda `Accepted Unknown / Waiting for controller` y el
  operator no emite UNA línea de gateway en logs (ni operator ni agent tienen args gateway;
  el operator va sin args, todo por ConfigMap). Causa raíz desconocida: el controller no
  arranca pese al flag. Repro: re-correr `k3d:up`, aplicar CRDs v1.2.0, crear la
  GatewayClass y `kubectl describe gatewayclass cilium`.
- Sin data path L7 (ni Gateway ni ingress controller habilitado) no hay tráfico por Envoy:
  `ingress-cluster` existe pero idle; sin series con tráfico, `rate[3m]` es vacío y ninguna
  regla puede pasar a pending. El firing real + entrega a ntfy quedan NO probados.
- Próximo experimento (receta): habilitar ingress controller (`ingressController.enabled=true`
  + restart) y rutar por nodeIP del k3d, O depurar el gateway controller idle; luego backend
  sano → tráfico 200 por 2 min (baseline) → `scale deploy/backend --replicas=0` + curl loop
  7 min → muestrear `envoy_cluster_upstream_cx_none_healthy` cada 30 s, computar rate 3m
  continuo >5 min (emula `for:5m`) y comparar contra `>0` / `>0.005`.

## T3 calibración (honesto)
- Umbrales (`>0` none_healthy, `>0.005` 5xx/connect_fail, `for:5m`, ventana 3m) siguen
  **calibrados por razonamiento, NO por medición**. No se mueve un número sin datos de
  disparo. La receta de arriba es lo que los calibra.

## T4 clase de 1 minuto (opciones para el dueño, sin elegir)
- (a) Solo panel: ruido 0; el próximo evento de 1 min no pagina (solo visible en dashboard).
- (b) Regla record-only (sin receiver): ruido 0 notificaciones; deja anotación consultable;
  costo = mantener una regla más.
- (c) Bajar ventana/for: pagina en CADA `rollout restart ds/cilium` (~60 s de burst EDS):
  ruido ≈ 1 falso paging por rollout (los rollouts son manuales e infrecuentes, pero cada
  uno es una falsa alarma).
- Costos acotados por razonamiento, no medidos (sin datos de disparo no hay medición honesta).

## Siguiente
- T5 dashboard (queries exactas = las expr de las reglas + heartbeat `up`) y puntero
  runbook en gateway-upstream-triage; T6 PR. El firing e2e queda como follow-up con la
  receta de arriba o fault ceremonial en vivo (ADR-115, decisión del dueño).
