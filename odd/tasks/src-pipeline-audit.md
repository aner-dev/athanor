# ODD: src-pipeline-audit — cerrar los gaps del audit set + firma/scan

Ronda de refining sobre el pipeline `src/*` (ODD src-image-pipeline, cerrado condicional en `81c5efdd`).
El mecanismo (assembly/import/push/pin) está probado por efecto; este round NO lo rebuilddea:
racionaliza el audit set, cierra 5 gaps de docs e implementa firma (cosign) + scan (trivy/grype).

TDD: off (house: verify by effect, `docs/conventions/ci-workflow-standard.md`).
Runner: Forgejo actions vía `fj-ex` para workflows (con run IDs como evidencia);
yamllint/kustomize/kubeconform local para manifests; Flux post-merge como verificador real.

## Specs

- S1 — Audit set (verbatim del operador; cada pregunta debe responderse con la documentación
  generada — si el ejecutor no puede, el worktree no está listo para autorizar el build/push):
```
📋 Set de preguntas de auditoría para el worker que terminó el worktree
El worker que implementó el estándar de buildah/podman/Forgejo registry debe poder responder estas preguntas con la documentación que generó. Si no puede, el worktree no está listo para autorizar el build/push.

Sobre el estándar de build (buildah/podman)

¿Qué comando exacto se usa para buildear? ¿buildah bud o podman build? ¿Por qué esa elección y no la otra?

¿El Dockerfile/Containerfile base está pinneado por digest? Si no, ¿cómo se garantiza la reproducibilidad?

¿Se usa build multi-stage? Si sí, ¿el stage final es mínimo (distroless, alpine, scratch)?

¿Cómo se pasan los secretos durante el build (si aplica)? ¿Se usa --secret de buildah/podman o variables de entorno? ¿Quedan rastros en las capas?

¿El build corre como root o rootless? Si es rootless, ¿qué configuración de subuid/subgid se documentó?

Sobre el estándar de tagging y versionado

¿Qué esquema de tags se usa? ¿latest está prohibido para push? ¿Se usa SemVer, SHA del commit, o ambos?

¿Cómo se determina la versión de la imagen? ¿Manual, desde un tag de Git, desde un archivo VERSION?

¿Qué pasa si se buildea dos veces el mismo commit? ¿Se sobrescribe el tag en el registry o falla?

Sobre el estándar de push a Forgejo registry

¿Cuál es la URL exacta del registry de Forgejo? ¿forgejo.athanor.local/v2/ o similar?

¿Cómo se autentica el push? ¿Token, basic auth, docker login? ¿Dónde vive esa credencial y cómo se protege?

¿Se firma la imagen antes del push (cosign, sigstore)? Si no, ¿está documentado como deuda pendiente?

¿Hay un paso de escaneo de vulnerabilidades (trivy, grype) antes del push? Si no, ¿por qué no?

Sobre el estándar de consumo (pull)

¿Cómo se configura un pod/deployment para hacer pull desde el registry de Forgejo? ¿Se necesita un imagePullSecret? ¿Dónde está documentado?

¿El registry es HTTP o HTTPS? Si es HTTP (por ser .local), ¿cómo se configura el insecure-registry en los nodos que harán pull?

Sobre oras CLI (tu pregunta)

Sí, oras debería estar en la documentación, pero no necesariamente como herramienta principal. oras es útil para inspeccionar artefactos OCI (listar tags, ver manifests, descargar capas sin un runtime de contenedores) y para firmar/adjuntar artefactos (SBOMs, firmas). Si tu pipeline genera SBOMs o firmas, oras es la forma más limpia de adjuntarlos a la imagen. Si no genera esos artefactos, oras es opcional pero recomendable como herramienta de diagnóstico (oras manifest fetch, oras discover). La pregunta de auditoría sería: ¿oras está documentado como herramienta de inspección/adjunción? Si no, ¿por qué se omitió?

Sobre el flujo completo (GitOps)

¿Cómo se conecta esto con FluxCD? ¿Flux detecta nuevas imágenes por tag (Image Automation) o se actualiza el manifest manualmente?

¿Qué pasa si el push falla a mitad? ¿Queda basura en el registry? ¿Hay un paso de limpieza?

Si el worker no puede responder estas preguntas con la documentación, el filtro de auditoría no se pasa. El worktree está implementado, pero no está documentado al nivel que exige tu estándar.
```
- S2 — Decisión Q1 (verbatim): "Implementar firma y scan".
- S3 — Handoff Q2 (verbatim): "crea el ODD y commitealo, yo lo ejecuto en sesion fresca,
  dame el prompt para ese ejecutor".

## Context (análisis previo, 2026-10-30 — base de este round)

- Premisas del set a corregir (medición del cluster, no opinión): en CI no se usa ni
  buildah ni podman-build (import pivot, 4 walls verificados); `latest` es OBLIGATORIO
  como tracking tag (`filterTags: ^latest$`), lo prohibido es solo-flotante; el registry
  es HTTPS con CA privada (no HTTP, no insecure-registry); el split CI/local divide
  cada pregunta de build en dos mitades.
- 5 gaps reales a cerrar: (1) `imagePullSecrets` en el checklist (portfolio lo tiene en
  `helm-release.yaml:94-95`, el estándar no lo menciona); (2) semántica de rebuild del
  mismo commit (sobrescribe — no escrito); (3) nota de confianza CA en nodos; (4) one-liner
  de secretos-en-build (no hay — zola no los necesita); (5) sección oras u omisión registrada;
  (6) línea de racional por-qué-no-SemVer/VERSION (tags salen del SHA de git en CI).
- Push-falla-midway/GC (pregunta S1 sin tarea): hoy sin historia — un push parcial deja blobs
  sin referencia y no hay GC documentado (el estándar lo parkea). T5 investiga el
  comportamiento real + documenta + propone política de GC/retención con dueño;
  implementar solo con orden explícita (puede tocar platform/retention).
- Firma+scan: cosign + trivy/grype funcionando en el workflow antes del push (S2).
  OPEN: custodia de la clave cosign (¿dónde vive la privada? OpenBao implica tocar
  platform/PKI lane: nuevo payload + `secrets/contract.yaml`). NO asumir — Ask trigger.
- Base probada (no retocar sin causa): assembly/import/push/pin, trío, workflow split,
  esquema SHA+latest, auth org-scope fail-closed. Tracker previo: `odd/tasks/src-image-pipeline.md` L1–L31.

## Constraints

- `ask-on-risk`: sin push/PR/merge sin orden explícita del operador. Nunca commitear en main directo.
- No tocar `infrastructure/`, `clusters/`, `secrets/contract.yaml` sin orden explícita;
  si T2 los necesita, reportarlo como bloqueador, no improvisar.
- SIGNAL-first para todo job nuevo (`continue-on-error: true`); GATE solo tras trial estable.
- Commits en unidades revisables (~400 líneas authored), Conventional Commits, docs junto al
  comportamiento; registrar cada commit en este doc como evidencia.
- T2 toca delivery+seguridad (firma): verificación proporcional; la promoción a GATE del scan
  requiere trial estable observado con run IDs.

## Tasks

- [x] T0 — Racionalizar el set → checklist cluster-specific (S1; corrige las 4 premisas).
  Route: inline (1 archivo docs, entendido, sin decisión abierta). Commit: `c85e5fee`.
- [x] T1 — Cerrar los gaps 1–6 en `src-image-pipeline.md` (S1; gaps del Context).
  Route: inline (1 archivo, entendido). Commit: `c85e5fee` (gaps 1–5 + SemVer/VERSION
  rationale en la checklist: tags salen del SHA de git en CI, single-user lane).
- [ ] T2 — Implementar firma cosign en el workflow pre-push (S1 firma, S2).
  Route: decide-first — Ask custodia de claves ANTES de escribir; luego inline
  (workflow + docs, un solo comportamiento; Writer trigger no aplica: ≤2 archivos).
  Recomendación del track (L4): opción (2) Actions secrets org-scope. Commit: `3fc550a7`
  (step SIGNAL + toolchain + docs; trial pendiente: secrets humanos + orden de push).
- [ ] T3 — Implementar scan trivy/grype SIGNAL pre-push (S1 scan, S2).
  Route: inline (patrón de T2, entendido; SIGNAL-first obligatorio). Commit: _pending_.
- [ ] T4 — Close-out: veredictos por pregunta del set (S1), failed/skipped/pending, prueba viva
  de firma+scan con run IDs, refresh del mirror Engram. Route: inline. Commit: _pending_.
- [ ] T5 — Push-falla + GC: investigar qué deja un push parcial, documentar el comportamiento
  real + proponer política de GC/retención con dueño (S1 push-falla). Implementar solo con
  orden explícita. Route: inline (research + docs). Commit: _pending_ (en progreso).
- [x] T6 — Estandarización procedural oras/crane + no-adopción nerdctl (extiende S1 oras).
  Route: inline (docs + comments, un solo comportamiento). Ladder crane/oras/regctl en el
  skill `forgejo-registry` + recetas en `references/push-pull.md`; `crane` documentado como
  parte del bundle `go-containerregistry` (ya pineado, sin pin propio); `nerdctl`
  explícitamente no adoptado (sin caso de uso: sin runtime en CI, podman local, k3d sobre
  podman). Commit: slice T6 (sujeto `docs(src-pipeline): T6 oras/crane ladder`; SHA en log).

## Log

- L1 — Pedido original (verbatim):
```
se estandarizó el registry standard que deben seguir todas las aplicaciones creadas por mi en src/ para buildear, pushear y usar images del registry.athanor.local? 

creé un 'audit' o 'set de preguntas' que la documentacion y la implementacion de la image-pipeline del cluster tiene que pasar, leelo y analizá si señaliza la necesidad de racionalizar y planear otro ODD plan y otro execution round de refining, set: 📋 Set de preguntas de auditoría para el worker que terminó el worktree
[...set completo en S1...]
Si el worker no puede responder estas preguntas con la documentación, el filtro de auditoría no se pasa. El worktree está implementado, pero no está documentado al nivel que exige tu estándar.
```
- L2 — Decisiones 2026-10-30 (verbatim): Q1 "Implementar firma y scan"; Q2 "crea el ODD y
  commitealo, yo lo ejecuto en sesion fresca, dame el prompt para ese ejecutor".
  Handoff: el operador ejecuta en sesión fresca; este doc es el contrato del ejecutor.
- L4 — Recomendación sesión audit 2026-10-30 (verbatim, derivada por el operador):
```
Recomendación: (2) privada+password como Actions secrets org-scope para desbloquear T2 ahora. Motivo:
 - Es la única que cierra S2 sin violar tus restricciones: no toca infrastructure/, clusters/ ni
   secrets/contract.yaml, no toca platform/PKI lane, y sigue el patrón ya probado de REGISTRY_TOKEN
   (org-scope fail-closed).
 - T0/T1 ya están en c85e5fee, T5 en 7c6e9ca0 — T2 puede ir inline (workflow + docs, ≤2 archivos) sin reabrir
   scope.
 - Implementalo SIGNAL-first (continue-on-error: true), con nombres de secrets solo por nombre en docs, nunca
   valores. GATE solo tras trial estable con run IDs.
 Por qué no las otras ahora:
 - (1) keyless OIDC: linda a futuro, pero es spike, no implementación. Hay que verificar si el runner Forgejo
   emite OIDC válido para Fulcio, egress a Fulcio/Rekor, y trust-root para verificar en cluster. Anotalo como
   follow-up en T4, no bloquees T2 por esto.
 - (3) OpenBao: viola tu constraint explícito — exige nuevo payload + secrets/contract.yaml, o sea tocar
   platform/PKI. Queda como bloqueador reportado, solo con orden explícita tuya.
 - (4) diferir firma: contradice Q1 "Implementar firma y scan" salvo que vos aceptes la deuda explícitamente.
   Si elegís (2), no hace falta; T3 scan va igual SIGNAL-first en paralelo.
 Siguiente paso del ejecutor: generar keypair fuera del runner (lado humano), guardar COSIGN_PRIVATE_KEY +
 COSIGN_PASSWORD como org secrets, wirear step cosign sign pre-push SIGNAL + docs, sin push/PR/merge hasta tu
 orden.
```
  Estado: PENDIENTE de adopción por el operador (esta sesión no genera ni pide valores de secretos;
  el keypair + alta de secrets es ceremonia humana; el push de trial también requiere orden).
- L3 — Amendment 2026-10-30 (misma sesión, pre-handoff): el audit pregunta-por-pregunta
  mostró 2 huecos sin tarea — racional SemVer/VERSION (absorbido en T1 como gap 6) y
  push-falla/GC (nueva T5: investigar + documentar + proponer, implementar solo con orden).
  Con esto el ODD cubre el 100% de S1.
- L4 — Cosign 2026-10-31 (post-#239, run 457 + rerun): `invalid pem block` NO era el pegado.
  Los secrets viven en la ORG `athanor`, pero el repo es del USER `forgejo_admin`
  (la API lo confirma: `GetOrgByName forgejo_admin` 404, y las orgs reales son
  `athanor`/`actions`) — los org-secrets solo llegan a repos DE esa org, así que
  en este repo `COSIGN_PRIVATE_KEY` resuelve VACÍO → key de 0 bytes → PEM inválido.
  Fix: crear ambos secrets a nivel REPO (repo Settings → Actions secrets), no org.
- L5 — Repo-secrets + recovery + `tea`→`gt` (2026-11-01, sesión audit): `gt secret list`
  confirmó `COSIGN_PRIVATE_KEY`/`COSIGN_PASSWORD` a scope ORG `athanor` (2026-10-30) y
  repo `forgejo_admin/athanor` VACÍO → L4 seguía vigente; el operador los creó a nivel
  repo 13:09 UTC (verificado por nombre vía `gt`, valores nunca tocados). Rama: el worktree
  estaba en cadena stale sin ancestro común con el remoto (mismos mensajes, SHAs distintos,
  firma ausente local); recovery opción A ejecutada por el operador:
  `reset --hard forgejo/feat/src-pipeline-audit` + cherry-pick del commit L4
  (`95e61358`→`ef0174cc`), diff de árboles vacío. `tea` retirado en main (gt-migration,
  `gt` 0.2.0 vigente; `gt run/logs` 404ean por `gitea/cli#53` → `fj-ex` retenido para
  Actions); este worktree enseñaba doctrina stale — precedente para T8.
