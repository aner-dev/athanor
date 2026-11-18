# YouTube egress: privacidad, rate-limiting y por qué el default es directo

Status: verdict alcanzado 2026-11-18. Veredicto: **egress directo con IP residencial por default**; proxy vía gluetun como modo opt-in post-compra; Tor explícitamente no recomendado. Revisar si YouTube empieza a desafiar la IP residencial (429/login-wall sostenidos).

## Contexto

El lane `youtube-vendor` descarga con `ytdl-sub dl` (one-shot, corre-termina, no es un servicio) contra YouTube/`googlevideo` por 443/TCP. La pregunta era si apuntarlo a un proxy HTTP (del cluster, Tor, VPN) para ganar anonimato/privacidad/rate-limiting. Respuesta corta: para YouTube, proxear **empeora** las tres cosas que importan, salvo un caso puntual (ocultar destino al ISP).

## Inventario verificado (no asumido)

- **Sí hay forward-proxy, con scope acotado**: `apps/media/gost` (`ginuerzh/gost:2.12.0`, HTTP CONNECT `:8888` + SOCKS5 `:1080`, PRs #541/#556/#562) existe para metadata arr como bypass del FQDN-cache mute (TIL 2026-11-16). Egresa por la misma IP residencial del nodo: rutear `ytdl-sub` por ahí suma un hop sin ganar anonimato ni tasa de éxito. No hay tinyproxy/squid/privoxy dedicados, ni hace falta uno.
- **gluetun existe solo en el plano torrent** (qbittorrent/slskd lo referencian) y **sin credenciales compradas**: corre en modo firewall bloqueante (kill-switch). Su HTTP-proxy integrado no está disponible hasta comprar VPN.
- **HAProxy es edge inbound** (balanceo/terminación hacia adentro), no un forward-proxy de egress: no sirve para este caso aunque exista en el cluster.
- **Tor no corre en el cluster**. Se asume workstation-side; de todos modos queda descartado abajo por motivos propios.
- **yt-dlp soporta proxy sin depender de ytdl-sub**: `--proxy` (HTTP/HTTPS/SOCKS) verificado en el help local, y honra `HTTP_PROXY`/`HTTPS_PROXY`/`ALL_PROXY` por entorno. El Job futuro no necesita ningún flag de ytdl-sub para proxearse: alcanza con variables de entorno.

## Realidad YouTube vs. tipo de IP (esto decide todo)

Ordenado por tasa de éxito real contra googlevideo:

1. **IP residencial propia (la del homelab) — mejor.** Es indistinguible del consumo normal del hogar. YouTube casi nunca la desafía.
2. **IP compartida de VPN comercial — peor.** Miles de usuarios por IP, score de abuso alto: throttling, "sign in to confirm", PO-token challenges. Pagás para que te vaya peor.
3. **Salida Tor — la peor.** Exits masivamente blacklisteadas (429 casi garantizado), latencia y throughput incompatibles con archivos multi-GB, y circuitos que cambian a mitad de descarga.

Conclusión incómoda pero firme: **proxear para "mejorar rate-limiting" es al revés**. El proxy ayuda contra el ISP, nunca contra YouTube.

## Modelo de amenaza honesto

¿De quién nos escondemos?

- **Del ISP** (que vea SNI/IPs de googlevideo): VPN o Tor sí ocultan el destino. Es el único caso donde proxear gana algo.
- **De Google**: la IP hogareña ya está asociada al consumo normal de YouTube del hogar; que además descargue 3 audiolibros no agrega exposición relevante. Ganancia marginal ≈ 0.

Si la prioridad es ocultar el destino al ISP, se acepta pagar peor tasa de éxito (opción B). Si la prioridad es que las descargas funcionen, directo (opción A). No hay opción que dé las dos.

## Opciones evaluadas

| # | Opción | Veredicto |
|---|--------|-----------|
| A | Egress directo, CNP lane 443 a `world` (ya contemplado en la skill) | **Recomendada por default** |
| B | HTTP proxy de gluetun (post-compra VPN), vía `HTTP_PROXY` en el Job | Fallback opt-in documentado |
| C | Tor (SOCKS o HTTP) | **No recomendada**: bloqueos 429, throughput insuficiente, circuitos inestables |
| D | Desplegar forward-proxy dedicado (tinyproxy/squid) | No justificada: agrega superficie sin mejorar éxito ni privacidad vs. A |

**Costos de B** (para que la decisión sea informada): comprar la VPN, exponer el puerto del proxy de gluetun, CNP que lo permita, y aceptar la tasa de éxito de IP compartida. Implementación trivial (2 env vars), pero el precio es operativo, no técnico.

## Rate-limiting: lo que sí funciona

Nada de esto requiere proxy: IP residencial (ya la hay), `--cookies-from-browser` o PO-token si YouTube empieza a desafiar, concurrencia 1 con delays entre videos, backoff con reintentos, y agendar el futuro CronJob en horario valle. Si algún día la IP residencial recibe 429/login-wall sostenidos, ese es el trigger para reevaluar B — no antes.

## Implementación (cuando exista el Job)

- Default: sin proxy (env vacías = directo). El endpoint existente (`apps/media/gost`) queda fuera de este lane: mismo egress, cero ganancia. Sin cambios en el preset ni flags de ytdl-sub.
- Modo B: `HTTP_PROXY`/`HTTPS_PROXY` apuntando al proxy de gluetun + documentar en el Job de qué VPN sale. Nada más.
- No crear manifests de proxy dedicado; no tocar HAProxy (inbound, fuera de alcance).

## Decisión

**A por default, B como opt-in, C descartada, D no justificada.** Trigger de revisión: 429/login-wall sostenidos desde la IP residencial, o cambio de prioridad hacia ocultar destino al ISP. Ahí se reabre este doc, no antes.
