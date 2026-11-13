# forgejo-oidc-discovery — cómo volver a landear el login OIDC sin tumbar el forge

Decidir la forma del **re-land** del provider OIDC de Forgejo. El bloque está
fuera de main desde `74ab5d8f` (`revert(forgejo): pull the OIDC re-land until the
egress path is proven`, #448), y este ODD existe para que el próximo intento no
vuelva a tumbar el forge: el fetch de discovery es una llamada **server-side,
desde el pod**, y ese camino está medido como roto/intermitente.

Status: Active. Date: 2026-11-13 (last Status Date).

Branch: `fix/forgejo-oidc-discovery`. Delivery: `ask-on-risk`. Test runner:
ninguno unitario; la prueba es **runtime** (un pod hace el mismo fetch), porque
dos intentos ya fallaron con pruebas render-only. Lane: `live-read-only` para
medir; el cambio de valores es post-merge single-writer con gate humano.

## Problem

`gitea admin auth add-oauth` para `openidConnect` **ignora `--use-custom-urls`** y
exige `--auto-discover-url` (`apps/forgejo/base/helm-release.yaml:429-437`), así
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

## Hechos medidos (2026-11-13)

| Dato | Valor | Fuente |
|---|---|---|
| Service de Authelia | `authelia-authelia` ClusterIP `10.43.243.141:9091` | `kubectl -n authelia get svc` |
| `issuer` que anuncia Authelia | `https://auth.athanor.local` | `cm/authelia-authelia` |
| Egress actual del CNP de Forgejo | `toEntities: [world, ingress]`, `:443` | `apps/forgejo/base/networking/cnp.yaml:168-186` |
| pod → VIP (`.241`) | cuelga, `status 000` a 6s; `exit 28` | ODD `pod-gateway-vip` |
| pod → ClusterIP | 200 (vmsingle `:8428`) | mismo ODD |
| Estrategia del Deployment | `Recreate` | `apps/forgejo/base/helm-release.yaml` |
| Intentos previos | #430 caída, #442 caída, #448 revert | `git log -- apps/forgejo/base/helm-release.yaml` |
| Ingress al Authelia desde `forgejo` | **ya permitido** (`fromEndpoints` con `k8s:io.kubernetes.pod.namespace: forgejo`) | `apps/authelia/base/networking/cnp.yaml:45-52` |
| Probe desde `victoriametrics` al ClusterIP de Authelia | `status 000` a 6s, **drop silencioso** (el ingress de Authelia no incluye ese namespace) | medido 2026-11-13 con una CNP de egress temporal, borrada en el mismo minuto |

## Opciones

| | Cambio | Blast radius | Rollback | Prueba de que anda |
|---|---|---|---|---|
| **A (recomendada)** | `--auto-discover-url` apunta al **ClusterIP de Authelia** (`http://authelia-authelia.authelia.svc.cluster.local:9091/.well-known/openid-configuration`) + lane de egress in-cluster en el CNP. El `issuer` del documento sigue siendo `https://auth.athanor.local`, así que el flujo del navegador no cambia. | Un solo init container; sin tocar Gateway ni DNS cluster. | Vaciar `gitea.oauth` (como hoy). | Un pod con la lane nueva hace el fetch y devuelve 200 **antes** de mergear. |
| **B** | `hostAliases` en el Deployment: `auth.athanor.local` → ClusterIP de Authelia. Mantiene la URL pública. | Cambia resolución DNS de ese pod; el alias se pudre si el Service se recrea; necesita la misma lane nueva. | Quitar el `hostAliases`. | Igual que A, desde el pod del forge. |
| **C** | Esperar al fix del datapath (ODD `pod-gateway-vip`) y re-landear sin cambios. | Ninguno ahora. | n/a | El canario actual (`quay.io`) no cubre este eje: haría falta un probe al VIP. |

**Recomendación: A.** Es la única que no depende del VIP ni de un alias que se
pudre, y la única cuyo éxito se puede probar con la misma llamada que hace el
init. B es aceptable si preferís no tocar la URL; C sólo tiene sentido si el fix
del datapath está cerca.

## Specs

- **S1** El re-land no puede depender del VIP del gateway. Check: el URL de discovery no contiene `auth.athanor.local`, o hay un mecanismo explícito (alias) que lo resuelve fuera del VIP; declarado en el comentario del bloque.
- **S2** Prueba runtime antes del merge. Check: desde un pod con la lane nueva, `curl` al URL de discovery devuelve 200 y un JSON con `"issuer":"https://auth.athanor.local"`; la salida queda pegada en el PR. Una prueba render-only **no** cuenta (lección de #430/#442).
- **S3** Lane mínima. Check: el CNP de Forgejo gana sólo lo necesario para S1 — egress al namespace de Authelia en `:9091`; **el lado destino ya está** (Authelia permite `forgejo` por `fromEndpoints`), así que no se toca el CNP de Authelia —, sin ampliar a `world` si el fetch deja de necesitarlo; `cilium-dbg preflight validate-cnp` verde en el loop. Nota medida: un ingress-side deny en este cluster es **silencioso** (sin ICMP), así que un timeout de 6s contra un ClusterIP suele ser esto y no un problema de ruta.
- **S4** Rollback probado. Check: el PR documenta que vaciar `gitea.oauth` devuelve el pod a "no oauth configuration found… skipping" y que el forge arranca; nadie descubre el rollback en caliente.
- **S5** Un intento, una prueba. Check: si el rollout falla igual, el PR no se reintenta a ciegas: se vuelve atrás y se documenta qué medición faltó.

## Tasks

- T1 [ ] S1 — Elegir A o B con la tabla de arriba (decisión humana). Route: inline.
- T2 [ ] S1-S3 — Implementar el cambio de URL/alias + lane del CNP. Route: inline (2 archivos).
- T3 [ ] S2 — Probar el fetch desde un pod con la lane real y pegar la salida. Route: live read-only.
- T4 [ ] S3 — `cilium-dbg preflight validate-cnp` en el loop k3d (coordinar con la sesión dueña del lane). Route: lane de la skill.
- T5 [ ] S4-S5 — PR con rollback documentado y la prueba runtime en el cuerpo. Route: inline; gate humano (toca login).

## Log

- L1 (user, verbatim, 2026-11-13): "crea el worktree de forgejo OIDC asi racionalizo con el entre A-B-C".
- L2 (evidence, 2026-11-13): tabla de hechos medidos; el bloque está fuera de main por #448 y el motivo citado en ese revert ("until the egress path is proven") es exactamente lo que el ODD `pod-gateway-vip` mide.
- L3 (decision, 2026-11-13): ODD y worktree propios, sin tocar valores todavía: primero se elige A/B/C y se mide el fetch, después se escribe el cambio.
- L4 (measurement, 2026-11-13): la prueba de la opción A se intentó desde un pod en `victoriametrics` con una CNP de egress temporal y **falló con timeout de 6s**: Authelia sólo admite ingress desde `forgejo`/`grafana`, y el drop del lado destino no emite ICMP. Con eso, A queda en **una** lane (egress del CNP de Forgejo a `:9091`) y la prueba runtime honesta tiene que correrse desde el propio pod de Forgejo, no desde un namespace cualquiera.
