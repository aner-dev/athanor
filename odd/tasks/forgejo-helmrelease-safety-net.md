# Forgejo HelmRelease safety net — remediation, detection, validation

Status: Planned. Base: `forgejo/main` (post-#430/#432). Branch: `feat/forgejo-hr-safety-net` (a crear).
Origen: incidente del 2026-11-13 (PR #430 dejó el forge caído 3m20s). Evidencia y análisis en
`docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md` y `docs/til/2026-11-13-init-cli-render-vs-runtime.md`.
Segundo incidente (mismo día, re-land del OIDC): `docs/til/2026-11-13-no-pod-route-to-internal-gateway.md`.

## Specs

- S1: si un `upgrade` de Forgejo deja el pod nuevo sin poder arrancar, el sistema vuelve SOLO a la última revisión sana, sin intervención humana.
- S2: cuando un `HelmRelease` del repo queda `Ready=False` (o su rollout queda trabado en `Init:CrashLoopBackOff`), llega una notificación al operador por el pipeline de alertas existente, no por inspección manual.
- S3: un cambio que toca un `initContainer` o el script de arranque de un chart no puede llegar a `main` validado sólo por render: se ejecuta con la imagen pineada y, si depende de red/DNS/TLS/política, en el lane k3d.
- S4: `Recreate` se mantiene como estrategia de Forgejo; ninguna tarea de este lane la cambia (justificación en el TIL, single-writer sobre datadir git + colas + PVC RWO en un nodo).

## Tasks

| ID | Tarea | Superficie | Spec | Checks | Commit |
| --- | --- | --- | --- | --- | --- |
| T1 | Añadir `upgrade.remediation` al HelmRelease de Forgejo con la forma que ya usa el repo (`strategy: rollback`, `retries`) y timeout acorde al cold start. **Criterio de aceptación explícito (L2): el número que gobierna es el time-to-rollback, `upgrade.timeout × (retries + 1)`, y debe caber en la tolerancia de un workload `Recreate`** — orden de minutos, `retries: 0–1`, y la startup probe como señal de falla rápida en lugar de un timeout largo | `apps/forgejo/base/helm-release.yaml` | S1 | `kustomize build apps/forgejo/production`; comparar con `apps/observability/grafana/base/helm-release.yaml` (forma vigente); aritmética del time-to-rollback escrita en el PR y acotada a minutos (hoy: 10m × 4 ≈ 40 min, no es red de seguridad) | — |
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
- L2 (2026-11-13, segundo incidente en el mismo día): el merge del re-land del OIDC volvió a caer el forge. Pod `Init:CrashLoopBackOff`, HelmRelease `Ready=Unknown` con `Running 'upgrade' action with timeout of 10m`, `https://forgejo.athanor.local/api/healthz` = 503. Error del init container, textual: `Failed to create OpenID Connect Provider with name 'Authelia' ... dial tcp 192.168.100.241:443: i/o timeout`. **No era el CLI**: el nombre resolvía a `192.168.100.241` (cadena CoreDNS → blocky → VIP sana), el Secret `athanor-homelab-root-ca-bundle` existía en el namespace, y el mount de la CA más `SSL_CERT_FILE`/`REQUESTS_CA_BUNDLE` estaban en los cuatro contenedores (`init-directories`, `init-app-ini`, `configure-gitea`, `forgejo`); el CLI aceptó `--provider "openidConnect"` y `--auto-discover-url`. Lo único que falla es el TCP al VIP del Gateway interno en :443: la sonda (`nc -z 192.168.100.241 443` con las labels `app.kubernetes.io/name: forgejo`) quedó bloqueada incluso con la CNP permitiendo `toEntities: [world]` en 443, y siguió bloqueada agregando `host` + `remote-node`; `authelia-authelia.authelia.svc.cluster.local:9091` también bloqueada (esperado: la CNP sólo permitía 443). Veredicto pendiente de `cilium-dbg policy trace`, no de inferencia. Restore que funcionó: `flux suspend helmrelease -n forgejo forgejo` + `helm rollback forgejo-forgejo 24`, y `flux resume` cuando aterrice el fix; post-rollback pod 1/1 y `healthz` 200. **Consecuencias para este lane:** (a) T1 se refina con el time-to-rollback como criterio de aceptación, porque `timeout: 10m` × (`retries: 3` + 1) ≈ 40 min no protege a un workload `Recreate` — el `suspend`+`rollback` manual fue la red de seguridad real, y S1 pide que no haga falta; (b) S3 queda corto para el caso red: `helm template`, `kustomize build` y el chequeo de sintaxis de CNP en k3d son pruebas de forma, y k3d no instala Cilium Gateway, así que la prueba de un datapath pod → Gateway es un pod de sonda con las labels del workload, end-to-end, y vive en T5. Evidencia completa: `docs/til/2026-11-13-no-pod-route-to-internal-gateway.md`.
