# Leer las marcas (skb->mark) de Cilium en una línea

## Contexto

Un proceso ajeno (`cilium-envoy`, corriendo con `hostNetwork: true`) no lograba completar
conexiones TCP hacia pods. Desde afuera: sin drops, sin errores, sin nada. La pregunta era
"¿quién falla, hacia dónde, y con qué marca?".

## La sorpresa

**`ss -tnpe` contesta las tres preguntas en una línea**, incluida la marca:

```
SYN-SENT 0 1 10.42.61.59:59466  10.42.67.252:3000
users:(("cilium-envoy",pid=14323,fd=54))
fwmark:0x80b00 cgroup:/kubepods/burstable/pod6d909bd4-.../597a...
```

Y esa marca, que parece un número opaco, es un contrato documentado. Cilium la parte en campos:

```
0x80b00  =  0x8 0000  |  0b00
             ─────┬────    ──┬─
          identidad 8    magic del proxy
          (reserved:      (rol del paquete)
           ingress)
```

- **Identidad** (16 bits altos): quién es el par en el modelo de política.
- **Magic** (4 bits, máscara `0xf00`): `0x0200` proxy-ingress, `0x0a00` proxy-egress,
  `0x0b00` = egress + "llevo identidad".

El salto conceptual que faltaba: **la marca no es un detalle, es una decisión de ruteo**. Para
cada magic, Cilium instala una `ip rule` que manda el paquete a una tabla distinta. Leer la
marca y traducirla con el FIB son dos comandos:

```sh
ip route get <destino> mark 0x80b00
```

En este nodo eso mostró la asimetría que era la causa raíz:

```
mark 0x0      -> local ... dev lo table local        # entrega local
mark 0x80000  -> local ... dev lo table local        # entrega local
mark 0x80b00  -> local ... dev lo table local        # entrega local
mark 0xa00    -> dev cilium_host table 2005          # SE REENVÍA  ← acá moría el reply
```

## Qué hacer la próxima vez

- Ante un fallo de conexión de un proceso ajeno, empezar por `ss -tnpe | grep <ip>`: da dueño,
  pid, cgroup y `fwmark` sin root y sin capturas.
- Traducir la marca a ruteo con `ip route get <dst> mark <M>` antes de teorizar sobre política.
- Ojo con un efecto colateral útil: un socket de host con `SO_MARK 0x200` da `ENETUNREACH`
  inmediato, porque la regla `0x200/0xf00 → tabla 2004` apunta a una tabla que solo contiene
  `local default dev lo` (válida para entrega entrante, inservible para salida). Buen test de
  sanidad de las reglas.
- Reproducir con `SO_MARK` desde un socket propio **no siempre reproduce**: el proxy del gateway
  además usa `IP_TRANSPARENT` y bind de dirección de origen. Si el socket de prueba funciona con
  todas las marcas y el del proxy no, la diferencia restante está en las opciones de socket, no
  en la marca sola.
