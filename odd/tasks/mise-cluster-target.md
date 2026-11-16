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

## Inventory (T1)

Derived by reading every file under `mise/tasks/**` and `scripts/**` that
`rg -l 'kubectl|flux |helm |k3d |cilium '` reports, plus the wrappers those files
shell out to. Mentions inside comments, help text and echo strings are NOT
counted as cluster verbs — that distinction is what shrinks this list from
"13 tasks" to two real findings.

| File | Cluster verbs | Target it needs | How it resolves today | Risk if misrouted |
| ---- | ------------- | --------------- | --------------------- | ----------------- |
| `mise/tasks/cluster/rotate-unseal:22` | `kubectl create secret generic openbao-auto-unseal` | live | inherits mise `[env] KUBECONFIG` (live) | **mutates live**: writes a Secret into the unseal path from any shell, including a lane-pointed one |
| `mise/tasks/radarr/profiles:280` | `kubectl -n media get secret … -o go-template` (value piped into the app API, never printed) | live | inherits mise `[env] KUBECONFIG` (live) | reads a live Secret value and pushes it at whatever Radarr answers; from a lane shell it reads the lane's namespace instead |
| `mise/tasks/k3d/up:110-111` | `k3d cluster create`, `cilium install` | lane | exports its own `K3D_KUBECONFIG` + `KUBECONFIG` | none — pinned, and the file documents the hazard at :103 |
| `mise/tasks/k3d/validate:37-42` | `flux check`, `cilium status`, `kubectl apply --dry-run=server` / `kubectl apply` + in-pod preflight | lane | exports its own kubeconfig, aborts when the dedicated file is missing | none — pinned |
| `mise/tasks/k3d/instant:45-46` | `k3d cluster`, `k3d kubeconfig`, `kubectl delete` | lane | exports its own `K3D_INSTANT_KUBECONFIG` | none — pinned |
| `mise/tasks/k3d/down` | `k3d cluster delete <name>`, `k3d cluster list` | none | takes the cluster name; reads no kubeconfig | none — no kubeconfig in play |
| `mise/tasks/k3d/loop` | none (prose only: "flux bootstrap … never kubectl apply") | none | delegates to the stages above | none |
| `mise/tasks/beets/run` | none (comments only, :22-31) | none | renders manifests, prints the kubectl commands for a human | none — no cluster access |
| `mise/tasks/cluster/podman-login-forgejo:19` | none (comment only) | none | reads OpenBao over HTTPS, no cluster target | none |
| `mise/tasks/system/gt-agent:17`, `system/gh-agent:21` | none (comments only) | none | read OpenBao over HTTPS, no cluster target | none |
| `mise/tasks/testing/contract` | none (k3d mentioned in prose) | none | runs the static probes; a behavioural probe inherits the environment (see below) | indirect: it EXECUTES a script that may mutate — the near miss of L2 |
| `mise/tasks/testing/workload` | none | none | reads `odd/*/testing-plan.md` | none |
| `scripts/zero-trust-smoke.sh` | `kubectl apply`, in-pod `cilium-dbg preflight` | lane | `K3D_KUBECONFIG` wins, then a `k3d-*` context guard (fails closed) | none — guarded at :120-134 |
| `scripts/gateway-l7-k3d-repro.sh` | `kubectl apply`, `kubectl delete` | lane | carries its own kubeconfig/context guard (2 guard lines) | none — guarded |
| every other `scripts/*` | none | none | static validators (kustomize/kubeconform/render) | none |

### Findings

- **The real blast radius is two commands, not nine tasks**: `cluster/rotate-unseal:22` (mutates) and `radarr/profiles:280` (reads a live Secret value). T2 fixes those two first; everything else that looked dangerous is a comment, a name-only command, or already pinned.
- **`testing/contract` is the indirect path**: it runs child scripts, and a child that does not pin a kubeconfig inherits live. That is precisely the L2 near miss, and it is why S4 (a signal over scripts, not only over tasks) is the durable half rather than the per-task edits.
- **Two hand-written guards already exist** (`scripts/zero-trust-smoke.sh:120-134`, `scripts/gateway-l7-k3d-repro.sh`), so T3 folds them into one helper instead of inventing a third convention.
- **Nine files look cluster-touching by name and are not** (`beets/run`, `podman-login-forgejo`, `gt-agent`, `gh-agent`, `k3d/loop`, `k3d/down`, `testing/*`, plus the portable-safe script set). They must be listed here so nobody "fixes" them into needing a guard.
- **`k3d/down` is a reminder that a target is not always a kubeconfig**: it targets by cluster NAME, so the guard for name-addressed tools belongs in the check's exclusions, not in the helper.
- Uncertain, stated rather than assumed: `cluster/rotate-unseal` writes a Secret whose consumer is the in-cluster unseal path; whether a lane run would be harmless or destructive is not established here — the guard should refuse it either way, and the doc should not claim more.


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

- T1 [x] S1 — Inventario: tabla de cada `mise/tasks/*` y `scripts/*` que invoca un
  verbo de cluster, el target que necesita y cómo resuelve hoy. Artefacto en este
  documento. Route: worker (`gentle-ai-worker`), superficie = este doc.
  Corrección 2026-11-16 (sesión fresca, explorer): `rotate-unseal:22` es
  `--dry-run=client` (no muta) y `radarr/profiles:280` es heredoc de ayuda;
  el mutador real es `beets/run` (`create job --from`, `create -f`).
- T2 [x] S1-S2 — Declarar targets: sacar el default global y poner la intención
  por tarea con su rechazo. Hecho: sin KUBECONFIG en `[env]` de `mise.toml` ni
  en host (`~/.config/mise/config.toml` + SSOT); 5 tareas live declaradas.
- T3 [x] S3 — Helper de guard compartido + adopción en los scripts que mutan.
  Hecho: `scripts/cluster-target-guard.sh` + adopción en 2 scripts, `--selftest` verde.
- T4 [x] S4 — Check SIGNAL del olvido. Hecho: `scripts/check-cluster-target.sh`
  + baseline (3 declared, 0 undeclared) + job SIGNAL en pr-gate.
- T5 [x] S5 — Doctrina (TIL/convención/skill) + ADR si corresponde. Hecho: TIL
  `2026-11-16-mise-cluster-target.md`, viñeta, link en skill, ADR-127 + fila.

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
- L4 (handoff, 2026-11-16): T1 cerrado inline. La sesión que abrió la lane **no pudo delegar**: `subagent_run(gentle-ai-worker)` devuelve `Writer session Git authority changed before admission` y `session_worktree_register` responde `Session Git identity changed` (la identidad git de esa sesión quedó atada al worktree de `arr-forward-proxy`, ya retirado). Por eso T2-T5, que son Risk item 3 + item 2 y exigen verificador independiente, pasan a una **sesión fresca** apuntada a este worktree. Estado al transferir: rama limpia y pusheada, sin PR; T2 debe atacar SOLO los dos comandos del inventario (`cluster/rotate-unseal:22`, `radarr/profiles:280`) y usar el guard de `scripts/zero-trust-smoke.sh:120-134` como molde a plegar en T3.
- L5 (decision, 2026-11-16, sesión fresca): re-alcance autorizado por el operador (rescoped). Explorer verifica que `rotate-unseal:22` es `--dry-run=client` y `radarr:280` es heredoc: T1 sobrestima. T2 declara live solo con verbo real (flux:logs, 3 lectores live, beets:run mutador real) y quita el default global repo + host.
- L6 (evidence, 2026-11-16): host `~/.config/mise/config.toml` + SSOT `~/sysadmin/configs/mise-config.toml` sin KUBECONFIG (línea removida, resto preservado); `mise env --json` → false; `testing:contract` sigue INCOMPLETE exit 2; `check-cluster-target` 3/0/0 exit 0; guard `--selftest` PASS; `check-til-index` 152/152; `check-adr` 7/7.
- L7 (verify, 2026-11-16): verificador independiente `gentle-ai-verify` PASS S1-S5 read-only. Lagunas: job CI no ejecutado en runner; ADR-127 queda Proposed hasta el merge. Sin commit: rama con cambios sin commitear, lista para work-unit commits + PR.
