# T1-T2-T3 handoff — eyección viva 2026-11-11 (firing real + hallazgo blackhole)

## T1: FIRING PROBADO (ConnectFail)
- Blanco: `envoy-repro/deploy/echo` (hashicorp/http-echo:1.0, 1/1, escuchando :8080).
  Hallazgo previo: el backend YA estaba roto — directo al Service: **200 en 12 ms**;
  vía Gateway: **503 en 5.0 s**, `cx_connect_fail` subiendo 1:1 por request.
  Arco aislado por efecto: pierna Envoy→pod (el backend está sano). Cero mutación:
  nadie rompió ni restauró nada.
- Tráfico controlado: 65 requests secuenciales vía `internal-gateway` (.241),
  17:05:27→17:13:03 UTC, 65/65 fallidos.
- Contadores cluster `kube-system/cilium-gateway-internal-gateway/envoy-repro_echo_8080`
  (nota: el nombre real lleva `-gateway`, el regex `.*/cilium-gateway-.*` matchea igual):
  BASE 17:05:35 `connect_fail=5, total=5, none_healthy=0, rq_timeout=0, 5xx=0`;
  FIN 17:13:06 `connect_fail=69, total=69`, resto en 0.
- Tasa medida: 64 eventos / 451 s ≈ **0.14 req/s = 28× el umbral 0.005**.
- `CiliumGatewayUpstreamConnectFail`: **state=firing**, value 0.1388889,
  activeAt 17:04:30Z (el pending arrancó con mis probes de baseline — 2-3 eventos
  dispersos ya superan 0.005 en ventana 3m — y el loop sostenido completó el `for:5m`;
  así opera el diseño: lo disperso arranca pending, solo lo sostenido pagina).
- Ventana 3m < for 5m se comportó como diseñado. `none_healthy`/`rq_timeout`/`rq_5xx`
  en 0 durante un evento puro connect-fail: sin cross-talk (evidencia negativa real).

## T2: HALLAZGO — el ruteo caía a blackhole (root cause + fix)
- alertmanager (`vmalertmanager`, API): nuestra alerta → receivers `blackhole`,
  startsAt 17:09:30Z. Ruta 2 (alertgroup=networking → ntfy-system) comprobada sana
  en vivo: `VictoriaMetricsVMSingleStorageSlow` → `...-ntfy-system` OK.
- Causa (labels reales del alert disparado): `alertgroup: "cilium.envoy.upstream.rules"`
  (VM inyecta el NOMBRE del grupo) + `exported_alertgroup: "networking"` (nuestro label
  de grupo, renombrado con prefijo). La ruta 2 nunca puede matchar: blackhole por default.
  Prueba de que los labels DE alerta sí pasan: `severity: warning` y `job` intactos.
- Fix (este branch): `alertgroup: networking` a NIVEL DE ALERTA en las 4 reglas +
  nota en el header del archivo. `check-vmrules` 126 rules 0 NEW; L2/L3 scoped PASS.
- Re-prueba pendiente (post-merge, Flux solo reconcilia main): mismo loop → esperar
  receiver `ntfy-system` + captura en `athanor-system`.
- Colateral medido: la regla vieja `CiliumEnvoy5xxRateHigh` (grupo dormant) también
  disparó con mis 503 downstream (startsAt 17:10) → blackhole (sin alertgroup; preexistente,
  fuera de scope, no se toca). ~30 alertas Down→blackhole activas desde las 11:xx son
  postura preexistente, fuera de scope.

## T3: calibración con números (cerrada)
- `> 0.005` + `for:5m`: SE QUEDAN. 0.14 sostenido pagina; 2-3 eventos dispersos arrancan
  pending sin paginar. Margen 28× sobre el evento real. `none_healthy > 0` y `> 0.005` de
  5xx/connect_fail para sus arcos siguen por razonamiento (este evento no los ejercitó).
