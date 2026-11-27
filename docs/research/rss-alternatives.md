# Research: RSS alternatives, mobile clients and Headscale access

Fecha: 2026-11-24. Estado: **VEREDICTO — Miniflux sigue siendo el servidor correcto; Capy Reader es un cliente candidato; FreshRSS y RSSGuard no justifican migración hoy**.

**Answer first:** no, elegir Miniflux no fue un error. El modelo actual —un servidor, un usuario Authelia, categorías por dominio, feeds en YAML, API como único write path y UI como lector— sigue siendo el mejor encaje con el homelab. Lo que sí está incompleto es el acceso desde la calle: el teléfono puede unirse al tailnet, pero hoy no hay DNS/TLS/public-root path probado para `miniflux.athanor.local`, ni subnet-router execution, ni ruta `.fyi` de Miniflux. La solución es una lane separada de acceso móvil, no cambiar de agregador.

## Quick path

1. **Mantener Miniflux** como SSOT de agregación; no migrar a FreshRSS ni desplegar RSSGuard como servidor.
2. **PC en LAN:** usar el HTTPS interno existente `https://miniflux.athanor.local` con OIDC nativo.
3. **Teléfono en la calle:** abrir una lane específica para elegir entre split-DNS Blocky→Headscale + subnet router, o una ruta pública restringida con certificado público. Ninguna de las dos está implementada hoy.
4. **App nativa:** evaluar Capy Reader con API token de Miniflux; no asumir que funciona con el gateway interno, TLS privado o headers personalizados.
5. **Reabrir el veredicto** sólo si aparece un requisito nuevo: multi-humano, XPath/query language agresivo, o cliente iOS first-party.

## ¿Por qué Miniflux sigue ganando?

| Criterio | Evidencia |
| --- | --- |
| Decisión previa | `docs/research/rss-reader-selection.md:3,8,45-46,67-70,122` mantiene `Miniflux > FreshRSS > CommaFeed` por OIDC, CNPG/Barman, egress CNP explícito y ntfy. |
| Modelo de identidad | `docs/adr/141-miniflux-domain-profiles.md:13,24,32-35,44` acepta un usuario/categorías ocultas y rechaza usuarios o instancias múltiples para un solo humano. |
| Config as code | `apps/miniflux/config/feeds.yaml`, `apps/miniflux/config/user-settings.yaml` y `scripts/rss-feed-reconcile.sh` ya son el SSOT; OPML es backup, no fuente. |
| Seguridad | Native OIDC en la app, CNP de egress explícito (`apps/miniflux/base/networking/cnp.yaml:7,25-60`) y sin exposición pública. |
| Cliente intercambiable | El research anterior ya trata a Newsboat/NetNewsWire/Unread/Reeder como clientes *encima* de Miniflux vía Fever/GReader/REST (`rss-reader-selection.md:53,72`). |

Cambiar el servidor no arregla el acceso móvil: el problema está en DNS/TLS/ruteo del cliente, no en el agregador.

## Acceso móvil y Headscale

### Lo que ya existe

| Capacidad | Evidencia |
| --- | --- |
| PC en LAN a Miniflux | `apps/miniflux/base/networking/route-http.yaml:7-12` publica `miniflux.athanor.local` en `internal-gateway/websecure`; `:18-23` confirma OIDC nativo y `BASE_URL` local. |
| DNS LAN | `infrastructure/controllers/extended/networking/blocky/base/config.yaml:82-89` mapea `*.athanor.local` al VIP interno `.241`. |
| Tailnet | `apps/headscale/base/headscale-server.yaml:71-79` habilita MagicDNS con `base_domain: ts.athanor.fyi` y `override_local_dns: false`. |
| Control-plane público | `apps/headscale/base/networking/route-external.yaml:7-33` publica `vpn.athanor.fyi` con certificado público; es para Headscale, no para Miniflux. |

### Lo que NO está probado hoy

| Gap | Evidencia |
| --- | --- |
| El teléfono resuelve `.athanor.local` desde la calle | `apps/headscale/README.md:60-83`: Blocky es LAN-only; anunciar Blocky como split-DNS del tailnet es futuro, gateado y no iniciado. |
| Ruta LAN desde el tailnet | `apps/headscale/README.md:144`: subnet router `192.168.100.0/24` planeado, ejecución no iniciada. `:145`: exit node no. |
| Ruta pública de Miniflux | No existe `miniflux*.fyi`: búsqueda en YAML/MD del repo sin resultados. Sólo existe la ruta interna `.local`. |
| Acceso directo del tailnet al pod/app | `apps/miniflux/base/networking/cnp.yaml:19-24` admite ingress desde Envoy/gateway; no hay `tailscale-overlay` en el CNP de Miniflux. |
| Certificado público en el teléfono | `.agents/skills/tailscale-enroll/SKILL.md:91-93`: Android ignora CA instalada por usuario; `.local` con CA privada no sirve para el teléfono. |

### Comparación de patrones

| Patrón | Veredicto |
| --- | --- |
| MagicDNS/tailnet-only | Sirve para nodos (`*.ts.athanor.fyi`), no para `miniflux.athanor.local`. Requiere nuevo registro DNS, TLS confiable, possibly CNP/route y ajustes de `BASE_URL`/callback OIDC. |
| Subnet router | Necesario para llegar a la LAN desde la calle, pero no resuelve por sí solo `.local` ni CA privada en Android. |
| Exit node | Tunneliza todo el tráfico; innecesario para una app y tampoco resuelve DNS/TLS de la app. |
| Gateway interno + OIDC | Mejor diseño existente. Para móvil requiere una decisión separada: split-DNS o ruta pública restringida. |

No se implementó ninguno de estos patrones en este research.

## Capy Reader

Fuentes primarias: [repo](https://github.com/jocmp/capyreader), [FAQ](https://capyreader.com/faq/), [discusión de API/Miniflux](https://github.com/jocmp/capyreader/discussions/1749).

| Aspecto | Hallazgo |
| --- | --- |
| Plataforma | Android 11+, GPL-3.0, disponible en Play/F-Droid/IzzyOnDroid/GitHub. Sin evidencia de iOS. |
| Backends | Feedbin, FreshRSS, Miniflux y feeds locales. Soporte directo de API Miniflux desde `2026.01.1189`; token de API desde `2026.02.1191`. |
| Encaje con OIDC | Prometedor porque soporta token de API; esto evita depender de password local. Debe verificarse contra este gateway y su TLS. |
| Límites | Artículos offline, no necesariamente contenido completo offline; full-text depende del sitio; refresco server-side sin resolver; headers/proxy personalizados siguen siendo request, no feature confirmada. |
| Riesgo | Compatibilidad con CA interna, DNS privado y callback OIDC aún no verificada en este homelab. |

Conclusión: **candidato para una lane de prueba**, no cambio de servidor. Si falla el path TLS/token, se evaluan otros clientes sobre Fever/GReader/REST.

Otros clientes mencionados por evidencia upstream: FluxNews (iOS/Android vía API Miniflux), Lire y PoweReader (iOS/macOS), Read You (Android/GReader). La página de Miniflux los trata como aplicaciones de terceros; no hay app mobile first-party oficial (`https://miniflux.app/docs/apps.html`).

## FreshRSS

Fuentes: [repo](https://github.com/FreshRSS/FreshRSS), [OpenID Connect](https://freshrss.github.io/FreshRSS/en/admins/16_OpenID-Connect.html), [configuración](https://freshrss.github.io/FreshRSS/en/users/05_Configuration.html).

| Aspecto | Hallazgo |
| --- | --- |
| Arquitectura | PHP/Apache multi-usuario; OIDC vía `mod_auth_openidc`, no nativo como Miniflux. |
| Mobile API | GReader/Fever con **API password separada**, no token OIDC. |
| Temas | 13 temas oficiales y CSS/JS de usuario; mejor surface visual out-of-the-box que Miniflux. |
| Seguridad | Research anterior advierte superficie PHP y trampa `trusted_sources` (`rss-reader-selection.md:10,46,62`). |
| GitOps | Feeds/settings en DB: habría que reemplazar `feeds.yaml`, reconciler, OPML flow y el carril CNPG/Barman actual. |
| Costo | Alto: nuevo deployment, OIDC/proxy, migración de DB y paridad de tema/highlighter. |

FreshRSS sólo se reabre si aparece un requisito real de **multi-usuario** o **XPath/query language** que Miniflux no cubre. Ninguno existe hoy bajo ADR-141.

## RSSGuard

Fuentes: [repo](https://github.com/martinrotter/rssguard), [GReader service](https://rssguard.readthedocs.io/en/stable/services/google-reader-api.html).

| Aspecto | Hallazgo |
| --- | --- |
| Arquitectura | Cliente desktop Qt para Windows/Linux/BSD/macOS; no es servidor multi-usuario ni k8s workload. |
| Miniflux | Preset GReader con username/password; no OAuth/API-key posture comparable al cliente Miniflux. |
| Mobile | No aplica. |
| Veredicto | Cliente desktop opcional, no reemplazo del agregador. |

## Triggers para reabrir

- Segundo humano o aislamiento real entre identidades → nueva ADR; ADR-141 deja de aplicar.
- Necesidad demostrada de XPath/queries propias o WebSub → reevaluar FreshRSS.
- Requisito iOS first-party estricto → reevaluar FluxNews/Lire/PoweReader; no vuelve a Miniflux como error del servidor.
- Capy Reader falla TLS/token pero otro cliente GReader/Fever funciona → mantener Miniflux y cambiar cliente.

## Incógnitas

- Compatibilidad real de Capy Reader con este gateway, CA y headers; no probada.
- Si el operador acepta una ruta pública restringida para Miniflux con certificado público; decisión de exposición pendiente.
- Tables: resource/storage de FreshRSS vs Miniflux sin benchmarks independientes; no repetir vendor claims como medición.
- Split-DNS/subnet router/exit-node: evidencia dice planeado o gateado; ninguno ejecutado.

## Checklist de decisión

- [x] No se migró el servidor.
- [x] No se crearon usuarios/instancias nuevas.
- [x] No se flexionaron DNS, CNP ni rutas.
- [x] No se instalaron apps ni se mintieron credenciales.
- [x] La lane de acceso móvil queda separada y sin ejecución autorizada.

## Next step

Abrir una research/implementation lane separada para **Miniflux mobile access**: decidir entre split-DNS Blocky→Headscale + subnet router versus ruta pública restringida, y luego probar Capy Reader contra el path elegido. La composición operativa está en `docs/guides/post-headscale-vpn-setup.md`. Este documento no autoriza ninguna de las dos.
