# ODD Spec (follow-up, no iniciado): preview environments con Flux Operator ResourceSet

**Status:** **NO INICIADO.** Follow-up registrado desde `odd/tasks/agent-live-verification-harness.md`. Este archivo preserva la evidencia verificada y el trigger; **Specs, Tasks y Delivery strategy se escriben sólo cuando el trigger dispare**.
**Route:** sin worktree asignado. Cuando se active: worktree dedicado, branch `feat/preview-environments-resourceset`.
**Authorized by:** no autorizado todavía. El usuario acordó (2026-10-19/20) que este follow-up se registre como doc separado en vez de una línea de Log, por shelf life de la evidencia de fuente primaria.

## Objective (a validar cuando dispare)

Previews automáticos por branch/PR para cambios de **app namespaced**: crear al abrir la branch, destruir al borrarla, con notificación — sin mergear y sin tocar la reconciliación de `main`.

## Por qué es un follow-up y no parte del harness (distinción load-bearing)

Hay dos problemas distintos, y confundirlos hace que el caso duro quede sin resolver:

| Problema | Descripción | ¿Lo resuelve ResourceSet? |
| :--- | :--- | :--- |
| **P1 — ownership** | `main` ya posee el objeto; el preview tiene que poseerlo durante la ventana. Flux tiene ownership exclusivo por `(kind, namespace, name)`. | **NO.** El guide del Operator despliega en un namespace de preview dedicado con un ServiceAccount scoped — o sea *namespace disjunto*, que es sólo una de las tres salidas. Nada en ResourceSet suspende ni transfiere ownership de un objeto existente. |
| **P2 — provisioning y ciclo de vida** | Crear por branch/PR, actualizar en cada push, destruir al borrar la branch, notificar. | **SÍ.** Es exactamente su caso de uso. |

`agent-live-verification-harness` resuelve **P1**, que es el caso difícil porque incluye cluster-scoped (CCNP, CRD, Gateway) — y eso ResourceSet no lo puede hacer. Construir P2 primero dejaría el caso duro sin resolver. Por eso: P1 primero (script + doc, sin CRDs nuevos), P2 después (este doc).

## Evidencia verificada (2026-10-19/20, read-only)

### Soporte Forgejo — verificado en tres niveles

| Nivel | Evidencia | Resultado |
| :--- | :--- | :--- |
| **CRD instalado** | `flux-operator` imagen `v0.57.0`, CRD chart `flux-operator-0.54.1`; `kubectl get crd resourcesetinputproviders.fluxcd.controlplane.io` → `spec.type` enum incluye `GiteaBranch`, `GiteaTag`, `GiteaPullRequest` | ✅ Presente en el cluster |
| **Doc upstream** | `fluxoperator.dev/docs/crd/resourcesetinputprovider/`: `GiteaBranch` *"fetches input values from Gitea/Forgejo repository branches"*; el guide `resourcesets/feature-branches/` lista `GiteaBranch`; la intro de ResourceSets dice *"integrates with services such as GitHub, GitLab, Gitea, Forgejo and Azure DevOps"*. PR upstream `controlplaneio-fluxcd/flux-operator#653` — *"operator: Add Gitea ResourceSetInputProvider for Gitea / Forgejo"* — mergeado | ✅ Soporte oficial |
| **Contrato de campos** | `spec.url`: *"For Git services, the URL should contain the GitHub repository, GitLab project, or Gitea/Forgejo repository address, including the HTTP/S scheme (`(http\|https)://`)"*; patrón `^((http\|https\|oci)://.*){0,1}$`. `spec.secretRef`: Secret con `username` + `password`, *"the password should be a personal access token that grants read-only access to the repository"*. `spec.insecure: true` obligatorio para HTTP plano | ✅ Verificable |

**Detalle operativo (distinto del camino Git actual):** el RSIP Gitea necesita **HTTP/S**, no `ssh://`. El `GitRepository/flux-system` de hoy usa `ssh://git@forgejo.athanor.local:2222/forgejo_admin/athanor.git` con `secretRef: flux-system`. El RSIP va a necesitar, o bien el hostname HTTPS (`https://forgejo.athanor.local/...`), o bien la DNS in-cluster (`http://forgejo.forgejo.svc.cluster.local:3000/...` con `insecure: true`) para no depender del gateway que hoy devuelve 403. **Es una credencial nueva**: un PAT con permiso de listar branches/PRs, separado del secret ssh existente. Nunca un PAT `write:package` (eso es del registry, no del API de git).

### Forma del guide de feature-branches (upstream)

- Namespace de preview dedicado (`app-preview`) + `ServiceAccount` `flux` en ese ns + `RoleBinding` a `admin` **scopeado a ese namespace**.
- `ResourceSetInputProvider` con `type: GiteaBranch`, `url`, `secretRef`, `filter.includeBranch: "feat/.*"`, `defaultValues`.
- Inputs exportados por los providers de branch: `inputs.id` (identificador corto derivado del branch, safe para nombres de k8s), `inputs.sha` (último commit), `inputs.branch`.
- El template del `ResourceSet` genera un `GitRepository` por branch con **`ref: commit: << inputs.sha >>`** — pinneado a commit, inmutable. (Nota: es la misma propiedad de inmutabilidad que se obtiene con OCI, pero por el camino Git. Refuerza la decisión S-C del task principal: la fuente de preview sigue el `kind` de producción.)
- Teardown al borrar la branch; notificación vía `Alert`; commit status vía `Provider` con `spec.type: gitea`.
- `flux-operator build resourceset -f <file> --inputs-from test-inputs.yaml` permite validar el template **localmente** con inputs mockeados, sin cluster.

## Decisiones ya tomadas que este follow-up hereda

- **`includeBranch: "preview/.*"` como opt-in explícito.** El repo usa `feat/`, `fix/`, `docs/`, `chore/`; un filtro amplio auto-previewearía cada branch. El preview del harness usa la branch del worktree tal cual (nada de branch `preview/*` paralela: sería doble push y drift).
- **La fuente de preview sigue el `kind` de producción** (S-C del task principal).
- **Namespace disjunto no exime del ownership para cluster-scoped:** este follow-up cubre apps namespaced; los cambios cluster-scoped siguen siendo responsabilidad del modo `shadow-source` del harness.

## Superficie nueva a revisar cuando se active

Un `ServiceAccount` con `admin` en un namespace es un objeto privilegiado nuevo (ADR-038 least-privilege). El `ResourceSet` y el `ResourceSetInputProvider` también son CRDs nuevos en el cluster. Nada de esto se crea sin una revisión explícita de RBAC y de blast radius, y sin resolver si el SA puede ser más acotado que `admin`.

## Open decisions (a resolver cuando dispare, no ahora)

1. `url` del RSIP: hostname HTTPS vs DNS in-cluster + `insecure`. Depende del estado del gateway en ese momento.
2. Credencial: nombre del PAT, alcance mínimo, y si reusa un token existente (`tea-core` ya tiene tokens) o se acuña uno nuevo (la doctrina del repo es *no* acuñar un PAT por task).
3. Alcance del SA: ¿`admin` en el ns de preview, o un Role mínimo por tipo de workload?
4. Previews: ¿un namespace por branch, o un namespace compartido con sufijo por `inputs.id`?
5. Interacción con `external-secrets-contract` (ADR-086): un `ExternalSecret` en un namespace de preview es `unknown-manifest` → ERROR del audit. ¿Se excluye el ns de preview del audit, se allowlistea, o se prohíben `ExternalSecret` en previews?
6. Interacción con las CNP/CCNP namespace-prefixed (ADR-040): un ns de preview es default-deny. ¿Quién provee las reglas de red del preview?
7. ¿Notificación por ntfy (patrón ya vivo) o commit status en Forgejo?

## Trigger

Se activa cuando se cumplan **ambas**:

1. `agent-live-verification-harness` está cerrado (P1 resuelto y en `main`); y
2. existe una necesidad concreta y repetida de previews automáticos por branch para cambios de app **namespaced** — es decir, el flujo manual de `preview-ns` del harness ya demostró ser el cuello de botella.

Sin (2) esto es infraestructura especulativa: el modo `preview-ns` del harness ya cubre el caso manualmente y sin CRDs nuevos.

## Non-goals

- No resolver P1 (ownership) — es del harness.
- No cubrir cambios cluster-scoped (CCNP/CRD/Gateway).
- No construir un cluster kind.
- No habilitar push/PR/merge automáticos.
- No tocar runtime (cilium, helm-releases, CNPs).

## Log

**L1** (verbatim): "2: que recomendas? analiza la decision y decidí la mejor implementacion."

**L2** (verbatim): "si, estoy de acuerdo con la nota corta en el log del task principal; escribí el ODD"

**L3** (decisión del orquestador, 2026-10-19/20): doc de task separado en vez de una línea de Log, porque la evidencia de fuente primaria (enum del CRD instalado, doc upstream, contrato de campos, forma del guide) tiene shelf life y una línea de Log la comprimiría con pérdida. El detalle completo vive acá; el task principal guarda una línea de puntero.
