# k3d-dns-clusterip-parity — ¿el DNS del cluster se rompe por la política o por el modo de routing del lane?

Decidir si el deny de DNS al ClusterIP de kube-dns medido en el cluster
descartable es **un artefacto de fidelidad del lane k3d** (install por default
en tunnel mode) o **un defecto real de la política del repo**. Se ejecuta en un
cluster descartable, con A/B aislado y diferencial de paridad contra los valores
del cluster live. No toca prod.

Status: Active. Date: 2026-11-13 (last Status Date).

Branch TBD (la crea quien ejecuta, `wt switch -c <type>/<slug> --base forgejo/main`). Delivery: `ask-on-risk`. Test runner: loop `k3d-local-dev` (create → apply → medir → destroy); sin runner unitario (medición de datapath). Lane: `disposable-full`. **Prerequisito de host**: el loop rootless muere en `/sys/fs/cgroup is not writable`; el socket rootful efímero existe en `/etc/init.d/podman-rootful-k3d` y lo arranca el humano (`sudo rc-service podman-rootful-k3d start`), después `export DOCKER_HOST=unix:///run/podman-rootful/podman.sock DOCKER_SOCK=/run/podman-rootful/podman.sock`.

## Problem

Al validar el feature `fqdn-egress-observability` en k3d apareció que, con los
dos CCNP de DNS del repo aplicados, **el pod no resuelve**: el tráfico al
ClusterIP de kube-dns se deniega porque Cilium lo evalúa con identidad `world`,
mientras el mismo puerto contra el IP del endpoint de CoreDNS sí está permitido.
Efecto en cadena: muere el DNS de todo pod no exceptuado y CoreDNS pierde el
apiserver (`plugin/kubernetes … dial tcp 10.43.0.1:443: i/o timeout`).

Borrando el par de CCNP, todo se restaura. Lo que **no** se aisló: cuál de los
dos rompe, y si el modo de routing del lane (tunnel, default del CLI) es la
causa. En prod las mismas políticas conviven con DNS sano, y el install de prod
no es tunnel.

Si es artefacto del lane: el costo es que **todo cluster descartable miente** sobre
las políticas de DNS, y el canario del feature anterior queda rojo para siempre
por una razón que no existe en prod. Si es real: hay un agujero de política que
nadie vio porque el single-node lo enmascara.

## Specs

- **S1** Reproducir el deny con el install por default (tunnel) y los dos CCNP aplicados. Check: `getent hosts kubernetes.default.svc.cluster.local` falla dentro de un pod no exceptuado, y el verdict de política muestra `→ <ClusterIP de kube-dns>:53 UDP, remote ID world, deny, match none` mientras el mismo puerto al IP del endpoint de CoreDNS aparece `allow L3-L4`.
- **S2** Aislar cuál de los dos rompe. Check: matriz medida de cuatro combinaciones — ambos / sólo `ccnp-global-dns-egress` / sólo `ccnp-coredns-server` / ninguno — cada una con su verdicto y su resultado de `getent`. El intento anterior borró el par junto y no aisló.
- **S3** Diferencial de paridad. Check: segundo cluster con los valores del live — `kubeProxyReplacement=true`, `routingMode=native`, `autoDirectNodeRoutes=true`, `devices=eth0`, `enableIPv4Masquerade=true` (`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:85,107,108,142,211`) — repite S1 y S2, y da veredicto binario:
  - **(A)** el DNS funciona ⇒ el defecto es de fidelidad del lane: el entregable es alinear el install de `mise/tasks/k3d/up` con los valores de prod y documentarlo en `.agents/skills/k3d-local-dev/SKILL.md`.
  - **(B)** el DNS falla igual ⇒ defecto real: se documenta la matriz completa y se recomienda ODD propio para las CCNP, **sin tocar prod acá**.
- **S4** Alcance y seguridad. Check: sólo clusters descartables creados en esta sesión; cero cambios a `infrastructure/controllers/core/networking/cilium/production/`; teardown obligatorio con la evidencia ya escrita; el socket rootful es del humano y no se detiene desde la sesión.
- **S5** Entregable único por corrida: **o** un cambio de paridad en `mise/tasks/k3d/up` (+ la skill), **o** el hallazgo con matriz y recomendación. Nunca las dos, nunca un cambio a las CCNP de prod.

## Tasks

- T1 [ ] S1-S3 — Leer `.agents/skills/k3d-local-dev/SKILL.md` y `.agents/skills/design-cilium-policy/SKILL.md`; copiar los valores de paridad del live con `path:line` y los flags que hoy usa el lane. Route: inline.
- T2 [ ] S1 — Cluster A con el install por default de la skill; aplicar `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml` completo; medir el deny. Route: lane de la skill.
- T3 [ ] S2 — Matriz de aislamiento de cuatro combinaciones en el mismo cluster. Route: lane de la skill.
- T4 [ ] S3 — Cluster B con valores de paridad; repetir S1 y S2. Route: lane de la skill.
- T5 [ ] S5 — Veredicto, entregable y teardown. Route: inline; PR lo abre el humano o la sesión con autorización.

## Cómo ejecutar (notas para la sesión fresca)

- Nunca uses el kubeconfig ambiente: `mise run k3d:up` deriva `KUBECONFIG` del slug de la rama. Verificá `kubectl config current-context` antes de cualquier `apply`.
- El install de Cilium del lane es `cilium install --version 1.20.4 --set cluster.name=<slug> --set k8sServiceHost=127.0.0.1 --set k8sServicePort=6443`; el CLI loguea `Auto-detected kube-proxy has not been installed … will fully replace all functionalities of kube-proxy`, o sea que `kubeProxyReplacement` ya está alineado y **el único eje sospechoso es `routingMode`**.
- Para el cluster B **no edites `mise/tasks/k3d/up` antes del veredicto**: la medición se contamina y T5 es el que decide si se edita. Creá el cluster a mano con la misma línea de `k3d cluster create` de la skill y pasá los `--set` de paridad al `cilium install`.
- Prueba mínima por combinación, sin depender del feature anterior:
  `kubectl run dnsprobe --rm -i --restart=Never --image=docker.io/curlimages/curl@sha256:ed154ad601683a2a85f8634398a6fbefd64d624df7b8432bbad512f8b8bfbf93 --command -- sh -c 'getent hosts kubernetes.default.svc.cluster.local; echo rc=$?'`
  (esa imagen trae `getent`, verificado 2026-11-13).
- Verdicto del datapath (el que probó el punto): `cilium-dbg monitor -t policy-verdict` en una terminal y el probe en otra, o `kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg monitor --type policy-verdict` capturado a archivo. Filtrá por `:53`.
- Teardown: `mise run k3d:down` (agent-owned, el cluster lo creó la sesión), verificá `k3d cluster list` vacío y **dejá el socket rootful corriendo**: es del humano.

## Prior art que NO hay que re-medir

- El deny y el allow, medidos 2026-11-13 en `feat-fqdn-observability`:
  `local EP 2751 → 10.43.0.10:53 udp, remote ID world, egress, action deny, match none` (ClusterIP de kube-dns) contra `local EP 757 → 10.0.0.136:53 udp, remote ID 12451, egress, action allow, match L3-L4` (IP del endpoint de CoreDNS).
- A/B de ese lane: borrando **ambos** CCNP vuelven el DNS (`dns_rc=0`) y el acceso al apiserver (`api:401`); el pod→forgejo sigue sin salir (`curl (7)`) porque eso es otro eje (VIP del host, ajeno a k3d).
- Valores del live y el detalle completo: `odd/tasks/fqdn-egress-observability.md` L12-L14.

## Log

- L1 (user, verbatim, 2026-11-13): "tenes info suficiente para crear el ODD de L14 ahora asi ejecuto en paralelo sesion fresca?"
- L2 (evidence, 2026-11-13): el hallazgo nace del lane de `fqdn-egress-observability` (T4); el cluster descartable usó el install por default del CLI (tunnel) mientras el live corre `routingMode: native` + `autoDirectNodeRoutes: true`. Todo lo medido está en L12-L14 de `odd/tasks/fqdn-egress-observability.md` y no se repite acá como procedimiento.
- L3 (decision, 2026-11-13): se separa en ODD propio porque arreglarlo son dos entregables distintos según el veredicto (fidelidad del lane vs política de prod) y ninguno pertenece al feature de observabilidad, que ya cerró.
