# forgejo-oidc-discovery — cómo volver a landear el login OIDC sin tumbar el forge

Decidir la forma del **re-land** del provider OIDC de Forgejo. El bloque está
fuera de main desde `74ab5d8f` (`revert(forgejo): pull the OIDC re-land until the
egress path is proven`, #448), y este ODD existe para que el próximo intento no
vuelva a tumbar el forge: el fetch de discovery es una llamada **server-side,
desde el pod**, y ese camino está medido como roto/intermitente.

Status: **Closed** — resuelto por S2 (endpoint TLS in-cluster), implementado y verificado en `odd/tasks/forgejo-oidc-in-cluster-endpoint.md` (PRs `#527`/`#529`). Date: 2026-11-16 (last Status Date).

Branch: `fix/forgejo-oidc-discovery`. Delivery: `ask-on-risk`. Test runner:
ninguno unitario; la prueba es **runtime** (un pod hace el mismo fetch), porque
dos intentos ya fallaron con pruebas render-only. Lane: `live-read-only` para
medir; el cambio de valores es post-merge single-writer con gate humano.

## Problem

`gitea admin auth add-oauth` para `openidConnect` **ignora `--use-custom-urls`** y
exige `--auto-discover-url` (`apps/forgejo/base/helm-release.yaml:424-447`), así
que `configure-gitea` baja
`https://auth.athanor.local/.well-known/openid-configuration` **desde el pod**.
Con `strategy: Recreate`, si el init falla el forge queda **caído**, no degradado.
Ya pasó dos veces: #430 (motivo equivocado, error de provider) y hoy (#442 →
caída → #448 revert).

Lo que hoy se sabe y antes no: ese fetch resuelve a `192.168.100.241`, el VIP del
gateway interno, y **el tráfico pod→VIP se cuelga de forma intermitente**
(`odd/tasks/pod-gateway-vip.md`: el SYN va a `-> proxy port 18035` y nunca a
`-> network`; captura de host durante probes: **0 paquetes** al VIP). Por eso el
init murió con `dial tcp 192.168.100.241:443: i/o timeout` y el forge quedó en 503.

## Hechos medidos (2026-11-13, racionalizado)

| Dato | Valor | Fuente |
|---|---|---|
| Service de Authelia | `authelia-authelia` ClusterIP `10.43.243.141:9091` | `kubectl -n authelia get svc` |
| `issuer` que anuncia Authelia | `https://auth.athanor.local` | `cm/authelia-authelia` |
| Egress efectivo del pod Forgejo | **sin bloque `egress:` en su CNP → default-deny** por `ccnp-global-zero-trust-baseline` (la cita anterior a `toEntities: [world, ingress] :443` era lectura invertida: es `fromEntities` de ingress regla 3 → `:3000`) | `apps/forgejo/base/networking/cnp.yaml` (187 líneas, sin `egress:`), `ccnp-global-zero-trust-baseline.yaml:8-17` |
| DNS | heredado vía `ccnp-global-dns-egress` (ADR-037), sin bloque por workload | `apps/authelia/base/networking/cnp.yaml:56-62` |
| pod → VIP (`.241`) | cuelga, `status 000` a 6s; `exit 28` | ODD `pod-gateway-vip` |
| pod → ClusterIP | 200 (vmsingle `:8428`) | mismo ODD |
| Estrategia del Deployment | `Recreate` + `upgrade.remediation.strategy: rollback, retries: 3` | `apps/forgejo/base/helm-release.yaml:25-32,123-125` |
| Intentos previos | #430 caída, #442 caída, #448 revert | `helm-release.yaml:14-24,424-447`, `docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md:9-13` |
| Ingress al Authelia desde `forgejo` | **ya permitido** (`fromEndpoints` con `k8s:io.kubernetes.pod.namespace: forgejo`) | `apps/authelia/base/networking/cnp.yaml:44-55` |
| Probe desde `victoriametrics` al ClusterIP de Authelia | `status 000` a 6s, **drop silencioso** — falso negativo conocido (el ingress de Authelia no incluye ese namespace) | medido 2026-11-13 con una CNP de egress temporal, borrada en el mismo minuto |

Corrección respecto a la versión anterior: la lane de S3 **se añade, no se
recorta**. No hay `world :443` que achicar; hay que crear el egress a Authelia.

## Opciones

| | Cambio | Blast radius | Rollback | Prueba de que anda |
|---|---|---|---|---|
| **A (recomendada)** | `--auto-discover-url` apunta al **ClusterIP de Authelia** (`http://authelia-authelia.authelia.svc.cluster.local:9091/.well-known/openid-configuration`) + lane de egress in-cluster en el CNP. El `issuer` del documento sigue siendo `https://auth.athanor.local`, así que el flujo del navegador no cambia. | Un solo init container; sin tocar Gateway ni DNS cluster. Una sola lane nueva. | Vaciar `gitea.oauth` (como hoy). | Un pod con identidad `forgejo` y la lane nueva hace el fetch y devuelve 200 **antes** de mergear. |
| **B (descarte salvo preferencia explícita)** | `hostAliases` en el Deployment: `auth.athanor.local` → ClusterIP de Authelia. Mantiene la URL pública. | Cambia resolución DNS de ese pod; el alias se pudre si el Service se recrea; necesita la misma lane que A. Más piezas móviles por cero ganancia funcional. | Quitar el `hostAliases`. | Igual que A, desde el pod del forge. |
| **C (bloqueada)** | Esperar al fix del datapath (ODD `pod-gateway-vip`) y re-landear sin cambios. | Ninguno ahora. | n/a | El ODD del datapath sigue con S1 abierto y sin veredicto; el canario actual (`quay.io`) no cubre este eje. |

**Recomendación: A.** Es la única que no depende del VIP ni de un alias que se
pudre, y la única cuyo éxito se puede probar con la misma llamada que hace el
init. B sólo si preferís no tocar la URL a costa de mantener un alias manual.
C sólo cuando `pod-gateway-vip` cierre S1-S2.

## Specs

- **S1** El re-land no puede depender del VIP del gateway. Check: el URL de discovery no contiene `auth.athanor.local`, o hay un mecanismo explícito (alias) que lo resuelve fuera del VIP; declarado en el comentario del bloque.

## Qué significa exactamente "un login completo" (criterio de re-land, 2026-11-15)

La frase vieja era vaga. El criterio operativo son **cuatro** verificaciones, y
las cuatro desde el **pod de Forgejo** salvo la última:

1. `curl -sk https://<host>/.well-known/openid-configuration` → **200** y el
   cuerpo trae `"issuer":"https://auth.athanor.local"` (un discovery 200 con otro
   issuer no sirve: el login fallaría después).
2. Un POST/GET al **`token_endpoint`** que anuncia ese documento devuelve una
   respuesta del endpoint (400/401 con cuerpo de OAuth son respuesta; timeout o
   RST no lo son). Esto es lo que el init NO prueba.
3. El init `configure-gitea` instala el provider **y el pod llega a 1/1 Ready**
   con el bloque `oauth` presente en los valores.
4. Un **login real** desde el navegador termina con sesión en Forgejo.

Por qué 1 no alcanza: el flujo OIDC hace **dos** llamadas server-side distintas
(discovery y token) y el navegador una tercera; un discovery 200 con el token
endpoint inalcanzable produce un login que falla con un error genérico de OAuth
— exactamente lo que ya pasó dos veces.

## Opciones implementables hoy (no dependen del upstream)

| | Qué es | Quién lo hace | Qué cuesta |
|---|---|---|---|
| **S2** | **Endpoint TLS in-cluster para el issuer**: un listener dentro del cluster que sirva `auth.athanor.local` con el certificado wildcard (Authelia con TLS propio, o un proxy mínimo con el cert), alcanzable por ClusterIP, más `hostAliases` en el pod de Forgejo apuntando a ese Service y una lane de CNP forgejo→Service:443 | el operador (no requiere upstream) | el cert ya existe; falta el Service + TLS + alias + lane, y probar los cuatro puntos de arriba |
| **S3** | Esperar el fix del hand-off (índice `#49962`, draft parkeado) | Cilium | bloqueado, sin fecha |
| **S4** | Convención: el forge queda **sin OIDC** y se entra con password/2FA local | ya aplicado (`#518`) | pierde el SSO; es el estado actual |

**S2 es la única que puede cerrar esto sin upstream**, y es la razón por la que
este ODD sigue Active en vez de Closed: el trabajo pendiente es de plataforma
(Service + TLS + alias), no de Forgejo.
- **S2** Prueba runtime antes del merge, desde identidad `forgejo`. Check: desde un pod con `app.kubernetes.io/name=forgejo` en ns `forgejo` y la lane nueva, `curl` al URL de discovery devuelve 200 y un JSON con `"issuer":"https://auth.athanor.local"` (y `authorization_endpoint`/`token_endpoint` en FQDN pública); la salida queda pegada en el PR. Una prueba render-only **no** cuenta (lección de #430/#442); un probe desde otro namespace **tampoco** (falso negativo L4).
- **S3** Lane mínima que se añade. Check: el CNP de Forgejo gana sólo lo necesario para S1 — egress al namespace de Authelia en `:9091`; **el lado destino ya está** (Authelia permite `forgejo` por `fromEndpoints`), así que no se toca el CNP de Authelia —; `cilium-dbg preflight validate-cnp` verde en el loop. Nota medida: un ingress-side deny en este cluster es **silencioso** (sin ICMP), así que un timeout de 6s contra un ClusterIP suele ser esto y no un problema de ruta.
- **S4** Rollback probado. Check: el PR documenta que vaciar `gitea.oauth` devuelve el pod a "no oauth configuration found… skipping" y que el forge arranca; nadie descubre el rollback en caliente.
- **S5** Un intento, una prueba. Check: si el rollout falla igual, el PR no se reintenta a ciegas: se vuelve atrás y se documenta qué medición faltó.

## Tasks

- T1 [x] S1 — Elegir A o B con la tabla de arriba (decisión humana). Route: inline. → **A elegida**.
- T2 [~] S1-S3 — Implementar el cambio de URL ClusterIP + lane del CNP. Route: delegated writer (2 archivos).
- T3 [ ] S2 — Probar el fetch desde un pod con identidad `forgejo` y la lane real, pegar la salida. Route: live read-only.
- T4 [ ] S3 — `cilium-dbg preflight validate-cnp` en el loop k3d (coordinar con la sesión dueña del lane). Route: lane de la skill.
- T5 [ ] S4-S5 — PR con rollback documentado y la prueba runtime en el cuerpo. Route: inline; gate humano (toca login).

## Log

- L1 (user, verbatim, 2026-11-13): "crea el worktree de forgejo OIDC asi racionalizo con el entre A-B-C".
- L2 (evidence, 2026-11-13): tabla de hechos medidos; el bloque está fuera de main por #448 y el motivo citado en ese revert ("until the egress path is proven") es exactamente lo que el ODD `pod-gateway-vip` mide.
- L3 (decision, 2026-11-13): ODD y worktree propios, sin tocar valores todavía: primero se elige A/B/C y se mide el fetch, después se escribe el cambio.
- L5 (verdict, 2026-11-13): **A y B refutadas por medición**, C es el camino. Authelia devuelve 400 al discovery por HTTP plano (valida scheme contra el issuer https) incluso con `Host: auth.athanor.local`, y su 9091 no tiene TLS; y su ingress exige `app.kubernetes.io/name: forgejo|grafana` (Tier 0, namespace + name), que es lo que hizo fallar mis primeros probes. Todo el trabajo de A que quedó hecho se retira: no se toca ningún valor de Forgejo.
- L4 (measurement, 2026-11-13): la prueba de la opción A se intentó desde un pod en `victoriametrics` con una CNP de egress temporal y **falló con timeout de 6s**: Authelia sólo admite ingress desde `forgejo`/`grafana`, y el drop del lado destino no emite ICMP. Con eso, A queda en **una** lane (egress del CNP de Forgejo a `:9091`) y la prueba runtime honesta tiene que correrse desde el propio pod de Forgejo, no desde un namespace cualquiera.
- L6 (decision, 2026-11-13): humana elige **A**; se ejecuta T2-T5 hasta PR con evidencia runtime.
- L5 (rationalization, 2026-11-13): se corrigió la fila de egress (no existe `toEntities [world, ingress] :443`; el CNP no tiene `egress:` y rige default-deny; la cita era la regla 3 de ingress → `:3000`); S2 exige identidad `forgejo`, S3 dice "se añade"; B pasa a descarte salvo preferencia explícita y C a bloqueada hasta que `pod-gateway-vip` cierre S1-S2. Falta T1: decisión humana A/B.

## Cierre 2026-11-16

Las opciones A y B siguen refutadas por medición (discovery in-cluster plano → 400 de
Authelia; issuer público → VIP roto). **S2 las reemplaza**: un endpoint TLS local sirve
el mismo nombre por ClusterIP, así que el issuer queda intacto y el pod nunca cruza el
VIP. Verificado en vivo: discovery 200 con el issuer correcto, token endpoint 401,
provider instalado en Forgejo (`forgejo admin auth list` → `Authelia / OAuth2 / true`).
Detalle y evidencia: `odd/tasks/forgejo-oidc-in-cluster-endpoint.md`.
