# El allow de agent communication vive en el emisor, no en el receptor — y es intencional

## Context

Usando comunicación entre agentes cada vez más, el `Allow for this session`
se volvió un impuesto: un click por contraparte por sesión, todos los días.
Pedí eliminar la barrera por completo — allow-all por default, sin cartelitos —
y abrí el upstream como lane A:
https://github.com/Gentleman-Programming/gentle-shell/issues/3290.

## Surprise

Tres cosas que voltean el modelo mental:

1. **El receptor ya no pide allow. Cero.** El listener mete el mensaje directo
   con `pi.sendMessage(..., triggerTurn:true)` — sin grants, sin select. El
   propio código lo marca como el único punto donde *enchufarían* una política
   de admisión del lado receptor (#1518). Lo que se siente como "ir a los N
   receptores a dar allow" son N prompts apilados **en el tab emisor**, uno por
   recipiente (`lib/session-messaging-grants.ts:93`, fail-closed `:81-83`,
   atajo por grant `:84`).
2. **YOLO no lo cubre, a propósito.** `docs/permission-modes.md:55-56` y
   `docs/yolo-mode.md:28,54`: ask_user, provider consent y opaque-tokens nunca
   se auto-responden. #1730 (persistent YOLO, NOT_PLANNED) y #1602 lo fijan:
   autonomía session-scoped, muere con reload, los hijos no heredan. #2929 sí
   dejó `Always allow` persistido para comandos, nunca para messaging.
3. **El modelo no puede escribir ese permiso.** Intentar tocar la config de
   permisos devuelve `Permission configuration is human-controlled. Use the
   mode settings UI; model tools cannot change it.` No hay flag escondido;
   sacarlo requiere forkear el instalado versionado — que se pisa en cada
   update y te convierte en maintainer del boundary de seguridad. Por eso el
   #3290 pide opt-in default-off con expiración/revocación, no allow-all.

Bonus: #1466 explica el peor síntoma — dos envíos en paralelo muestran un
solo prompt y el otro se bloquea invisible 7-16 minutos. `authorize()` no tiene
timeout ni cola.

## What to do next time

- Un `Allow for this session` por recipiente cubre todos los envíos posteriores
  a ese recipiente en esa sesión. Agrupá por pocos pares, no fan-out a N.
- No forkees ni crees `gs2` como driver diario; si lo probás, que sea
  descartable con un solo commit default-off y se archiva cuando #3290 se
  resuelva.
- Seguir en: #1364 (shipped), #1466 (cola invisible), #1518 (falta admisión
  receptora), #1730 (rechazo a persistente global), #2929 (precedente
  Always para comandos). Sin cambios en gentle-shell local.
