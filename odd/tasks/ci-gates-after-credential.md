# ci-gates-after-credential — CI gates rotos por el PR de credenciales

Status: Active. Date: 2026-11-22.
Lane: none (docs/tooling, sin Kubernetes).
Branch `fix/ci-gates-after-credential` desde `forgejo/main db2d2356f`.

## Specs

- **S1** (autorización del usuario, verbatim): "limpiá y tira/ejecutá todo lo pendiente"
- **S2** (CI run 1527, job 15877, verbatim): "FAIL: scripts/check-agent-credential-surface.sh invokes 'rg', which the CI image does not have"
- **S3** (CI run 1527, job 15879, verbatim): "FAIL: 1 note(s) on disk with no index bullet (add them, in this order):" / "  - 2026-11-22-merged-fix-stale-reader-surface.md"
- **S4** (resultadolocal exigido): TIL index PASS, scrape contract PASS con `grep`/coreutils únicamente, suites con `PATH=/usr/bin:/bin` PASS.

## Tasks

- T1 (S2) — Doctor y suite de superficie portables: `rg` → `grep -R -E`, sin dev-tools — Route: inline — commit: pendiente
- T2 (S3) — Índice TIL con la nota nueva — Route: inline — commit: pendiente
- T3 (S1-S4) — Gates locales, commit firmado, push, PR y verificación en CI — Route: inline — commit: pendiente

## Log

- L1 (S1, original): "limpiá y tira/ejecutá todo lo pendiente"
- L2 (diagnóstico): `gt pr checks 794` mezcló jobs de un run viejo; los logs reales del run 1527 muestran los dos fallos de arriba. El local `scripts/check-scrape-labels.sh` ya pasaba; el fallo real era el escaneo “no dev-tool” del mirror de governance, no el contrato de scrape.
- L3 (RED observado): `bash scripts/check-til-index.sh` → 173 indexados / 174 en disco; suite de superficie con `PATH=/usr/bin:/bin` no existía aún porque dependía de `rg`.
- L4 (GREEN local): TIL 174/174 PASS; scrape PASS; ambas suites PASS con `PATH=/usr/bin:/bin`; `grep -n 'rg '` sobre los dos scripts sin resultados; `git diff --check` limpio.
