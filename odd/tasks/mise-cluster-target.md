# mise-cluster-target — quien muta un cluster declara su target

Ninguna tarea puede resolver el cluster por ambiente: hoy `mise.toml` fija
`KUBECONFIG` al cluster vivo en `[env]` global, así que un script invocado
dentro de una tarea que no pincha su propio kubeconfig apunta a producción sin
decidirlo. El defecto es autoridad ambiental sobre el target de una mutación, no
una brecha consumada (ver L2).

Status: Active. Date: 2026-11-16 (last Status Date).

Branch: `fix/mise-cluster-target` (`wt switch -c fix/mise-cluster-target --base forgejo/main`).
Delivery: `ask-on-risk`. Test runner: `mise run testing:contract` + lane k3d
(`k3d:up`/`k3d:down`, socket rootful ADR-099) + prueba por efecto de cada tarea
declarada. Lane: harness.

## Problem

`mise.toml:89-90` declara

    [env]
    KUBECONFIG = "{{env.HOME}}/.kube/config"

en el bloque de entorno **global**. Toda tarea que corre `mise` hereda el
kubeconfig del cluster vivo, incluso cuando el shell del llamador apuntaba a otra
cosa. Las tareas k3d se salvan porque **pisan** el valor adentro del proceso
(`k3d/up:110-111`, `k3d/validate`, `k3d/instant`), pero cualquier otro script
invocado por una tarea —y todo script futuro— hereda producción.

Medido el 2026-11-16: la corrida `CONFORMANCE_CLUSTER=k3d mise run testing:contract`
apuntada a una lane resolvió a `athanor`; lo frenó el guard de
`scripts/zero-trust-smoke.sh`, escrito minutos antes. No hubo mutación, pero el
default falla abierto: sin decisión explícita, el target es el cluster de
producción.

## Specs

- **S1** Ningún target por ambiente: toda invocación que muta un cluster declara
  su target, y la declaración se verifica. Check: con `KUBECONFIG` apuntando a un
  archivo de lane, una tarea de intención-live (`cluster:rotate-unseal`,
  `beets:run`, `radarr:profiles`) **se niega** (mensaje que nombra el contexto
  encontrado y el esperado, exit ≠ 0, sin tocar el cluster); con `KUBECONFIG`
  apuntando al vivo, un script de lane (`scripts/zero-trust-smoke.sh`) **se
  niega** igual. Es la misma prueba en las dos direcciones.
- **S2** El default global desaparece: `mise.toml` no declara `KUBECONFIG` en
  `[env]`; la intención-live se expresa por tarea (`[tasks."<name>".env]`) o por
  el helper de S3. Check: `rg -n -A2 '^\[env\]' mise.toml` no muestra
  `KUBECONFIG`, y `mise env --json` corrido en el root no lo incluye.
- **S3** Un único guard compartido en vez de N copias: todo script que muta un
  cluster lo atraviesa, y el guard conoce el target declarado de cada uno.
  Check: `scripts/zero-trust-smoke.sh` deja de tener su guard inline y usa el
  helper; ≥2 scripts lo usan; el helper trae `--selftest` que prueba las dos
  direcciones (acepta el contexto declarado, rechaza cualquier otro) sin cluster.
- **S4** Un check **SIGNAL** detecta el olvido: verbo que muta
  (`kubectl apply|delete|patch|scale`, `flux reconcile|suspend`) en un script o
  tarea sin declaración de target → reporte con archivo:línea. Se promueve a GATE
  sólo con baseline registrado. Check: el check lista los hits actuales y sale 0
  con el baseline; un hit nuevo lo pone en rojo.
- **S5** La doctrina queda donde se lee: el TIL de #562 crece a nota completa o
  convención, la skill `k3d-local-dev` la referencia, y si el contrato de tareas
  cambia repo-wide se registra ADR. Check: `scripts/check-til-index.sh` pasa y el
  link desde la skill resuelve.

## Tasks

- T1 [ ] S1 — Inventario: tabla de cada `mise/tasks/*` y `scripts/*` que invoca un
  verbo de cluster, el target que necesita y cómo resuelve hoy. Artefacto en este
  documento. Route: worker (`gentle-ai-worker`), superficie = este doc.
- T2 [ ] S1-S2 — Declarar targets: sacar el default global y poner la intención
  por tarea con su rechazo.
- T3 [ ] S3 — Helper de guard compartido + adopción en los scripts que mutan.
- T4 [ ] S4 — Check SIGNAL del olvido.
- T5 [ ] S5 — Doctrina (TIL/convención/skill) + ADR si corresponde.

## Log

- L1 (user, verbatim, 2026-11-16): "mergeá y abri fix/mise-clsuter-target. ejecutalo con sub-agente gentle-ai worker"
- L2 (decision, 2026-11-16): el rationale inicial del operador ("todos los
  apply de todos los clusters k3d fueron al cluster main; viola la isolation que
  k3d existe para dar") **no se sostiene** y el alcance se ajusta a lo medido.
  Evidencia: `kubectl get cnp,ccnp -A` en el vivo no tiene ninguna política
  scratch de las lanes (`lane-probe-*`, `socksprobe` ausentes) mientras
  `gost-cnp`/`radarr-cnp`/`lidarr-cnp`/`beets-cnp` están y llegaron por Flux
  post-merge; las tareas k3d pisan `KUBECONFIG` adentro del proceso; `k3d/up:103`
  hasta documenta el peligro ("self-export keeps the ambient/prod"). El defecto
  es **latente y simétrico**: ninguna tarea declara su target, el entorno decide.
  Remediación proporcionada = declarar + guardar + señal, nunca auditar historia.
- L3 (evidence, 2026-11-16): `mise.toml:89-90` es `[env]` global, no por tarea.
  Inventario grueso: 13 archivos bajo `mise/tasks` invocan herramientas de
  cluster; 4 pinchan `KUBECONFIG` (k3d/up, k3d/validate, k3d/instant; k3d/loop no
  lo necesita), 9 no. No hay `.env` en el checkout, así que `_.file` de `[env]` no
  inyecta nada hoy (patrón latente, no fuga activa).
