# HAProxy en la VPS: guía humana (español)

> Para qué existe este documento: que entiendas de punta a punta por qué
> la VPS lleva HAProxy, qué hace y qué NO hace, antes de pagarla.
> El runbook ejecutable vive en `docs/guides/post-vps-headscale-operations.md`;
> esto es la explicación, no las órdenes.

## El problema en una frase

Tu celu habla con headscale con un handshake especial (`POST /ts2021` con
header `Upgrade: tailscale-control-protocol`, sin ALPN). Todo lo que en el
camino **entienda HTTP** puede romper ese header — y hoy hay dos rompiéndolo
en serie: el tunnel de Cloudflare y el Envoy de Cilium. Resultado: 403,
cero logs en headscale, celu girando.

## La idea en un dibujo

```
HOY (roto):
celu ──TLS──▶ CF edge ──tunnel──▶ Envoy ──▶ :8080 headscale casa
               (strip ①)         (403 ②)      nunca llega

FUTURO (anda):
celu ──TLS──▶ HAProxy :443 (VPS) ──bytes──▶ headscale :8443 (misma VPS)
              (no mira HTTP)       (termina TLS él)
```

HAProxy acá no es un "reverse proxy" clásico: no parsea HTTP, no decide
por headers, no pone cert. Es un **pasamanos TCP**: lo que entra por el
443 sale idéntico del otro lado. Como no entiende HTTP, es *imposible*
que rompa el header. Esa es toda la magia.

## Qué hace y qué NO hace

| Hace | NO hace |
|---|---|
| Pasa bytes 443 → headscale | Terminar TLS (no tiene cert) |
| Escuchar un solo puerto público | Ver hostnames, rutas, SNI (hoy) |
| Nada más | Loguear conexiones (apagado a propósito) |
| — | Agregar `X-Forwarded-*` ni PROXY protocol |

Mañana, cuando la VPS aloje más cosas, el mismo HAProxy puede rutear por
SNI, chequear salud de backends y exponer métricas — sin cambiar de motor.
Por eso ganó contra realm (que es más liviano pero no crece).

## Las 5 reglas de seguridad (memorizate estas)

1. **La VPS tiene IP pública propia.** Ahí está todo el ROI: el SYN de tu
   celu llega. En casa, atrás de CGNAT, el SYN moría en el ISP.
2. **DNS gris, nunca nube naranja.** `vpn.athanor.fyi` apunta directo a la
   IP de la VPS. Si lo proxemás por CF, reintroducís al que strippea.
3. **Headscale termina TLS, no HAProxy.** El secreto vive en un solo lugar
   y el handshake Noise sigue end-to-end.
4. **Cero logs de conexiones.** Un log con IPs es un registro de
   identificación. Contadores sí, líneas por conexión no.
5. **Firewall: negar todo, abrir 443/TCP.** SSH solo con key, un solo
   usuario, sin password ni root.

## Qué pasa el día del corte (resumen, sin comandos)

1. Comprás la VPS (1 vCPU/1 GB sobra) con IPv4 pública.
2. Instalás headscale + HAProxy con material fresco (la DB no se copia).
3. Cambiás el DNS a la IP de la VPS (gris).
4. Re-enrolás cada nodo una vez (celu, PC, laptop) — la identidad vive
   del lado del servidor, no se migra.
5. Probás desde la calle: estado, ping, salida a internet con IP de la VPS.
6. Recién ahí apagás los bypasses de casa (forward, `:244`, keys viejas).

## Preguntas que ya me hiciste (y sus respuestas cortas)

- **¿Privoxy sirve?** No, es otro lane: proxy L7 de *salida* para los
  arrs, filtra y agrega headers. Para entrada es lo opuesto a lo que
  necesitás.
- **¿Otro proxy L7 en casa arregla algo?** No: sin IP pública, ningún
  proxy casero recibe nada de la calle.
- **¿Y el issue a Cilium?** Sigue en draft, esperando tu "publicá".
  Es el fix de largo plazo para que el Gateway genere `upgrade_types`
  custom; la VPS es el fix de hoy.

Si querés modo mentor socrático para defender cada decisión en voz alta,
pedilo y lo hacemos por pasos.
