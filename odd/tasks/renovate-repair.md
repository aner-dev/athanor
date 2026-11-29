# renovate-repair — reparar CronJob + cerrar gaps de feedback

Objetivo: dejar el CronJob `renovate` corriendo verde y produciendo el feedback diseñado (PRs `chore/renovate-*` + dashboard), cerrando auth rota y scan no-op.
Parent track: odd/tasks/renovate-adoption.md (Active; adopción mergeada, runtime vivo pero sin feedback). Branch `fix/renovate-repair` desde `forgejo/main`.

## Specs

- **S1** Reporte usuario verbatim: "Creo que falta fixing e implementación en el Renovate Bot Deployment. Ya que primero que el pod está failure."
- **S2** Reporte usuario verbatim: "Y segundo que no he estado teniendo feedback de RenovateBot estos últimos días."
- **S3** Pregunta usuario verbatim: "Y ni siquiera tengo el modelo mental correcto de cómo debe ser ese feedback. Es decir, simplemente va a crear un PR y se va a mergear para las actualizaciones? Es un server? arquitectura, etc."
- **S4** Orden usuario verbatim: "Ok, empecemos a ejecutar todo lo necesario para reparar y cubrir todos los gaps. Así que prepara todo lo que necesitas preparar y ejecutá."
- **S5** Error observado verbatim pod `renovate-29931143`: `FATAL: Initialization error` + `"errorMessage": "Authentication failure"`.
- **S6** Warn observado verbatim job `renovate-29931683` (Complete 16s): `WARN: No repositories found - did you want to run with flag --autodiscover?`
- **S7** Estado ESO verbatim: `message: could not get secret data from provider`, `reason: SecretSyncedError`, `status: "False"`, `type: Ready`.
- **S8** Restricciones: nunca leer/imprimir MATERIAL secreto (solo nombres/forma; `gt auth token` prohibido); nunca mintear tokens (ceremonia humana T1 lifecycle); forgejo canonical; base `forgejo/main` + base-integrity; un writer en cluster live; todo cambio de comportamiento en PR con L2/L3 verdes.

## Tasks

- T1 (S5,S7,S8) Diagnosticar ES + ClusterSecretStore sin MATERIAL + registrar causa. Route: inline. Commit: n/a (evidencia en Log).
- T2 (S6,S8) Parchear `apps/renovate/base/cronjob.yaml`: `RENOVATE_REPOSITORIES=forgejo_admin/athanor` explícito (AUTODISCOVER=false se queda). Route: inline. Commit: work-unit 1.
- T3 (S3,S6) Auditar CNP vs managers habilitados (`helmv3` chart repos + `terraform` registry fuera del allowlist actual) y ampliar solo lo probado. Route: inline. Commit: work-unit 2 (si cambia CNP).
- T4 (S1,S2,S5,S7) Ceremonia humana token (humano ejecuta) + verify-by-effect (ESO Ready=True + manual job con auth OK + dashboard). Route: human-gated. Commit: n/a.
- T5 (S2,S3) Cerrar con run manual verde que liste repo + managers (no no-op 16s) y documentar modelo de feedback en Progress. Route: inline. Commit: n/a.

## Log

- L1 (2026-11-29, usuario verbatim): "Creo que falta fixing e implementación en el Renovate Bot Deployment. Ya que primero que el pod está failure. Y segundo que no he estado teniendo feedback de RenovateBot estos últimos días. Y ni siquiera tengo el modelo mental correcto de cómo debe ser ese feedback. Es decir, simplemente va a crear un PR y se va a mergear para las actualizaciones? Es un server? arquitectura, etc."
- L2 (2026-11-29, usuario verbatim): "Ok, empecemos a ejecutar todo lo necesario para reparar y cubrir todos los gaps. Así que prepara todo lo que necesitas preparar y ejecutá."
- L3 (evidence, 2026-11-29): jobs `renovate-29931143` Failed/auth-failure x2 pods, `renovate-29931683` Complete 16s no-op, `renovate-29932523/-83` Failed DeadlineExceeded sin pods (GC); ES Ready=False hoy, Secret en disco 2026-11-09; causa doble: credencial + sin target list.
- L4 (evidence, 2026-11-29): ESO force-sync (`kubectl annotate es force-sync`) → `Ready=True SecretSynced`; record `k8s/renovate/renovate` existe (v6, updated 2026-11-09, policy `external-secrets-read` OK) — la causa era cache stale del controller, no credencial. Hourly `renovate-29932643` post-fix: Complete, auth OK (adiós `Authentication failure`), pero sigue `No repositories found` (esperado pre-merge del parche). Manual jobs `renovate-manual-20291129/-b` quedaron `ContainerCreating` sin eventos kubelet mientras el scheduled sí corre — anomalía registrada, no bloquea (se usa el hourly como señal). PR #1104 abierto, base-integrity + branch-name verdes.
