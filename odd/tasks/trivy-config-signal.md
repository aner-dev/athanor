# feat/trivy-config-signal — ODD feature document (Step 0)

Objective: cablear `trivy config` como SIGNAL path-gateado sobre `apps/**` (HIGH+CRITICAL), con baseline de excepciones para los 2 findings aceptados por diseño. Nunca GATE en este slice.

Why: el trial (T1) dio 183 targets, 0 CRITICAL y 2 HIGH, ambos aceptados por diseño con razón escrita en el propio repo. Sin baseline, el job sería rojo-en-main; con baseline, el SIGNAL distingue NEW (fix o aceptar) de STALE (podar).

Scope: `scripts/check-trivy-config.sh`, `tests/security/trivy-config-accepted.yaml`, `tests/scripts/test-check-trivy-config.sh`, job `trivy-config-signal` en `.forgejo/workflows/pr-gate.yaml`, filas en `security-cadence.md` + `verifier-registry.md`, este doc. Out of scope: `trivy image` / operadores / runtime (Phase-4, tras revisit triggers), host (PENDING), promoción a GATE (slice propio con trial).

Constraints:
- forgejo canonical; sin secretos; sin clúster en CI (`pr-gate.yaml:41`).
- SIGNAL-only (`continue-on-error: true`); ningún GATE sin baseline (doctrina).
- Tooling del checker: bash + jq para el reporte, grep/sed/awk/sort para el baseline — nunca rg (regla de imagen CI).
- Commits firmados `git commit -S -s`, sin trailers AI.

Acceptance criteria:
- `scripts/check-trivy-config.sh --scope-dir apps` sale 0 con el baseline (2 accepted), sale 1 con baseline vacío (RED: 2 NEW), `--sarif` emite SARIF con una regla por NEW.
- Fixtures test pasa; `validate-yaml.sh` pasa; job CI path-gateado corre en schedule y en PRs que toquen `apps/**` o el checker/baseline/wiring.

Applicable checks: `bash tests/scripts/test-check-trivy-config.sh`, checker contra `apps/` real, `bash scripts/validate-yaml.sh`, `git status --short`. Sin L6, sin clúster.

TDD: on para el checker (RED: baseline vacío → exit 1 con 2 NEW; GREEN: baseline con los 2 accepted → exit 0).

Delivery strategy: direct inline (1 área: CI SIGNAL + script/tests). ~330 líneas, un work-unit, sin slicing.

Route declaration: direct inline para todas las tareas. Sin scouts (trial ya hecho inline, evidencia abajo). Sin verifier independiente (sin high-risk item: SIGNAL reversible + script).

## Specs

- S1 (trial, hecho): `trivy config --severity HIGH,CRITICAL` sobre `apps/` (trivy 0.76.1 vía mise aqua): 183 targets, 0 CRITICAL, 2 HIGH — `DS-0002` (`forgejo-runner/Containerfile`, USER root: executor image, documentado on-purpose en el header del Containerfile) y `KSV-0053` (`forgejo-runner/base/security/rbac.yaml`, `pods/exec`: el runner opera sus propios job pods efímeros; Role namespaced, no cluster-admin). Decisión: baseline de excepciones, no fix.
- S2 (checker): `scripts/check-trivy-config.sh` con `--scope-dir` (default `apps`), `--baseline` (default `tests/security/trivy-config-accepted.yaml`), `--severity` (default `HIGH,CRITICAL`), `--input` (JSON pre-generado: solo para fixtures tests, nunca invoca trivy) y `--sarif` (un resultado por NEW, `ruleId: trivy-<ID>`). Exit 0 clean/accepted, 1 NEW o STALE, 2 uso o falta trivy/jq. Match de baseline por sufijo (`Target` de trivy es relativo a la raíz escaneada).
- S3 (CI): job `trivy-config-signal` en `pr-gate.yaml`, path-gateado a `apps/**` + checker/baseline/test/workflow (los findings dependen del contenido de `apps/`, a diferencia de kernel-range), `continue-on-error: true`, toolchain `mise install --locked "aqua:aquasecurity/trivy@0.76.1" jq`, SARIF a `/tmp` (sin upload: solo checkout vendoreado).
- S4 (docs): §Wire en `security-cadence.md` (scope, trial 183/2/0, baseline, promoción = GATE en slice propio) + fila en `verifier-registry.md` (Signal; no prueba vulns de imagen — eso es `trivy image` — ni runtime ni estado del clúster).

## Tasks

- [x] T1 (S1) — Trial `trivy config` sobre `apps/**` + tabla de findings + decisión baseline.
  - Done 2026-11-17 inline: 183 targets, 0 CRITICAL, 2 HIGH (DS-0002, KSV-0053), ambos accepted-by-design con razón en repo. Veredicto: baseline de excepciones. Evidencia: `/tmp/trivy-apps.json` + transcript.
- [x] T2 (S2) — Checker + baseline + fixtures test.
  - Done 2026-11-17: `scripts/check-trivy-config.sh` (bash+jq+awk; exit 0/1/2; suffix-match; --input para fixtures; --sarif por-finding), `tests/security/trivy-config-accepted.yaml` (DS-0002 + KSV-0053 con razón), `tests/scripts/test-check-trivy-config.sh` 9/9. Checks: fixtures 9/9, shellcheck clean, RED (baseline vacío → 2 NEW, exit 1) + GREEN (baseline → exit 0) sobre `apps/` real.
- [x] T3 (S3) — Job CI SIGNAL path-gateado.
  - Done 2026-11-17: job `trivy-config-signal` en `pr-gate.yaml` (path-gate incluye `apps/**`, schedule always-run, `continue-on-error`, toolchain `mise install --locked "aqua:aquasecurity/trivy@0.76.1" jq`, SARIF en /tmp). Instalación verificada localmente (110ms, already installed).
- [x] T4 (S4) — Filas docs + verificación + cierre.
  - Done 2026-11-17: §Wire en `security-cadence.md` (scope, trial 183/2/0, baseline, promoción = slice propio) + fila en `verifier-registry.md` con blind spot. Checks: `validate-yaml.sh` exit 0 (report-only), `git diff --stat` = 70 inserciones + 4 archivos nuevos.

## Log

- L1 (2026-11-17, user verbatim): "dale, ejecuta S3 de punta a punta. añadido: crea 'human guide y agentic guide' .md files, necesito tener a un agente explicandome todo el cybersecurity setup de athanor de punta a punta didacticamente y arquitectural-funcionalmente. Asi yo lo aprendo y soy capaz de explicarselo a un hirer que vea el homelab"
- Nota: las guides viven en el lane hermano `docs/cybersecurity-guides` (rama `docs/`: solo docs). Este lane `ci/trivy-config-signal` lleva solo el wiring + su doc.
