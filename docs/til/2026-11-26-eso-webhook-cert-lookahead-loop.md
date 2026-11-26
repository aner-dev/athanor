# El lookahead del cert tiene que caber dentro de duración menos renewBefore

## Contexto

El webhook de external-secrets reiniciaba cada 5 minutos con exit 0
(673 restarts en 3 días). El log anterior decía `certs are not valid at now +
lookahead, triggering shutdown`, con `certLookahead: 2160h0m0s` — el default
del chart cuando `webhook.lookaheadInterval` queda vacío — contra un serving
leaf de ≤30 días (rol `k8s-webhooks`: `ttl` 24h, `max_ttl` 30d).

## Sorpresa

Ningún renewal podía parar el loop: con lookahead de 90 días, `now + 90d`
siempre supera un leaf de 30 días, así que el check falla en CADA ciclo y el
proceso elige salir (no es un crash — por eso no hay stack trace ni OOM).
El fix no es "renovar el cert" sino achicar el lookahead: `168h`, que entra
dentro de la ventana de renew (`duration/3 = 10d`, renewal 2026-12-05), así un
renewal sano nunca lo dispara y uno fallido reinicia el pod DE FORMA RUIDOSA
(en vez de loop silencioso) y pagea la alerta dedicada.

## La próxima vez

Regla de anidado para cualquier consumidor con lookahead: `lookahead <
duration − renewBefore`, verificada contra el `max_ttl` del rol — no contra lo
pedido. Referencia normativa: `docs/conventions/certificate-authority-classes.md`
§3. Evidencia completa: `odd/tasks/extra-fallout.md` T2, PR #1018.
