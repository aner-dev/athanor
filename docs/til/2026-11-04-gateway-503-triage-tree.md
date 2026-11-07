# Gateway 503 — árbol de triaje antes de tocar nada

## Contexto

Todos los hostnames de `*.athanor.local` devolvían `503`. En algún momento el síntoma cambió a
`000000` (`curl` sin respuesta) y el reporte fue "el listener `:443` se cayó". Se estaba a punto
de empezar por el listener — que estaba perfectamente vivo.

## La sorpresa

**Un `503` y un `000` no dicen casi nada por sí solos, pero `curl` al VIP sin SNI los separa en
dos milisegundos:**

```sh
curl -k -s -o /dev/null -w '%{http_code} %{time_total}\n' https://<VIP>/
```

- `404` en ~2 ms ⇒ el listener **está vivo**, TLS termina, Envoy responde. El problema es
  **upstream**.
- Timeout/`000` ⇒ recién ahí el listener o la ruta son sospechosos.

En este incidente ese `404` movió todo el diagnóstico al upstream y evitó una hora de buscar un
listener que nunca estuvo caído.

El otro separador barato es el tiempo: **un 503 exactamente a 5.0s** es una firma. Es el
`connect_timeout` de Envoy, no un rechazo ni una política. Un 503 inmediato (<1s) es otra cosa
(sin endpoints, connect rechazado, eject de pending).

## Qué hacer la próxima vez

Orden, de más barato a más caro:

1. `curl` al VIP **sin SNI** → ¿listener vivo?
2. `curl` con SNI al hostname → ¿503 de 5s, 503 rápido, o 000?
3. `ss -tnpe | grep <pod-ip>` → ¿quién conecta y con qué `fwmark`?
4. `ip route get <dst> mark <M>` → ¿qué implica esa marca?
5. Delta de contadores del kernel (idle vs fallo) → ¿llegó al stack TCP?
6. `cilium-dbg monitor --type drop` → ¿política?
7. `tracepoint:skb:kfree_skb` → ¿dónde murió?
8. `cilium-dbg envoy admin clusters` → `cx_connect_fail` vs `rq_success`.

Tres trampas concretas de este incidente:

- **"El pod está sano" no implica "el camino está sano".** Los probes de kubelet (pod 1/1, cero
  restarts), el direct-to-pod (`200` en 0.8 ms) y pod→pod (runner hablando con Forgejo) estaban
  todos verdes. La pierna rota era host-netns → pod, que ninguno de esos tres ejercita.
- **"No hubo cambios" no significa "no cambió nada".** Las `ip rule` son estado de runtime;
  un reboot las reordena sin tocar un solo archivo de configuración.
- **Verificar con conexiones nuevas.** Un proxy con pooling puede devolver `200` desde una
  conexión upstream que sobrevivió al problema. Forzar una conexión nueva y confirmarla con
  `upstream_cx_total` antes de declarar verde.
