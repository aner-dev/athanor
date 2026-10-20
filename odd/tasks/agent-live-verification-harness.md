# ODD Spec: agent-live-verification-harness — probar en vivo sin mergear

**Route:** gentle-orchestrator en worktree dedicado — branch `feat/agent-live-verification-harness`, dir `homelab.feat-agent-live-verification-harness`. Base = `forgejo/main` **después** del merge de `feat/secrets-payload-contract` (gate duro, ver abajo). Paralelo-seguro: posee este archivo, `odd/tasks/preview-environments-resourceset.md`, `scripts/hubble-verdict.sh`, `scripts/worktree-inline-test.sh`, `tests/harness/**`, `docs/conventions/worktree-inline-testing.md`, `docs/conventions/netshoot-probe-standard.md`, `.opencode/skills/net-probe/SKILL.md`, `docs/conventions/worktree-workflow.md` (§1 únicamente), `docs/guides/testing-and-validation.md`, `docs/til/2026-10-2x-*.md` (2 nuevos), `AGENTS.md` (una línea en `### Other References`), `.forgejo/workflows/pr-gate.yaml` (un step). Sin overlap con `feat/secrets-payload-contract` (mergeado antes), `fix/openbao-transit`, `refine/mise-tasks`, `docs/agent-tooling-hygiene`, `feat/ntfy`.

**Base gate (hard, no skippable):** no crear el worktree hasta que `feat/secrets-payload-contract` esté en `forgejo/main`. Razones: (1) tres archivos compartidos (`AGENTS.md`, `.forgejo/workflows/pr-gate.yaml`) que ese branch ya edita → conflicto garantizado si se branchea antes; (2) dependencia dura de código: C2 llama a `scripts/validate-secrets-contract.sh`, que hoy no existe en `forgejo/main`. Al momento de escribir este doc: `feat/secrets-payload-contract` = `bb3b1f5` y **no está mergeado en ningún remote**.

**Estado de `main` local — divergido, no atrasado (verificado 2026-10-20).** `main@{u}` es `forgejo/main`, pero `git rev-list --left-right --count main...forgejo/main` da `9 61`: `main` local tiene **9 commits que ningún remote contiene** (todos docs de ODD: `cfbe0b1`, `c858bcf`, `ea59d6e`, `c56291b`, `4a5738c`, `8cc0254`, `43b11f3`, `461d1b5`, `f81124e`) y le faltan **61 commits de `forgejo/main`**, incluidos el merge #61 (`b491cfa`) y `949bbdc`. **Un fast-forward es imposible.** El worktree se crea desde `forgejo/main`, no desde `main` local. Qué hacer con esos 9 commits locales (parecen una línea duplicada y superada por el trabajo ya mergeado: `c858bcf` fue superado por la versión de la branch de alerts, `8cc0254` por el trabajo de secrets) es una **decisión aparte del usuario y queda fuera de este task** — no se resetea, ni se borra, ni se reescribe `main` sin autorización explícita.

**Authorized by:** user 2026-10-19/20 ("escribí el ODD"; split, scope y decisiones A/A1/B/C cerradas en la misma sesión de propuesta). La sesión de propuesta fue read-only; esta autorización cubre escribir el task doc, no implementar.

**TDD:** **enabled** para la lógica de los dos scripts — fixture-driven, sin cluster, con un seam inyectable para el forward de hubble y para `flux`/`kubectl` (el script nunca ejecuta binarios reales en test). Runner `bash tests/harness/run.sh`, patrón establecido por `tests/secrets/run.sh`. **Disabled** para docs y YAML: checks ordinarios (`kustomize build` sobre lo tocado, `check-adr.sh` sólo si hubiera ADR — no lo hay, y ESO condition por efecto no aplica acá).

**Delivery strategy:** forecast ≈1100 authored lines (addition + deletion) → **`ask-on-risk`** con `feature-branch-chain`. Slices: **PR1** = B (preflight hubble + docs de net-probe), **PR2** = C1 (el estándar), **PR3** = C2 (script + tests + gate de CI), **PR4** = C3 (cierre: TILs + `AGENTS.md`). Límites de slice y commits que los sostienen se registran acá a medida que aterrizan. Nunca push/PR/merge sin orden explícita.

**Mirror:** Engram topic `odd/agent-live-verification-harness/tasks` — **PENDING**: no hay herramientas de memoria disponibles en la sesión de redacción. Se espeja al abrir el worktree.

**Non-goals:** no tocar runtime (cilium, helm-release, CNPs, observabilidad); no crear una skill paralela a `net-probe`; no habilitar pods de prueba creados por el agente; no suspender `flux-system` ni las capas de controladores (`layer-01-crds`, `layer-02-controllers-core`, `layer-03-controllers-extended`); no construir un harness genérico de `kubectl port-forward`; no construir preview environments con ResourceSet (follow-up separado); no construir un cluster kind; no escribir un ADR; no mergear nada para poder testear; no push/PR/merge sin orden; no valores de secretos en ningún paso.

---

## Objective

Que probar en vivo desde un worktree no produzca **falsos verdes** ni **falsos negativos**, en los dos ejes que hoy los producen:

1. **B — veredicto de red:** un relay de Hubble inalcanzable no puede degradar silenciosamente a "sin drops" (hoy `attach_hubble` sólo loguea un WARNING y sigue). Un FAIL debe citar `DROPPED` o declararse **INCONCLUSIVE**.
2. **C — testing desde worktree:** `kubectl apply -f` de manifiestos del worktree es un falso verde, porque Flux reconcilia desde `main` y **revierte**. El estándar tiene que hacer explícita la transferencia temporaria de ownership, y el flujo tiene que permitir **testear antes de mergear** sin romper la reconciliación de `main`.

## Problem (auditado 2026-10-19/20, read-only, evidencia observada)

- **P1 — el relay no es obligatorio para el veredicto, pero el CLI del host sí lo necesita.** `kubectl -n kube-system exec ds/cilium -- hubble observe --verdict DROPPED --since 5m --last 3` devolvió exit 0 y un flujo real (`policy-verdict:none EGRESS DENIED` blackbox→ntfy). El `connection refused [::1]:4245` es del CLI **del host**, no del veredicto. El Service `hubble-relay` (ns `kube-system`) expone **puerto 80** con targetPort 4245 — un forward `4245:4245` falla; el correcto es `4245:80` sobre un puerto local no privilegiado.
- **P2 — la degradación es silenciosa.** `tests/network/zero-trust-smoke.sh:172` (`attach_hubble`) intenta el exec in-cluster y, si falla, **loguea un WARNING y sigue** (`:176-179`). No hay preflight, no hay semántica de inconcluso, no hay cleanup de un forward que quedó colgado.
- **P3 — `kubectl apply -f` es un falso verde.** Evidencia T10.3: los layers 02/03/05 se suspendieron para verificar en vivo y, al reanudarlos, Flux **revirtió** Provider, topic y Secret a `main@sha1:8f558e40`. El worktree tenía el cambio; el cluster tenía `main`.
- **P4 — propagación de identidad de Cilium > 8s.** Evidencia T10.4 (commit `356f4e1`): tras `kubectl label pod`, el primer probe a 8s devolvió stale; el A/B/C de registro usó 20s. Una ventana de probe de 8s produce falsos negativos.
- **P5 — la doctrina vigente dice lo contrario de lo que se necesita.** `docs/conventions/worktree-workflow.md` §1: *"**Testing** (live cluster): does it behave? Smoke tests in `tests/`, post-merge."* Eso es exactamente el workflow-intent que se quiere derogar.
- **P6 — el port-forward ya está prohibido para agentes.** `docs/adr/080-agent-observer-read-only-access.md` (Proposed) §3 declara denegaciones **estructurales**: no `secrets`, no `configmaps`, no subresources — explícitamente **`pods/portforward`**, `pods/exec`, `pods/attach`, `*/proxy`; y §1 *"Agents never receive the admin kubeconfig."* Un harness de port-forward para agentes sería construir lo que ese ADR prohíbe.
- **P7 — gap en ADR-080.** Su ClusterRole no incluye ninguna vía de lectura de flow telemetry (Hubble es gRPC, no un recurso de k8s; `pods/exec` y `pods/portforward` están denegados). Bajo ADR-080 tal como está redactado, un agente **no tiene camino RBAC a un veredicto de Hubble**. Es una decisión del ADR-080, no de este task; se anota en el `## Log` con trigger.
- **P8 — el contrato de secrets prohíbe manifiestos sin dueño.** `docs/conventions/external-secrets-contract.md` (ADR-088, en merge): un `ExternalSecret` sin entrada de contrato es `unknown-manifest` → **ERROR** que falla el pr-gate vía `scripts/validate-secrets-contract.sh`. Un namespace de preview que renderice un `ExternalSecret` cae en error de auditoría o contamina el contrato. El store es `ClusterSecretStore` (`openbao-store`) y la policy de ESO lee todo `k8s/*`: el problema **no** es alcanzar el store, es el ownership del contrato.

## Decision frame — la invariante de ownership

**Flux tiene ownership exclusivo por `(kind, namespace, name)`**, vía field manager + label `kustomize.toolkit.fluxcd.io/name`. Consecuencia dura y no negociable:

> Si `main` ya posee un objeto, ningún test en vivo de un cambio a ese objeto puede convivir con la reconciliación de `main` sobre el mismo objeto. Sólo hay tres salidas: **(a) namespace disjunto**, **(b) transferencia temporaria de ownership**, **(c) segundo cluster.**

Todo "testear antes de mergear" cae en una de las tres. Ese es el marco; los modos del script son implementaciones de (a), (b) o (c). **ResourceSet no resuelve esta invariante**: el guide de Flux Operator despliega en un namespace de preview dedicado con un ServiceAccount scoped — o sea modo (a). ResourceSet resuelve *provisioning y ciclo de vida*, no *ownership* (ver `preview-environments-resourceset.md`).

## Standards adopted

**S-A — El port-forward es ceremonia de shell humano.** `net-probe` ya declara *"pod creation stays user-shell"*; la regla se generaliza a **"pod creation *y* port-forwards stay user-shell"**. El agente emite el comando exacto y exige el veredicto pegado; nunca lo corre él. Ningún allowlist de agente gana `kubectl port-forward` ni `kubectl exec`. Esto no es una preferencia: es ADR-080 §1/§3.

**S-B — Un FAIL cita `DROPPED` o es INCONCLUSIVE.** Tres veredictos posibles, sin cuarto: `DROPPED` encontrado, sin drops (veredicto válido), **INCONCLUSIVE** (relay/forward no responde). Un timeout de curl nunca concluye "policy denied".

**S-C — La fuente de preview tiene el mismo `kind` que la `sourceRef` dueña.** Derivado, nunca hardcodeado: el script lee `spec.sourceRef.kind` de la Kustomization bajo test. Hoy producción es `GitRepository/flux-system` (branch `main`) → el preview usa `GitRepository` + **`ref.commit: <sha>`** (inmutable, no `ref.branch`). Cuando la migración OCI/`gitless` active (ADR-009 + las fuentes `*-oci.yaml` comentadas en `sources/kustomization.yaml`), el preview la sigue sin cambios. **Nunca `tag: latest`**; si es OCI, digest.

**S-D — Cuatro modos, elegidos por scope.**

| Modo | Qué prueba | Toca `main` |
| :--- | :--- | :--- |
| `dry-run` | render + schema + admisión + diff (`flux build` + `kubectl apply --dry-run=server` / `flux diff`) | No |
| `preview-ns` | workload namespaced, en `preview-<id>` — ownership disjunto, **sin suspender nada** | No |
| `shadow-source` | cluster-scoped o mismo nombre — suspend de la capa dueña + fuente sombra desde el sha + Kustomization sombra | Sí, ventana time-boxed |
| `kind` | paridad de policy-engine / destructivo | No (aislado) — **diferido**, ver Tasks |

**S-E — `preview-ns` se niega en cuatro condiciones.** (1) el render trae `CNP`/`CCNP` — un namespace nuevo es default-deny (ADR-040) y el resultado sería un falso negativo de red; (2) el render trae `ExternalSecret` — el contrato lo prohíbe (P8), verificado llamando a `scripts/validate-secrets-contract.sh` sobre el render; (3) el render trae objetos cluster-scoped; (4) el nombre resultante sale del vocabulario cerrado `<app>-<responsibility>`. En cualquiera de los cuatro, cae a `shadow-source`.

**S-F — Allowlist de capas suspendibles.** `layer-04-configs`, `layer-05-apps`. Nunca `flux-system`, `layer-01-crds`, `layer-02-controllers-core`, `layer-03-controllers-extended`. Allowlist, no denylist: una denylist es un olvido esperando a pasar.

**S-G — El revert se assertea, no se loguea.** El script compara `kustomize.toolkit.fluxcd.io/name` + `status.lastAppliedRevision` de vuelta a `main@sha1:<sha>` y el hash del recurso pre-ventana. Exit ≠ 0 si la capa sigue suspendida o la revisión no volvió a `main`.

**S-H — La branch se verifica pusheada.** Flux resuelve el ref in-cluster; un commit local no pusheado hace que el cluster testee un sha más viejo (falso verde clásico). El script compara `git rev-parse HEAD` contra el sha de la branch remota y **falla con mensaje claro** si no coincide.

**S-I — `prune: true` en la sombra es peligroso.** La sombra setea `spec.targetNamespace` y el script **rechaza** `prune: true` cuando el namespace de la sombra == el de la Kustomization dueña. La sombra no hereda `dependsOn`.

**S-J — Suspendido es un estado paginable, no un estado del script.** Flux no tiene auto-resume; el trap sólo cubre la vida del script. Regla de close-out: **`flux get kustomizations -A` sin ningún `SUSPENDED=True` antes de terminar cualquier sesión**, mismo rango que verificar el revert. Red adicional (follow-up, no en este task): alerta sobre `gotk_resource_info{customresource_kind="Kustomization",suspended="true"}` > N minutos.

**S-K — La frontera de permisos es el script, no el binario.** Se allowlistea **un** recurso por script; `flux suspend/resume`, `kubectl apply/delete`, `flux build` viven adentro. Cero permisos de mutación crudos en allowlists de agente.

**S-L — Sin ADR.** Verificado: no contradice ni supersede ningún ADR y no introduce path family nueva (ADR-073 no aplica). El precedente de protocolo operativo sin ADR es `docs/conventions/netshoot-probe-standard.md`. Lo único que cambia es la doctrina de `worktree-workflow.md` §1, y una convención corrige su propia doctrina sin ADR. Si en el futuro se quiere rango de ADR, el próximo libre es **089** (088 tomado por ADR-088 Secret Payload Contract; 087 por ADR-087 Base Integrity — PR #77 abierto; 086 por ADR-086 Cilium peer selection; 085 por ADR-085 app-template).

---

## Specs

- **S1** (verbatim): "B — Hubble relay preflight
  Problem: the agent needs a repeatable preflight so a missing relay port-forward never becomes a false "policy denied".
  Ideas:
  - Extend net-probe instead of creating a new skill; keep one authority.
  - Mandatory preflight: resolve the relay Service/port, start kubectl port-forward -n kube-system svc/hubble-relay ... with a readiness gate, point the CLI at it (local port / --server), run hubble observe --verdict DROPPED, cleanup with a trap.
  - Every FAIL must cite DROPPED; an unreachable relay is inconclusive, never a policy verdict.
  - Harness permission: allow a bounded kubectl port-forward as read-only; do not allow agent-created test pods.
  - Add a short pointer in docs/guides/testing-and-validation.md."
- **S2** (verbatim): "C — Worktree inline testing
  Problem: applying worktree manifests with kubectl apply -f gets reverted by Flux; the standard must make the suspend/apply/test/resume cycle explicit.
  Ideas:
  - New docs/conventions/worktree-inline-testing.md + pointer in testing-and-validation.md.
  - Protocol: identify the owning Kustomization (kustomize.toolkit.fluxcd.io/name / flux tree), snapshot, suspend, render (kustomize build / helm template), apply, test, flux resume + flux reconcile, verify the revert, record the window.
  - Cluster-scoped resources (CCNP/CRD): suspension is mandatory; a scratch namespace is not enough.
  - Optional scripts/worktree-inline-test.sh: --confirm, trap to resume on failure, logs under /tmp/opencode, never suspend flux-system or the Flux controllers, no force-push/rewrite.
  - Alternatives: disposable kind cluster for pure app tests; not for cluster-scoped policy."
- **S3** (verbatim): "B: no crear una skill nueva. net-probe ya es la autoridad de "Hubble is the verdict"; una skill paralela te va a hacer elegir la equivocada. El preflight tiene que ser obligatorio y con cleanup, no un "si falla, probá port-forward"."
- **S4** (verbatim): "C: empezá doc-only, con un script opcional después. El estándar tiene que decir explícitamente que kubectl apply -f solo es un falso verde; la suspensión y el resume son parte del protocolo, no un workaround."
- **S5** (verbatim): "Split: yo lo pondría como un solo ODD task (agent-live-verification-harness) con dos work units, B y C. Comparten el mismo problema —probar live sin que Flux te pise— y no tocan runtime. Si querés reviews separados, se parte en dos tasks."
- **S6** (verbatim): "A: se puede setupear un 'harness' para que los agentes hagan 'kubectl port-forward' para los given services que se necesiten? o no?"
- **S7** (verbatim): "A1: hedaascale esta casi listo, deberiamos esperar a configurarlo para los agentes lo usen como SSOT y bypasseando completmanete la encesidad de hacer kubectl port-forward commands?"
- **S8** (verbatim): "B: necesito una manera de desarrollar y testear en el worktree sin depender ni romper flux main reconciliation, las mecanicas quedan en vos, aunque tenes que comunicarmelas y breakthrough. Pero NO ES VIABLE el tener que mergear obligatoriamente para testear si el codigo del worktree esta funcionando; se debe TESTEAR ANTES DE MERGEAR. Ese es el 'workflow intent' que quiero tratar de implementar."
- **S9** (verbatim): "1: la alerta kustomizatiojn dejala como follow-up."
- **S10** (verbatim): "3: tengo 'feat/secrets-payload-contract' a punto de crear PR y mergear, queres hacer read-only del trabajo que hizo? ya que define muchos estandares relaiconados a openbao Y external-secrets-operator y no quiero tener problemas con ese estandar y config del cluster en este ODD."
- **S11** (verbatim): "si, estoy de acuerdo con la nota corta en el log del task principal; escribí el ODD"
- **S12** (derivada de S6+S7+P6): el harness de port-forward **no se construye**, porque `pods/portforward` es denegación estructural de la identidad de agente (ADR-080 §3) y §1 prohíbe el kubeconfig admin. El port-forward es ceremonia user-shell.
- **S13** (derivada de S8+la invariante): "testear antes de mergear" se implementa con la branch como vehículo — `dry-run` siempre primero, `preview-ns` cuando el objeto es namespaced y pasa los cuatro rechazos de S-E, `shadow-source` cuando no. Nunca mergear para poder testear.
- **S14** (derivada de S9): la alerta de Kustomization suspendida **no** entra en este task; va como follow-up con trigger nombrado.
- **S15** (derivada de S10+P8): el estándar de C no puede inventar reglas paralelas sobre secrets; `preview-ns` reusa `scripts/validate-secrets-contract.sh` y se niega ante `ExternalSecret`.

---

## Tasks

| ID | Task | Specs | Route | Commit |
| :--- | :--- | :--- | :--- | :--- |
| B1 | `scripts/hubble-verdict.sh` — ceremonia user-shell con readiness gate sobre `svc/hubble-relay 4245:80`, `--server localhost:4245` explícito, trap + pidfile (nunca `pkill -f`), exit `0`=DROPPED / `1`=sin drops / `2`=INCONCLUSIVE; seam inyectable para el forward | S1, S3, S12, S-B | delegated (writer + tests) | `feat(harness): add a deterministic hubble verdict preflight` |
| B2 | `tests/network/zero-trust-smoke.sh` fail-closed: `attach_hubble` propaga `2` como INCONCLUSIVE en vez de WARNING silencioso | S1, S3, S-B | delegated (writer + tests) | `fix(smoke): fail closed when the hubble verdict is unreachable` |
| B3 | `net-probe` SKILL + `netshoot-probe-standard.md`: preflight obligatorio, cleanup, "port-forward y pod creation son user-shell", vocabulario de veredictos; puntero en `testing-and-validation.md` | S1, S3, S12 | delegated (docs) | `docs(net-probe): make the hubble preflight mandatory and user-shell` |
| C1 | `docs/conventions/worktree-inline-testing.md`: la invariante de ownership, los cuatro modos, los cuatro rechazos de `preview-ns`, el vocabulario de "falso verde", el protocolo completo; corrección de `worktree-workflow.md` §1; puntero en `testing-and-validation.md` | S2, S4, S8, S13, S15 | delegated (docs) | `docs(conventions): add the worktree inline testing standard` |
| C2 | `scripts/worktree-inline-test.sh` — `--mode dry-run\|preview-ns\|shadow-source`, `--confirm`, preflight de revisión y suspensión, allowlist de capas (S-F), rechazos de `preview-ns` (S-E, con el validador del contrato), derivación de `sourceRef.kind` (S-C), verificación de push (S-H), rechazo de `prune` colisionante (S-I), trap de resume, aserción de revert (S-G), exit ≠ 0 si queda algo suspendido (S-J) | S2, S4, S8, S13, S15, S-C…S-J | delegated (writer + tests) | `feat(harness): test worktree manifests without merging` |
| C3 | `tests/harness/run.sh` + `fixtures/` — fixture-driven, sin cluster, binarios `flux`/`kubectl` stubbeados; un step de GATE en `.forgejo/workflows/pr-gate.yaml` | S2, S4, S13 | delegated (writer + tests) | `test(harness): cover the inline-test refusals offline` |
| C4 | Cierre de discoverability y aprendizajes: 2 TILs (el falso verde de `kubectl apply -f`; propagación de identidad Cilium > 8s) + una línea en `AGENTS.md` `### Other References` | S2, S4 | delegated (docs) | `docs(harness): record the inline-testing traps` |
| D1 | **Diferido con trigger.** Modo `kind`: paridad de policy-engine para cambios de CNP/CCNP destructivos. Trigger: el primer cambio de CNP/CCNP que no se pueda validar con `dry-run` + la matriz viva. No se implementa acá | S2 | — | — |
| E1 | **Follow-up, no en este task.** Alerta sobre Kustomization suspendida (`gotk_resource_info{...suspended="true"}`) > N min, patrón `CronJob` + ntfy ya establecido por el audit de secrets. Trigger: cierre de este task | S9, S14, S-J | — | — |

**Orden:** B1 → B2 → B3 → C1 → C2 → C3 → C4. Slices: PR1 = B1–B3, PR2 = C1, PR3 = C2–C3, PR4 = C4.

---

## Task detail

**B1 — el script.** El `port-forward` apunta a `svc/hubble-relay` puerto **80** (targetPort 4245) con puerto local **4245** (no privilegiado), que es el default del CLI, y se pasa `--server localhost:4245` explícito para no depender del default. Readiness gate: loop acotado hasta que el listener responda, con timeout duro. Cleanup por trap + pidfile — **nunca `pkill -f 'kubectl port-forward'`**, que mata el shell que lo invocó (`docs/til/2026-10-18-tea-forgejo-clusterip-access.md:42`). El seam de test permite inyectar el comando de forward y un stub de `hubble`, para poder probar los tres exit codes sin cluster.

**B2 — fail-closed.** `attach_hubble` deja de degradar a WARNING: llama al script y, ante `2`, marca la corrida como INCONCLUSIVE y sale ≠ 0. El mensaje nombra la causa ("relay inalcanzable: veredicto inconcluso, no un veredicto de policy").

**B3 — autoridad única.** `net-probe` sigue siendo la única autoridad: no se crea skill nueva (S3). Se documenta el preflight, el vocabulario de tres veredictos, y la generalización user-shell. `netshoot-probe-standard.md` es la autoridad del procedimiento.

**C1 — el estándar.** Empieza por nombrar la invariante de ownership y la tabla de los cuatro modos. Debe decir explícitamente que `kubectl apply -f` **solo** es un falso verde, y que la suspensión y el resume **son parte del protocolo, no un workaround**. Incluye la regla de close-out (S-J) y la corrección de `worktree-workflow.md` §1 (que hoy dice "post-merge"). Cross-referencia a `external-secrets-contract.md` y a `netshoot-probe-standard.md`.

**C2 — el script.** Mecánica del modo `shadow-source`: `flux build kustomization <name> --path <worktree-path>` para render parity (nunca `kustomize build` crudo — el falso verde es aplicar un render distinto al de Flux), luego `GitRepository` sombra con `ref.commit: <sha verificado>` y `Kustomization` sombra con el mismo `path`, `spec.targetNamespace`, sin `dependsOn`, `prune` rechazado si colisiona. Suspend sólo de la capa dueña (allowlist S-F), nunca de `flux-system` ni controladores. Cierre: borrar la sombra, `flux resume` + `flux reconcile`, aserción de revert, y fallo explícito si quedó alguna suspensión.

**C3 — tests.** Casos mínimos, todos offline: rechazo de capa fuera de la allowlist; rechazo de `prune: true` con namespace colisionante; rechazo de `preview-ns` con `CNP`/`CCNP`; rechazo de `preview-ns` con `ExternalSecret` (stub del validador del contrato devolviendo ≠ 0); fallo cuando la branch no está pusheada; fallo cuando el revert no volvió a `main`; fallo cuando queda una capa suspendida; derivación correcta de `sourceRef.kind` (Git hoy, OCI cuando corresponda). Un step nuevo en `pr-gate.yaml` corre `tests/harness/run.sh`, siguiendo el precedente del step "Payload contract (GATE)" de `feat/secrets-payload-contract`.

**C4 — cierre.** Dos TILs y una línea de discoverability en `AGENTS.md`. Sin reestructurar nada.

---

## Acceptance criteria

1. **B:** desde shell fría, el preflight produce `DROPPED` o **INCONCLUSIVE de forma explícita**; un relay inalcanzable nunca produce un veredicto de policy; el cleanup no deja port-forwards colgados. Smoke-test determinista: apuntar el preflight a un Service inexistente → INCONCLUSIVE rápido + cleanup verificado.
2. **B:** ningún allowlist de agente gana `kubectl port-forward` ni `kubectl exec`; el skill emite el comando para shell humano.
3. **C:** un test inofensivo (ConfigMap en una capa suspendida) demuestra `apply → test → resume → revert`, y el chequeo final prueba **cero** Kustomizations suspendidas — no se confía en el trap.
4. **C:** el modo `shadow-source` deriva `sourceRef.kind` de la capa dueña y nunca lo hardcodea; con producción en Git, usa `GitRepository` + `ref.commit`.
5. **C:** `preview-ns` se niega ante `CNP`/`CCNP`, `ExternalSecret`, objetos cluster-scoped, o nombre fuera del vocabulario — y cae a `shadow-source` con mensaje que nombra el motivo.
6. **C:** `git status` limpio al terminar cualquier corrida; ninguna Kustomization en estado suspendido; el reporte de la ventana nombra revisión de origen, sha de la branch, hash pre/post y el resultado de la aserción de revert.
7. **C:** `bash tests/harness/run.sh` pasa y está wireado como GATE en `pr-gate.yaml`.
8. **Docs:** `worktree-workflow.md` §1 ya no dice que el testing live es post-merge; `testing-and-validation.md` apunta a ambos artefactos nuevos; ninguna regla de secrets paralela al contrato de ADR-088.

---

## Risks

- **C2 — alto (item 5 + item 6).** `shadow-source` suspende la reconciliación de una capa viva: un resume fallido la deja congelada y el cluster deriva de `main` en silencio. Mitigación: allowlist de capas (S-F), prohibición de `flux-system`/controladores, trap + aserción de revert (S-G), fallo explícito ante suspensión remanente (S-J), y verificación independiente del slice.
- **C2 — alto (item 1, potencial).** `prune: true` mal apuntado borra objetos vivos. Mitigación: rechazo cuando el namespace de la sombra == el de la capa dueña (S-I) + `spec.targetNamespace` explícito.
- **B1 — medio.** Un script de veredicto mal hecho puede **crear** el falso negativo que dice arreglar. Mitigación: exit code dedicado a INCONCLUSIVE, readiness gate con timeout, y fail-closed en el smoke matrix.
- **C2 — medio.** `preview-ns` puede producir un falso negativo de red si el namespace nuevo no está cubierto por los selectores CNP (ADR-040). Mitigación: rechazo ante `CNP`/`CCNP` en el render (S-E.1). Es la mayor fuente potencial de veredictos falsos del diseño.
- **C2 — medio.** El render de preview puede romper el vocabulario cerrado de nombres de ADR-088. Mitigación: rechazo (S-E.4).
- **Proceso — bajo.** Branchear antes del merge de `feat/secrets-payload-contract` produce conflictos en `AGENTS.md` y `pr-gate.yaml` y rompe C2 (validador inexistente). Mitigación: base gate hard.
- **Proceso — bajo.** `main` local stale (`f81124e` vs `forgejo/main b491cfa`) haría que el worktree nazca de una base vieja. Mitigación: fast-forward o branchear desde `forgejo/main`.

---

## Log

**L1** (verbatim, request original de la sesión de propuesta):

```
# Fresh-session prompt — live-verification harness (B + C)

 Context

 - Repo: homelab GitOps (Forgejo canonical, Flux CD). Work in a NEW worktree; do not reuse the T10 alerts
   worktree.
 - T10 alerts-pipeline is complete on fix/alerts-pipeline-t10 (PR #61). Do not reopen it or mix these changes
   into it.
 - This session is for two harness improvements:
     - B: Hubble relay preflight for the net-probe skill.
     - C: Worktree inline testing standard for Flux-managed resources.
 - Read first:
     - AGENTS.md (worktrees human-only, Forgejo canonical, no push/PR/merge without order).
     - docs/guides/testing-and-validation.md (L1–L6; live probe standard).
     - The net-probe skill (resolve its SKILL.md from the skill registry) and
       docs/conventions/netshoot-probe-standard.md.
     - odd/tasks/fix-alerts-pipeline.md — T10.3/T10.4 evidence (Flux revert, blackbox identity propagation).
 - Do not implement yet. Produce a concise ODD proposal/task scope: goal, non-goals, work units, files,
   acceptance criteria, risks, task-split recommendation. Ask before writing.

 Evidence to anchor the reasoning

 - kubectl apply -f alone is insufficient: Flux reconciles from main; after resuming layers 02/03/05 it
   reverted the Provider, topic and Secret to main@sha1:8f558e40.
 - Cilium identity propagation after kubectl label pod took >8s; an 8s probe window produced false negatives.
   The A/B/C evidence used 20s.
 - hubble observe fails with connection refused [::1]:4245 unless the relay is port-forwarded; without it, a
   zero-drop claim is inconclusive.
 - net-probe already owns "Hubble is the verdict, the probe is the stimulus"; test-pod creation is a
   user-shell action.
 - T10.4 blackbox: pod-level athanor.io/scrape-target: "pod" fixed the probe; ccnp-metrics-target-ingress
   admits blackbox.

 B — Hubble relay preflight

 Problem: the agent needs a repeatable preflight so a missing relay port-forward never becomes a false
 "policy denied".
 Ideas:
 - Extend net-probe instead of creating a new skill; keep one authority.
 - Mandatory preflight: resolve the relay Service/port, start kubectl port-forward -n kube-system
   svc/hubble-relay ... with a readiness gate, point the CLI at it (local port / --server), run hubble
   observe --verdict DROPPED, cleanup with a trap.
 - Every FAIL must cite DROPPED; an unreachable relay is inconclusive, never a policy verdict.
 - Harness permission: allow a bounded kubectl port-forward as read-only; do not allow agent-created test
   pods.
 - Add a short pointer in docs/guides/testing-and-validation.md.

 Open questions: exact local port (avoid privileged 80), where the harness permission lives, how to
 smoke-test the preflight without a live failure.

 C — Worktree inline testing

 Problem: applying worktree manifests with kubectl apply -f gets reverted by Flux; the standard must make the
 suspend/apply/test/resume cycle explicit.
 Ideas:
 - New docs/conventions/worktree-inline-testing.md + pointer in testing-and-validation.md.
 - Protocol: identify the owning Kustomization (kustomize.toolkit.fluxcd.io/name / flux tree), snapshot,
   suspend, render (kustomize build / helm template), apply, test, flux resume + flux reconcile, verify the
   revert, record the window.
 - Cluster-scoped resources (CCNP/CRD): suspension is mandatory; a scratch namespace is not enough.
 - Optional scripts/worktree-inline-test.sh: --confirm, trap to resume on failure, logs under /tmp/opencode,
   never suspend flux-system or the Flux controllers, no force-push/rewrite.
 - Alternatives: disposable kind cluster for pure app tests; not for cluster-scoped policy.

 Open questions: one ODD task with two work units vs two tasks; doc-only vs script; how to record the revert;
 how to test the standard with a harmless ConfigMap in a suspended layer.

 Deliverable

 - Proposed task split, files to touch, acceptance criteria, risks.
 - No implementation, no cluster mutation, no push/PR/merge in this session.
 - No secret values. Worktrees are human-only.
 Ideas para racionalizar
 - B: no crear una skill nueva. net-probe ya es la autoridad de "Hubble is the verdict"; una skill paralela
   te va a hacer elegir la equivocada. El preflight tiene que ser obligatorio y con cleanup, no un "si falla,
   probá port-forward".
 - C: empezá doc-only, con un script opcional después. El estándar tiene que decir explícitamente que kubectl
   apply -f solo es un falso verde; la suspensión y el resume son parte del protocolo, no un workaround.
 - Split: yo lo pondría como un solo ODD task (agent-live-verification-harness) con dos work units, B y C.
   Comparten el mismo problema —probar live sin que Flux te pise— y no tocan runtime. Si querés reviews
   separados, se parte en dos tasks.
 - Criterio de aceptación de C: un test inofensivo (ConfigMap en una capa suspendida) demuestra apply → test
   → resume → revert, sin dejar ninguna Kustomization suspendida.
 - Criterio de aceptación de B: desde una shell fría, el preflight produce DROPPED o inconclusive de forma
   explícita, y el cleanup no deja port-forwards colgados.
   Follow-ups fuera de este worktree: VMSingle (/tmp/opencode/vmsingle-crashloop-t10-handoff.md), Hubble
   relay, forgejo-pat, y la re-provisión de phone.
```

**L2** (verbatim): "bueno, pero, cual es la decision entocnes? A: se puede setupear un 'harness' para que los agentes hagan 'kubectl port-forward' para los given services que se necesiten? o no? A1: hedaascale esta casi listo, deberiamos esperar a configurarlo para los agentes lo usen como SSOT y bypasseando completmanete la encesidad de hacer kubectl port-forward commands? B: necesito una manera de desarrollar y testear en el worktree sin depender ni romper flux main reconciliation, las mecanicas quedan en vos, aunque tenes que comunicarmelas y breakthrough. Pero NO ES VIABLE el tener que mergear obligatoriamente para testear si el codigo del worktree esta funcionando; se debe TESTEAR ANTES DE MERGEAR. Ese es el 'workflow intent' que quiero tratar de implementar."

**L3** (verbatim): "tomemos todas las decisiones necesarias antes de crear el ODD para implementar esto. A: OCI siempre es mejor, no? o recomendarías git branch? analizá B: La impelmentacion de flux requeriria integrar ResourceSet? tira el explore de forgejo compatibility que propusiste como necesario y verificable. C: algo mas?"

**L4** (verbatim): "1: la alerta kustomizatiojn dejala como follow-up. 2: que recomendas? analiza la decision y decidí la mejor implementacion. 3: tengo 'feat/secrets-payload-contract' a punto de crear PR y mergear, queres hacer read-only del trabajo que hizo? ya que define muchos estandares relaiconados a openbao Y external-secrets-operator y no quiero tener problemas con ese estandar y config del cluster en este ODD."

**L5** (verbatim): "si, estoy de acuerdo con la nota corta en el log del task principal; escribí el ODD"

**L6** (evidencia verificada en la sesión de propuesta, read-only):

- `git branch --contains 3a860ca` → sólo `fix/alerts-pipeline-t10`; `forgejo/main` contiene `3a860ca` vía el merge `b491cfa` (PR #61); `main` local = `f81124e`. **El merge está en Forgejo, no en `main` local.** `forgejo/main` avanzó luego a `949bbdc` (`fix(forgejo-networking): allow flux source-controller ssh through cnp`).
- Estado de `main` local: divergido (9 commits locales sin remote, 61 commits de `forgejo/main` ausentes) → fast-forward imposible; ver el base gate arriba.
- `feat/secrets-payload-contract` avanzó de `f669617` a `bb3b1f5` y **no está contenido en ningún remote** (no mergeado).
- `kubectl -n kube-system exec ds/cilium -- hubble observe --verdict DROPPED --since 5m --last 3` → exit 0, devolvió `blackbox-exporter/... <> ntfy/... policy-verdict:none EGRESS DENIED (TCP Flags: SYN)`.
- `kubectl -n kube-system get svc hubble-relay` → `ClusterIP 10.43.192.89`, `PORT(S) 80/TCP`, selector `k8s-app=hubble-relay`. **El Service expone 80, no 4245.**
- `flux get kustomizations -A` → 6 Kustomizations (`flux-system`, `layer-01-crds`, `layer-02-controllers-core`, `layer-03-controllers-extended`, `layer-04-configs`, `layer-05-apps`), todas `main@sha1:8f558e40`, `SUSPENDED False`.
- `clusters/athanor/05-applications.yaml`: `path: ./apps`, `prune: true`, `wait: true`, `timeout: 5m`, `dependsOn: layer-04-configs`, `sourceRef: GitRepository/flux-system`.
- `clusters/athanor/sources/forgejo-git.yaml`: `url: ssh://git@forgejo.athanor.local:2222/forgejo_admin/athanor.git`, `secretRef: flux-system`, `ref.branch: main`. Las fuentes `*-oci.yaml` están **comentadas** en `sources/kustomization.yaml` (piloto).
- `tests/network/zero-trust-smoke.sh:172` (`attach_hubble`) con fallback WARNING en `:176-179`.
- Flux Operator `v0.57.0` instalado; CRDs `ResourceSet` y `ResourceSetInputProvider` presentes con tipos `GiteaBranch`/`GiteaTag`/`GiteaPullRequest`.
- ADR-080 (Proposed) §1/§3: prohibición del kubeconfig admin y denegación estructural de `pods/portforward`, `pods/exec`, `pods/attach`, `*/proxy`; el ClusterRole no incluye ninguna vía de lectura de flow telemetry.
- ADR-088 + `docs/conventions/external-secrets-contract.md`: store `ClusterSecretStore` `openbao-store`; policy de ESO lee todo `k8s/*`; `unknown-manifest`/`missing-manifest` son ERROR del audit; `scripts/validate-secrets-contract.sh` corre como GATE en `pr-gate.yaml`.

**L7 — Nota corta: gap de ADR-080 (decisión del ADR, no de este task).**

`docs/adr/080-agent-observer-read-only-access.md` promete "eyes without hands", pero su ClusterRole no otorga ninguna vía de lectura de flow telemetry, y las dos vías prácticas (`pods/exec`, `pods/portforward`) están denegadas por diseño. Bajo ADR-080 tal como está redactado, un agente **no puede auto-servirse un veredicto de Hubble**.

Opciones cuando el ADR pase de Proposed a Accepted (no antes):
- **(a)** declarar explícitamente que los veredictos de flow quedan **human-relayed** (es el status quo que el propio Context del ADR describe como aceptado);
- **(b)** documentar un **productor declarativo in-cluster** cuyo resultado sea legible por el observer — y como el observer no lee `configmaps` ni `pods/log`, la única superficie RBAC-compatible es **fase/estado de pod** (Job → `pod.status.phase`) o **`VMProbe`** (que sí está en el ClusterRole); el patrón `CronJob` + ntfy del audit de secrets es el precedente.

**Trigger:** cuando ADR-080 pase de `Proposed` a `Accepted`, resolver (a) o (b) dentro del ADR-080. Este task no lo resuelve y no debe pre-emptarlo: por eso B1/B2/B3 tratan el veredicto como ceremonia user-shell y no como capacidad del agente.
