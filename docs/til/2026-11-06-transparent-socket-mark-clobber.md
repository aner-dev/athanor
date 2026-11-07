# El reply moría por el source, no por el destino

## Contexto

2026-11-06, primer reboot después del fix de proxy-return: todas las rutas del Gateway volvieron a
`503` a los 5.0 segundos, con la regla `ip rule` del fix presente y primera. El socket de
`cilium-envoy` quedaba en `SYN-SENT` hacia el pod, el pod contestaba (`SYN_RECV` en su
`/proc/net/tcp6`) y el `SYN-ACK` moría en el host. `cilium-dbg monitor` no mostraba drops,
`/proc/net/snmp` no movía ni un contador de error, y `filter INPUT` no tenía ninguna regla capaz de
descartarlo.

## La sorpresa

El `SYN-ACK` **sí** llegaba a `mangle INPUT`… salvo cuando el socket de Envoy estaba vivo. Un LOG
insertado en la posición 1 de `mangle PREROUTING` y otro al final de la misma cadena (appendeado)
mostraron el mark cambiando entre los dos puntos:

```
PRE   (pos 1, antes de CILIUM_PRE_mangle)  MARK=0x35550f01
PRE2  (al final de la cadena)              MARK=0x80200      ← y no hay INPUT nunca más
```

La cadena causal, toda medida:

1. El socket upstream de `cilium-envoy` es **`IP_TRANSPARENT`**.
2. La regla de Cilium `-m socket --transparent ... -j MARK --set-xmark 0x200/0xffffffff`
   (comentada *"any->pod redirect proxied traffic to host proxy"*) matchea **mientras el socket
   transparente existe** y pisa el mark.
3. El `CONNMARK --restore-mark --nfmask 0xff0000` siguiente re-OR-ea los bits 16-23 del connmark
   (`0x08`, de `0x80b00 & 0xff0000`) → mark final `0x80200`.
4. `ip rule` prio 9 `fwmark 0x200/0xf00 lookup 2004` → tabla 2004 = sólo `local default dev lo`.
5. `fib_validate_source` resuelve el **source** (la IP del pod) con el **mismo mark**:
   `local` en vez de `unicast` → `-EINVAL` → **martian source** → drop silencioso.

Por eso el patrón era "N logs PRE sin POST mientras el socket vive + 1 completo cuando ya murió":
sin socket no hay match, no hay clobber y el packet se entrega.

## El instrumento que faltaba

`/proc/net/stat/rt_cache`, columna **`in_martian_src`**, es world-readable y cuenta exactamente esto.
Delta sobre un probe controlado: **+5 martians para 5 paquetes perdidos, 1:1**. Ningún contador de
`/proc/net/snmp` lo mostraba: los martians por política de source no caen en el MIB de snmp.

## El gatillo que no era Cilium

El mark reescrito solo no mata nada: un socket plano con `SO_MARK=0x80b00` se
entrega sin problema. Y la transparencia sola tampoco: con la guarda puesta, el
mismo socket transparente establece. El drop necesita las dos cosas, y la
segunda no la pone Cilium.

`fib_validate_source` solo consulta el mark si `src_valid_mark` está activo. En
este nodo `net.ipv4.conf.all.src_valid_mark=1` mientras **todos** los
devices (incluido el veth del pod) reportan `0` — y el mark se consulta igual:
en este kernel gobierna el valor de `all`, no el por-device. Por eso los reads
por-device parecían inocentes y costaron una hora de duda.

¿Quién lo pone en 1? **No Cilium**: no hay ningún path en su código que lo
escriba (verificado con grep case-insensitive en `*.go` sin vendor y en
`pkg/datapath/linux/sysctl` sobre el clon de main). Lo pone **Tailscale**:
`tailscaled` 1.104.1 contiene el string `src_valid_mark`, y Tailscale documenta
requerir `net.ipv4.conf.all.src_valid_mark=1`.

El A/B que lo pincha, con la guarda removida para que el clobber ocurra en
ambas patas (misma ruta, source, `SO_MARK`, sport fijo, transparente):

| `conf/all/src_valid_mark` | socket | resultado | `in_martian_src` |
|---|---|---|---|
| `1` (lo pone Tailscale) | transparente | timeout | +4 |
| `0` | transparente | establece | 0 |

El mark clobbeado es idéntico en ambas (`PRE2 MARK=0x80200`); lo único que
cambia es si el kernel lo consulta al validar el source. Regla de convivencia
para el futuro RSS: **Cilium + Tailscale en el mismo nodo = Gateway L7 caído**
— y el culpable no es ninguno de los dos por separado, es la combinación.

## Reproducirlo sin el proxy

Doce líneas de Python contra el pod, con puerto de origen fijo para que el reply caiga bajo los
logs, `SO_MARK` = el mark de Envoy y `IP_TRANSPARENT` como única variable:

```python
s.setsockopt(socket.IPPROTO_IP, 19, 1)        # IP_TRANSPARENT
s.setsockopt(socket.SOL_SOCKET, 36, 0x80b00)  # SO_MARK, el del SYN de Envoy
s.bind(("", sport)); s.connect((pod, 3000))
```

Transparente ⇒ timeout y `in_martian_src +N`. Plano ⇒ establece. El bug del proxy queda reproducido
sin el proxy, que es lo que vuelve la evidencia accionable aguas arriba.

## Qué hacer la próxima vez

1. Antes de creer en routing, mirá `in_martian_src` en `/proc/net/stat/rt_cache`.
2. Para saber dónde muere un skb entre hooks, un LOG en la posición 1 **y** otro appendeado a la
   misma cadena: el de la posición 1 no ve lo que hace la cadena.
3. Si el mark cambia entre dos hooks, buscá quién lo escribe: `iptables -t mangle -S <cadena>`.
4. El A/B correcto es un socket propio con el mark del sospechoso y **una** propiedad distinta.
5. Si el drop depende de un sysctl, buscá **quién lo escribe**, no solo quién
   lo lee. Ni Cilium ni tu config son los únicos habitantes del nodo: acá era
   el binario de Tailscale (`strings tailscaled | grep src_valid_mark`), no un
   archivo de config. Un `grep -rn` en `/etc/sysctl.d/` que da vacío no es
   "nadie lo setea".
6. Guarda que lo arregla (estrecha, reversible):
   `iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN` — un paquete
   que ya trae magic de identidad de Cilium no debe reescribirse. Cilium excluye `0xe00/0xf00` y
   `0x800/0xf00` en esa regla, pero no `0x0f00`.

## Las trampas que costaron tres conclusiones falsas

- `ip route get <dst> mark <M>` sin `from` responde el caso de tráfico local; con `from` devuelve
  `Network is unreachable` para marcas cuyos paquetes **sí** se entregan. No sirve como medición del
  FIB de un paquete de entrada. Me hizo exonerar el mark dos veces y proponer un fix que era un
  no-op.
- Un contador en cero no prueba ausencia de drop si el drop no está en ese contador. Miré
  `/proc/net/snmp` durante media sesión con los martians subiendo en `/proc/net/stat/rt_cache`.
- Un socket que "tiene el mismo mark" no es el mismo socket: la diferencia era la transparencia.
