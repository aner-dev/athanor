# T2 handoff — cadena completa probada post-#385 (firing → ntfy-system → webhook OK)

## Cadena medida, salto por salto (2026-11-11, loop5: 65 requests, 18:34→18:42 UTC)
1. **Contadores**: `connect_fail` +65 en el cluster
   `kube-system/cilium-gateway-internal-gateway/envoy-repro_echo_8080`; resto en 0.
2. **vmalert**: `CiliumGatewayUpstreamConnectFail` state=firing (regla con labels
   `{alertgroup: networking, job: cilium-envoy, severity: warning}` ya recargada).
3. **Alertmanager** (`/api/v2/alerts`): la alerta lleva
   `namespace: victoriametrics` → receivers **`victoriametrics-ntfy-channel-routing-ntfy-system`**
   (antes: `blackhole`; el cambio es el fix de #385, nada más).
4. **Webhook ntfy** (`/metrics` del alertmanager):
   `alertmanager_notifications_total{integration="webhook"} = 4`,
   `failed_total = 0` en las 5 razones, latencia p100 < 1 s.
   El POST al webhook fue aceptado por el servidor ntfy (receiver ntfy-system →
   topic `athanor-system` por config). Último salto (ntfy → teléfono) verificado a ojo
   por el dueño.

## Correcciones al registro previo (honestidad)
- El claim "ruta 2 verificada sana vía StorageSlow" (t1-t2-t3-live-fire.md) era una
  atribución errónea: StorageSlow llega a ntfy-system por el **default** de la ruta
  con gate, no por la ruta 2 — la ruta 2 (`alertgroup=~...`) está muerta para TODAS
  las alertas vmalert (vmalert adueña esa key). El fix correcto fue el gate
  (`namespace`), no el label `alertgroup`.
- El fix intermedio (per-alert `alertgroup`, #384) probado no-op en vivo (loops 3-4
  blackholearon igual) y revertido en #385.

## Cierre de aceptación del feature
- Al menos una regla disparó de verdad: SÍ (ConnectFail, 0.14 req/s medido, 3 loops).
- Notificación llegó a athanor-system: probado hasta webhook-aceptado (4/0);
  eyeball del dueño confirma el último salto.
- Umbrales con justificación medida: SÍ (T3).
- Clase 1-min decidida y ejecutada: SÍ, (b) record-only (T4).
