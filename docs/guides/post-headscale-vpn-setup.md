# Post-Headscale VPN setup: compose the decoupled lanes

Esta nota responde cuándo hacer **mobile integration** y cómo componer las lanes desacopladas que ya existen alrededor de Headscale, Blocky, DNS, rutas, TLS y apps. Respuesta corta: **mobile integration es post Headscale VPN Setup**, pero con precisión operativa: es post *control plane + enrollment + DNS + ruteo/TLS + app OIDC/BASE_URL* probados de extremo a extremo.

**No es una orden de ejecución.** Es el contrato de composición. Las lanes desacopladas pueden haberse abierto, mergeado o quedado en draft separadamente; esta nota no las reabre ni cambia su estado. Sí define qué debe estar verdadero antes de decir “el teléfono ya puede usar Miniflux”.

## Quick path

1. Probar el control plane Headscale: `vpn.athanor.fyi`, nodos `Connected`, DERP/netmap.
2. Enrolar PC y teléfono con claves human-held, una por dispositivo.
3. Elegir el path de acceso a la app:
   - **A — tailnet-only**: split-DNS Blocky→Headscale + subnet router `192.168.100.0/24`; o
   - **B — public-root restringido**: ruta `.fyi` de la app con certificado público y control de acceso.
4. Verificar OIDC nativo y `BASE_URL` de la app con el hostname elegido.
5. Recién entonces probar clientes móviles (por ejemplo Capy Reader para Miniflux).

## Por qué las lanes están desacopladas

| Lane / área | Qué resuelve | Qué NO resuelve |
| --- | --- | --- |
| Headscale control plane / `vpn.athanor.fyi` (ADR-137/138) | Servidor de control, enroll, `server_url` con certificado público, HAProxy TLS front. | DNS de servicios `.local`, acceso a LAN, acceso a Miniflux. |
| Tailscale enroll (`tailscale-enroll`) | Cliente Linux/Android, claves single-use, verificación `status`/`ping`/netmap. | Resolución de `*.athanor.local`, confianza TLS de la app, camino a servicios. |
| Blocky ↔ Headscale (`odd/tasks/blocky-headscale-integration.md`, draft/gateado) | Posible split-DNS para que clientes del tailnet resuelvan `.athanor.local`. | Certificado público, ruteo a LAN, OIDC de la app. |
| Subnet router (`192.168.100.0/24`) | Llevar tráfico del tailnet a la LAN. | Resolución DNS ni CA pública en Android. |
| Miniflux app lane (`refine/miniflux-user`, `refine/miniflux-visual`) | Usuario canónico, feeds, tema, API settings. | Acceso desde la calle. |
| RSS alternatives research (`docs/research/rss-alternatives.md`) | Veredicto de servidor/cliente. | No ejecuta DNS, rutas, apps ni enroll. |

Cada lane puede landear por separado. Esta nota evita el error de tratar una parte como si fuera el todo.

## Estado vigente de la composición

| Pieza | Estado según evidencia del repo | Evidencia |
| --- | --- | --- |
| PC en LAN a Miniflux | Funciona con HTTPS interno y OIDC nativo. | `apps/miniflux/base/networking/route-http.yaml:7-23`; `infrastructure/controllers/extended/networking/blocky/base/config.yaml:82-89` |
| Headscale control plane | Existe `vpn.athanor.fyi` con TLS público; HAProxy reenvía TS2021 opaco. | `apps/headscale/base/networking/route-external.yaml:7-33`; `apps/headscale/base/haproxy/cnp.yaml:7-10,54-65` |
| MagicDNS | Activo para `*.ts.athanor.fyi`; `override_local_dns: false`. | `apps/headscale/base/headscale-server.yaml:71-79`; `apps/headscale/README.md:25,60-83` |
| Blocky | Resuelve `*.athanor.local` en LAN/cluster; no conoce el tailnet. | `apps/headscale/README.md:64-76`; Blocky `customDNS.mapping:82-89` |
| Split-DNS al tailnet | Future/gateado, no iniciado. | `apps/headscale/README.md:78-92` |
| Subnet router | Planeado, ejecución no iniciada. | `apps/headscale/README.md:144`; `docs/guides/tailscale-usage.md:72-84` |
| Exit node | No; innecesario para una app. | `apps/headscale/README.md:145` |
| Miniflux `.fyi` | No existe. | `docs/research/rss-alternatives.md` (“Acceso móvil y Headscale”) |
| Miniflux CNP | Ingress desde Envoy/gateway; no `tailscale-overlay`. | `apps/miniflux/base/networking/cnp.yaml:14-24` |

## Las dos rutas de acceso

### Opción A — tailnet-only

1. Headscale anuncia Blocky como nameserver o split-DNS para `athanor.local`.
2. El nodo router anuncia `192.168.100.0/24`; el control plane aprueba la ruta; cada cliente acepta rutas.
3. El teléfono resuelve `miniflux.athanor.local` y llega al internal-gateway VIP.
4. El gateway termina TLS con el wildcard interno y Miniflux crea sesión OIDC nativa.

Ventaja: no expone Miniflux a internet. Costo: depende de DNS split, ruta aprobada y confianza TLS del certificado interno en Android. Hoy Android ignora CA instalada por usuario, así que esta opción necesita una decisión explícita de certificado/magic path; ver `.agents/skills/tailscale-enroll/SKILL.md:91-93`.

### Opción B — public-root restringido

1. Crear hostname público tipo `<app>.athanor.fyi`.
2. Terminar TLS con certificado público y limitar acceso a Identidad/ACL/tailnet según el diseño aprobado.
3. Ajustar `BASE_URL`, callback OIDC y CNP/route de la app.
4. Verificar que no se abre una superficie pública no deseada.

Ventaja: el teléfono confía en el certificado sin CA interna. Costo: nueva superficie de exposición, decisión de TLS/OIDC/LB y posible revisión de ADR de exposición.

No elegir ambas por defecto. Elegir una, justificarla y probarla.

## Verificación de extremo a extremo

Antes de decir “mobile integration lista”, deben pasar todas:

- [ ] `headscale nodes list`: PC y teléfono `Connected`.
- [ ] `headscale nodes list-routes`: ruta requerida `Approved`/`Serving` si se usa Opción A.
- [ ] Cliente: `tailscale status` muestra peers; `tailscale ping <peer>` responde.
- [ ] DNS del teléfono resuelve el hostname de la app elegido.
- [ ] `curl` desde el teléfono/Nodo alcanza el HTTPS de la app y el callback OIDC.
- [ ] La app crea sesión con el usuario canónico, no un usuario OIDC huérfano.
- [ ] El cliente nativo (si aplica) usa API token o el mecanismo aprobado, sin password local.
- [ ] No se imprimió ni se cometió ninguna clave, token ni password.

## Miniflux como caso de trabajo

El usuario canónico es `authelia`; `admin` es break-glass. Los feeds y ajustes viven en:

- `apps/miniflux/config/feeds.yaml`
- `apps/miniflux/config/user-settings.yaml`
- `apps/miniflux/assets/sky-blue.css`
- `apps/miniflux/assets/lightweight-highlighter.js`

El research `docs/research/rss-alternatives.md` concluyó: mantener Miniflux, evaluar Capy Reader como cliente Android, no migrar a FreshRSS/RSSGuard. Pero Capy Reader recién entra después de que el path de acceso esté probado. El hecho de que la app tenga API token no resuelve DNS, TLS ni ruteo.

## Decisiones que NO están tomadas acá

- No se eligió Opción A ni Opción B.
- No se ejecutó split-DNS, subnet router, ruta pública ni enroll.
- No se instaló Capy Reader.
- No se cambió `BASE_URL`, callback, CNP, HelmRelease ni DNS.
- No se crearon ni imprimieron credenciales.

## Next step

Abrir una lane separada, por ejemplo `pilot/miniflux-mobile-access`, con una sola pregunta: **Opción A (tailnet-only) u Opción B (public-root restringido)**. Esa lane debe entregar evidencia de los seis primeros checks de la sección “Verificación de extremo a extremo” antes de cualquier prueba de cliente nativo.
