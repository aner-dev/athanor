# Un ack es una decisión, no un control

## Contexto

Sumamos un acknowledgement interactivo por cada token de Forgejo minteado
(ADR-111 D2): el agente imprime el pedido exacto con un nonce derivado de sus
argumentos, el humano dice que sí, y el pedido más la confirmación quedan en el
Log del plan que comanda la sesión.

La intención era buena: que ningún mint pase sin un humano que lo haya visto.
El riesgo apareció después, en cómo lo nombramos.

## La sorpresa

Es tentador llamar a eso un control de SEGURIDAD, y cada frase que lo llama
enforcement está mal. El ack es una decisión humana registrada en la sesión. No
puede frenar a un caller que lo ignore. Los límites reales son tres y son
mecánicos: el techo de scopes por cuenta parseado de
`scripts/host-mint.manifest` (deny by default), el gate de `BAO_TOKEN` (sin
unlock del vault no hay mint), y la línea de auditoría con el id del token que
después `host:revoke` borra.

El nonce compra ESPECIFICIDAD, no enforcement: es el sha256 de
cuenta+scopes+propósito, así un pedido cambiado no puede colgarse de un sí
anterior. Pero no puede volver memorable un sí.

## Qué hacer la próxima vez

- Cuando agregues un paso human-in-the-loop, escribí enseguida qué frase del
  doc sería mentira si el humano estuviera dormido, y redactá el doc alrededor
  de los controles mecánicos. El ack va en la columna "decision trail".
- Si no podés señalar el control en un archivo o en un exit code, es una
  ceremonia. Nombralo como tal y no le cargues expectativas de seguridad.
- Revisá cada tanto las frases que dicen "esto lo impide": si el sujeto de la
  frase es el ack y no el manifest, el gate o la auditoría, reescribila.
