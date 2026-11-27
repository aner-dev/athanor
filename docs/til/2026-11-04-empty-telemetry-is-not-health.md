# Telemetría vacía no es normalidad

## Contexto

Incidente del Gateway (2026-11-02 → 11-04): todas las rutas HTTPS devolvían `503` a los 5.0
segundos. Durante el diagnóstico se consultaron, en este orden, las tres fuentes que cualquiera
usaría:

- `cilium-dbg monitor --type drop` → **cero eventos** para el flujo.
- `iptables -t filter -L -v -n` (INPUT/FORWARD) y `-t mangle` → **vacías**, sin reglas de drop.
- Contadores TCP del kernel (`InErrs`, `InCsumErrors`, `AttemptFails`, `ListenDrops`), medidos
  como delta contra una ventana idle → **`+0`**.

Las tres dijeron "todo bien". El usuario no tenía servicio.

## La sorpresa

El paquete **no fue dropeado por nadie**: se lo llevó el ruteo. Cilium lo entregó al stack del
host (el monitor lo reportaba como `-> stack`, y era cierto), y ahí la `ip rule` por marca lo
mandó a una tabla de políticas cuya única ruta era `default via <cilium_host>`. El kernel lo
**reenvió** en lugar de entregarlo al socket que esperaba.

Un paquete que muere en policy routing no entra a ninguna cadena de netfilter donde se dropee,
así que no hay evento que emitir. La falla es **invisible por diseño** para las tres capas que
uno usa para diagnosticar. La única señal existente era un contador del proxy:
`upstream_cx_connect_fail == upstream_cx_total`, `+1` por request, sin reintentos.

## Qué hacer la próxima vez

- **Regla:** si el síntoma es "no pasa nada", la ausencia de eventos **no es evidencia de
  normalidad**. Es una pista de que el paquete murió fuera de los planos instrumentados — y el
  primer sospechoso es el ruteo por marca/política.
- La herramienta canónica para "¿dónde murió este skb?" es el tracepoint del kernel, no el
  agente:

  ```sh
  bpftrace -e 'tracepoint:skb:kfree_skb { printf("%s %d\n", args->location, args->reason); }'
  ```

  Imprime el símbolo del kernel donde se descartó el skb y el motivo. Se puede dejar corriendo
  con `dropwatch` o con un watcher que filtre por pod-CIDR.
- No confundir "el componente que debería reportar no reporta" con "no hay nada que reportar".
- Autocrítica concreta de este incidente: `skb:kfree_skb` se usó **después** de tres ciclos de
  knob equivocado. Era el ariete correcto desde la primera hora.
