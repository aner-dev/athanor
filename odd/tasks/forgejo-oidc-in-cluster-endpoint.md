# forgejo-oidc-in-cluster-endpoint — servir el issuer por ClusterIP, sin tocar el VIP

Re-landear el OIDC nativo de Forgejo **sin depender del VIP del Gateway**: un endpoint
TLS dentro del cluster que sirva `auth.athanor.local` con el certificado existente,
alcanzado por ClusterIP desde el pod vía `hostAliases`. Es la opción S2 que quedó
escrita en `odd/tasks/forgejo-oidc-discovery.md`, con los cuatro chequeos como
criterio de aceptación.

Status: Active — implementado y verificado S1-S3 en vivo; falta **S4 (login desde el navegador)**, que sólo puede hacer el humano. Date: 2026-11-16 (last Status Date).

## Specs

- **S1** Desde el pod de Forgejo, el discovery responde **200** y el cuerpo trae
  `"issuer":"https://auth.athanor.local"` — el issuer tiene que coincidir byte a byte.
- **S2** Desde el pod, el **`token_endpoint`** anunciado por ese documento devuelve
  una respuesta del endpoint (un 400/401 con cuerpo OAuth es respuesta; timeout o RST
  no lo son). Es la llamada que el init **no** prueba.
- **S3** El init `configure-gitea` instala el provider y el pod llega a **1/1 Ready**
  con el bloque `oauth` presente en los valores aplicados.
- **S4** Un **login real desde el navegador** termina con sesión en Forgejo.
- **S5** El pod **no** usa el VIP del Gateway ni un nombre que resuelva a él: la
  dirección es un Service in-cluster por ClusterIP, alcanzado con `hostAliases` en el
  pod. Convención: `docs/conventions/in-cluster-client-endpoints.md`.
- **S6** El certificado **no entra al repo**: se referencia el que ya existe (mismo
  que sirve `auth.athanor.local` hoy), montado como secret. Cero claves en git.
- **S7** Una falla del endpoint **no deja el forge caído**: con `strategy: Recreate`
  un init que falla tumba el servicio (pasó tres veces: `#430`, `#442`, 2026-11-15).
  El bloque `oauth` entra con el revert listo y probado en la misma lane.
- **S8** El canal de red del pod al endpoint queda declarado en una CNP con la lane
  correcta (identidad si hay pods detrás, dirección si es un ClusterIP sin backends),
  según `docs/conventions/cilium-network-policy-manifests.md`.

## Inventario (T1, verificado con `path:line`)

| Pieza | Hecho |
| --- | --- |
| Authelia | ns `authelia`, Service `authelia-authelia:9091` **HTTP**, chart `authelia`; **cero claves TLS** en `apps/authelia/base/helm-release.yaml` |
| Certificado | `Certificate/athanor-internal-wildcard` (ns `kube-system`) → secret `athanor-internal-wildcard-tls`, SANs `athanor.local` + `*.athanor.local`, issuer `ClusterIssuer/openbao-pki-issuer` (`infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-internal.yaml:4-40`) |
| Copia por namespace | **precedente**: `Certificate/ntfy-server-tls` copia el mismo issuer y SANs a su ns (`apps/observability/ntfy/production/security/certificate-ntfy-tls.yaml:27-31`) |
| TLS in-cluster | **precedente**: ntfy termina TLS él mismo (`server.yaml:12-14`, cert montado en `/etc/ntfy/tls`) |
| `BackendTLSPolicy` | **no existe** en el repo: re-encriptar en el Gateway no es una opción disponible |
| `hostAliases` | **clave de chart ya presente** en `apps/forgejo/base/helm-release.yaml:74` (`global.hostAliases: []`) — ningún pod spec del repo la usa todavía |
| Lane destino | `apps/authelia/base/networking/cnp.yaml:45-55` permite ingresar al 9091 desde las identidades `grafana` y `forgejo`; `fromEntities: [world, ingress, host]` en la regla 1 |
| Lane origen | **falta**: el egress de `forgejo` solo tiene `toCIDRSet 10.43.249.204/32:443` (`apps/forgejo/base/networking/cnp.yaml:158-173`) |
| Bloque `oauth` | comentario de retiro en `apps/forgejo/base/helm-release.yaml:470-483`; claves documentadas: `provider: openidConnect`, `existingSecret` con `GITEA_OAUTH_KEY_N`/`GITEA_OAUTH_SECRET_N`, `--auto-discover-url` **obligatorio** (secret `forgejo-cookie`, key `forgejo`) |

## Decisión T2 (2026-11-16): proxy TLS mínimo, **no** TLS dentro de Authelia

**Descartado: servir TLS en Authelia.** El chart no expone claves TLS en este repo y
no hay chart vendorizado (ADR-065) para saber si las tiene; y cambiar el 9091 a HTTPS
obligaría a re-encriptar en el Gateway, donde **no hay `BackendTLSPolicy`** — es decir,
rompería el SSO de **todos** los consumidores (grafana incluido) para arreglar uno.

**Elegido: un proxy in-cluster que termina TLS con el certificado existente y
replica lo que el Gateway ya hace hoy.** Evidencia de que el supuesto funciona: el
Gateway hoy termina TLS en `auth.athanor.local` y le pasa a Authelia `Host` +
`X-Forwarded-Proto: https`; Authelia deriva el issuer de esos headers y el discovery
sale con `https://auth.athanor.local`. Un proxy local que reenvíe los mismos dos
headers reproduce ese comportamiento **sin pasar por el VIP**.

Detalles que la implementación debe respetar:

- **Certificado**: `Certificate` copiada al ns del proxy con el mismo ClusterIssuer y
  los mismos SANs (patrón `ntfy`). Cero claves en git.
- **ClusterIP fija** en el Service del proxy: `hostAliases` exige un IP literal, así
  que el manifiesto declara `clusterIP` explícita (un IP libre del rango `10.43.0.0/16`).
  Alternativa rechazada: rewrite en CoreDNS (blast radius cluster-wide, ya nos costó dos caídas).
- **Headers**: `Host: auth.athanor.local` + `X-Forwarded-Proto: https` hacia
  `authelia-authelia:9091`. Sin ellos Authelia responde 400 (medido, TIL
  `2026-11-13-authelia-discovery-needs-the-issuer.md`).
- **Lane**: identidad (el proxy tiene pods detrás), no dirección: `toEndpoints` en el
  ns del proxy, puerto del contenedor.
- **Retiro**: cuando el hand-off pod→L7 se arregle, este proxy se borra y el bloque
  `oauth` puede apuntar al nombre público.

## Tasks

| ID | Tarea | Spec | Ruta | Commit |
| --- | --- | --- | --- | --- |
| T1 | Inventario: Service de Authelia, soporte TLS del chart, origen del certificado, precedente de `hostAliases`, lane CNP, forma del bloque `oauth` removido | S1-S8 | explore (delegado) | pending |
| T2 | Decidir vehículo del endpoint (TLS propio de Authelia vs proxy mínimo con el cert) con el inventario en mano | S1, S5, S6 | decisión humana | pending |
| T3 | Endpoint TLS in-cluster + `hostAliases` en el pod | S1, S5, S6 | writer + inline | `#527` (`01ea5531`) |
| T4 | Lanes de red (proxy↔authelia, forgejo↔proxy) | S8 | inline | `#527` (`01ea5531`) |
| T5 | Re-land del bloque `gitea.oauth` con el revert al lado | S3, S7 | inline | `#529` (`61629a2d`) |
| T6 | Verificación por efecto S1-S3 | S1-S3 | inline | evidencia abajo |
| T7 | Cerrar el ODD `forgejo-oidc-discovery` como resuelto por S2 | S1-S4 | inline | este commit |

## Log

- **L1** (2026-11-16, humano): «quierofixear toda L7 deeply, pero podemos desbloquear
  SSO en paralelo? thus, OIDC first y despues en paralelo el fix/l7-gateway?».
- **L2** (2026-11-16, decisión de alcance): esta lane **no toca el datapath**. No
  cambia valores de Cilium, no toca `ccnp-coredns.yaml`, no re-engancha el proxy DNS.
  El defecto del hand-off pertenece a `odd/tasks/pod-gateway-vip.md` (lane del
  datapath, investigación activa).
- **L3** (2026-11-16, historia): el bloque ya tumbó el forge tres veces (`#430`,
  `#442`, 2026-11-15) y fue retirado en `#518`. Por eso S7: la condición de re-land
  es un login completo, no un discovery 200.
- **L4** (2026-11-16, T1/T2): inventario verificado por explorador con `path:line`
  (ver tabla arriba). Decisión: proxy TLS mínimo con el certificado existente;
  descartado TLS dentro de Authelia (sin claves en el chart y sin `BackendTLSPolicy`
  para re-encriptar en el Gateway). El supuesto central —`Host` +
  `X-Forwarded-Proto: https` produce el issuer correcto— está sostenido por el camino
  del Gateway que funciona hoy, no por una probe nueva.
- **L5** (2026-11-16, medición fallida, declarada): no se pudo probar Authelia por
  HTTP plano desde un pod ajeno: `status=000` con y sin headers, porque la CNP de
  Authelia solo admite las identidades `grafana` y `forgejo` (`fromEntities: world` no
  cubre pods de otros namespaces). Probarlo requiere una identidad autorizada; el
  proxy será la primera.

## Evidencia de cierre (2026-11-16, medido en vivo)

- **S1** — desde un pod con identidad `forgejo` (label + ns, ejercitando la lane):
  `status=200` y `"issuer":"https://auth.athanor.local"`.
- **S2** — `token_endpoint_status=401`: respuesta del endpoint, no timeout.
- **S3** — pod `1/1 Running` **con el bloque aplicado**; `forgejo admin auth list`
  devuelve `39  Authelia  OAuth2  true`; el init imprimió
  `No oauth configuration found with name 'Authelia'. Installing it now... ...installed.`
- **Prueba de que el tráfico va por el proxy y no por el VIP**: el access log de
  nginx muestra `GET /.well-known/openid-configuration 200` con user-agent
  **`Go-http-client/1.1`** a las 12:27:44Z — ese es el init de Forgejo.
- **CA**: fingerprint del endpoint `C4:A1:22:41…` idéntico al root que el pod ya
  montaba (`SSL_CERT_FILE`), así que las patas server-side verifican sin excepciones.
- **Revert**: ejercitado antes (`#518`); la receta está escrita al lado del bloque.

**Pendiente único: S4**, el login real desde el navegador. No es verificable por un
agente: es la pieza que el humano tiene que cerrar.
