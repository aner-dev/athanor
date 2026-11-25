# capacity-periodic-review — repaso mensual de capacity por schedule

Digest mensual report-only del inventario de capacity (git + deriva live): workflow scheduleado que nunca bloquea, con job summary y artefacto. Sin credenciales nuevas, sin gate nuevo, sin topics nuevos.

## Specs

- S1: "cada un mes o cada dos semanas, en un cierto scheduled workflow, hacer un ODD de repaso de resource management sobre todos los workloads"
- S2: "alerts pipeline integration y más extensión del observability stack"
- S3: "scheduled workflow" vive en `.forgejo/workflows/capacity-review.yaml`: cron mensual (día 1 00:00) + `workflow_dispatch`, jobs report-only con `continue-on-error`, digest como job summary + log completo (sin artefacto: `actions/upload-artifact` no está vendored y el runner no tiene egress — doctrina ci-perf-cache D2; vendorearlo es follow-up); NUNCA falla el run por findings (doctrina: sin gate nuevo hasta trial estable)
- S4: "alerts pipeline integration" = reutilizar lo existente, no inventar: topics fijos (`athanor-system`), sin credenciales en CI. No hay precedente de CI→ntfy en el repo (el patrón vigente es cron de workstation + `NTFY_URL`, p.ej. `scripts/check-longhorn-health.sh`); el digest sale por job summary, el envío ntfy queda como follow-up con vehículo seguro
- S5: "extensión del observability stack" (VMRule de presión live: Pending >15m, headroom requests) = follow-up separado: requiere tuning 48h y `check-vmrules.sh` 0 NEW, fuera de este slice
- S6: "ejecutarlo de punta a punta con un subagente en paralelo": implementación delegada con `Spec: odd/tasks/capacity-periodic-review.md, T1-T2`, superficies disjoint de Stream B (resizes tocan `apps/**` + snapshot; este slice NO toca ni workloads ni snapshot)

## Tasks

- [ ] T1 (S3, route: worker, commit: —): crear `.forgejo/workflows/capacity-review.yaml` (cron mensual + dispatch, setup mise `yq jq python`, `--check` y `--gate` report-only, digest a `$GITHUB_STEP_SUMMARY` + artefacto). Copiar patrón flake-retry/checkout verbatim de `pr-gate.yaml`.
- [ ] T2 (S3-S4, route: worker, commit: —): validar (yq parse, `check-base-integrity.sh --base forgejo/main`), documentar decisión ntfy (job summary sí / POST no + por qué) y follow-ups (VMRule presión live, cron workstation con NTFY_URL).

## Log

- L1 (2026-11-25, request verbatim): "Ok, pero entonces en que quedamos? Debería cada tanto, quizá cada un mes o cada dos semanas, en un cierto schetched workflow, hacer una ODD de repaso de resource management sobre todo los workloads? O cómo sería el approach. Deberíamos incluso crear una alerts pipeline integration y más o extensión de observability stack."
- L2 (2026-11-25, diseño): cadencia mensual (la capacidad se mueve por workloads nuevos, no por día; quincenal = ruido). Digest en CI sin secretos; ntfy queda follow-up porque no existe vehículo CI→ntfy en el repo y los topics son fijos por consumer class (skill alerts-pipeline §0). VMRule live = follow-up con tuning.
- L3 (2026-11-25, worker mww9rk8l-2-4ga2): workflow creado y validado (yq parse rc=0, yamllint rc=0, base-integrity PASS, digest-step probado localmente con DRIFT + 35 findings: exit 0, summary 108 líneas). Decisión artefacto: opción 1 (summary-only; upload-artifact mataría el job entero al no estar vendored). Handoff completo en el reporte del worker.
