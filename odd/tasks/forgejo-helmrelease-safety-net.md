# Forgejo HelmRelease safety net — remediation, detection, validation

Status: Planned. Base: `forgejo/main` (post-#430/#432). Branch: `feat/forgejo-hr-safety-net` (a crear).
Origen: incidente del 2026-11-13 (PR #430 dejó el forge caído 3m20s). Evidencia y análisis en
`docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md` y `docs/til/2026-11-13-init-cli-render-vs-runtime.md`.

## Specs

- S1: si un `upgrade` de Forgejo deja el pod nuevo sin poder arrancar, el sistema vuelve SOLO a la última revisión sana, sin intervención humana.
- S2: cuando un `HelmRelease` del repo queda `Ready=False` (o su rollout queda trabado en `Init:CrashLoopBackOff`), llega una notificación al operador por el pipeline de alertas existente, no por inspección manual.
- S3: un cambio que toca un `initContainer` o el script de arranque de un chart no puede llegar a `main` validado sólo por render: se ejecuta con la imagen pineada y, si depende de red/DNS/TLS/política, en el lane k3d.
- S4: `Recreate` se mantiene como estrategia de Forgejo; ninguna tarea de este lane la cambia (justificación en el TIL, single-writer sobre datadir git + colas + PVC RWO en un nodo).

## Tasks

| ID | Tarea | Superficie | Spec | Checks | Commit |
| --- | --- | --- | --- | --- | --- |
| T1 | Añadir `upgrade.remediation` al HelmRelease de Forgejo con la forma que ya usa el repo (`strategy: rollback`, `retries`) y timeout acorde al cold start | `apps/forgejo/base/helm-release.yaml` | S1 | `kustomize build apps/forgejo/production`; comparar con `apps/observability/grafana/base/helm-release.yaml` (forma vigente) | — |
| T2 | Decidir alcance de la remediación: sólo Forgejo o todos los HRs sin `remediation` (censo con `rg -l remediation apps/`) | `apps/**/helm-release.yaml` | S1 | censo listado en el doc; decisión registrada en Log | — |
| T3 | Alerta de `HelmRelease Ready=False` por el pipeline existente: productor → push → dashboard/regla → routing → topic (leer `.agents/skills/alerts-pipeline/SKILL.md` antes de diseñar; no inventar topics) | `infrastructure/controllers/core/system/flux-operator/base/observability/` + `apps/observability/` | S2 | `kustomize build` del overlay; la regla evaluando con `observability-query`; prueba de disparo real | — |
| T4 | Alerta (o la misma regla) para rollout trabado: `kube_deployment_status_replicas_unavailable > 0` sostenido, o `HelmRelease` sin `Ready` tras `progressDeadlineSeconds` | idem T3 | S2 | igual que T3 | — |
| T5 | Cerrar el círculo de validación: la regla de `chart-vehicle.md` #4 y la fila de gate en `k3d-local-dev` ya existen (PR de docs); agregar al `k3d-local-dev` el paso concreto de leer el log del `initContainer` en el `instant` lane | `.agents/skills/k3d-local-dev/SKILL.md` | S3 | revisión del skill; sin cambio de comportamiento en el repo | — |

Orden sugerido: T1 → T2 (decisión) → T5 (skill, barato) → T3/T4 (necesitan el skill de alertas leído primero).

## Out of scope

- Cambiar `strategy` de Forgejo, o mover el forge a HA (dos réplicas + storage compartido). Es una decisión de arquitectura, no de este lane (S4).
- Re-cablear el OIDC de Forgejo: vive en `odd/tasks/authelia-rollout.md` Fase 2b, con sus propios requisitos (DNS + CA + egress + k3d).

## Log

- L1 (2026-11-13): el humano pide, tras el incidente, un lane que aplique: «A: auto-remediacion por flux B: alerta sobre helmrelrease ready=false C: validacion en lugar correcto.» Contexto: el HR de Forgejo no tenía `remediation` (otros del repo sí), nadie se enteró de la caída, y el cambio se validó sólo con `helm template`.
