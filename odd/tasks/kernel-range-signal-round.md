# fix/kernel-range-signal-round — ODD fix-round (stacked)

Objective: corregir dos findings del review de #585 sin cambiar comportamiento: match exacto de kernel aceptado + wording SARIF sin upload.
Status: Active. Lane: /home/aner/workspaces/homelab.fix-kernel-range-signal-round. Parent: feat/cybersecurity-agentic-harness (#585 open). PR base: parent (stacked, parent-first).

## Specs

- S1 (checker exact-match): el `grep -q "kernel:[[:space:]]*\"$MEASURED\""` interpola el kernel medido en regex (`.` matchea de más). Reemplazar por extracción con `sed` + comparación exacta de strings. Sin cambio de veredictos en los 8 casos existentes.
- S2 (SARIF wording): S3/T2 de `odd/tasks/cybersecurity-agentic-harness.md` dicen "uploads SARIF as artifact" pero el job solo escribe `/tmp/kernel-range.sarif` sin upload (solo `checkout` está vendored en `.forgejo/actions/`). Reword a "/tmp SARIF, no upload" + comentario en el job.
- S3 (tests): fixtures 8/8 siguen verdes + 1 caso nuevo anti-regex (9/9); `shellcheck` limpio; `validate-yaml` exit 0; base-integrity PASS antes del push.

## Tasks

- [x] T1 (S1, S3) — Test nuevo anti-regex en fixtures + fix exact-match en checker. Checks: RED 1/9 antes, GREEN 9/9 después, shellcheck clean.
- [x] T2 (S2) — Reword S3/T2 del tracker parent + comentario no-upload en `pr-gate.yaml`. Checks: validate-yaml exit 0.
- [ ] T3 (S3) — Gates, push a `forgejo`, PR con base parent. Checks: base-integrity PASS.

## Log

- L1 (2026-11-17, user verbatim): "hace eses pequeños refinings vos ahora, y pushea y crea PR"
