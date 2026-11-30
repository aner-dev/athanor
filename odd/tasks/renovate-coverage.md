# renovate-coverage — darle cobertura real a los HelmRelease + OCI charts

Objetivo: los 5 managers habilitados hoy solo entregan valor en 2 (mise, tofu); los 44 HelmRelease/OCIRepository y los image tags inline no los ve nadie. Usar el manager nativo `flux` de Renovate 44.199.0 (documentado para HelmRelease + chartRef + OCIRepository + image tags en values), con `managerFilePatterns` explícitos, tests locales offline y CI job.
Branch `fix/renovate-coverage` desde `forgejo/main`. Sin dependencia del cluster: config + tests + CI + docs, todo validado con `renovate-config-validator` y scripts de cobertura en workstation. La verificación por scan queda para un run manual post-merge.

## Specs

- **S1** Pedido usuario verbatim: "si, armalo y ejecutalo de punta a punta"
- **S2** Hallazgo medido (explorer + verificación contra `forgejo/main`): helmv3 solo ve Chart.yaml (1 vendored), helm-values solo 2 values.yaml (sin los tags inline), github-actions 50 `uses:` todos al mismo `checkout@main` local → 0 actualizaciones útiles. mise ~31-59 pins, tofu 6 versions.tf / ~23 providers → los únicos que producen.
- **S3** Manager `flux` nativo (docs Renovate 44.199.0, la versión pineada): manufacture HelmRelease (`chart.spec.version` con HelmRepository), chartRef OCIRepository, tags/digests, e image tags en values. Requiere namespace explícito en HR y en el source — verificado en `apps/linkding/base/helm-release.yaml:13-16`. Por defecto solo mira `gotk-components.yaml` (acá inexistente) → hay que poner `managerFilePatterns`.
- **S4** Deduplication crítica: first-party `registry.athanor.local` es de Flux image-automation (`apps/portfolio-site/base`, `apps/personal-site/base`). El test debe probar que los paths que escanea flux NO tocan esas líneas, o hay PRs duplicados (policy: rejection + split).
- **S5** Gate nuevo: agregarlo como SIGNAL primero, probarlo en el slice con `ATHANOR_CI_GATE=1` y el mismo script, recién则以 GATE en un commit separado si todo verde (doctrina "un gate que agregás se prueba en el slice"). Si no hay confianza, queda SIGNAL con condición de promoción escrita.
- **S6** Restricciones: Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity; merge solo con token explícito; `renovate-config-validator` (npx, sin mise) antes de cada push de config; no tocar credenciales.

## Tasks

- T1 (S2,S3,S4) `renovate.json`: enable flux + managerFilePatterns + ajustar enabledManagers. Test `tests/scripts/test-renovate-coverage.sh` (validator, jq asserts, regex-coverage de todos los helm-release, cero first-party duplicado). Commit 1.
- T2 (S5) CI job en pr-gate.yaml (SIGNAL → promoción). Commit 2.
- T3 (S4,S6) Docs de cobertura en renovate-config-notes.md. Commit 2.
- T4 PR + CI verde + merge (token). Verificación post-merge con run manual.

## Log

- L1 (2026-11-30, usuario verbatim): "si, armalo y ejecutalo de punta a punta"
- L2 (evidence, 2026-11-30): `flux.managerFilePatterns` covers 87 tracked files (69 helm-release* + 18 repository-oci); validator green; coverage test 5/5 both with TREE_REF=forgejo/main and HEAD. Dedup real: personal-site, weather/proxy, x402-facilitator, authelia have first-party `repository:` lines — all added to ignorePaths + enabled:false rule. CI job renovate-coverage-signal added (SIGNAL, path-gated) and proven with ATHANOR_CI_GATE=1 locally.
- L3 (ocr #1155, 9 findings): adopted 2 high (groupName collision helm vs oci-images → matchFileNames disambiguation; dead duplicate python block removed), 2 medium (validator exit-status not substring; matcher aligned to configured patterns), 4 low (removed dead helmrelease.yaml pattern? kept: anticipated convention documented; comment stale fixed; ignore glob assumption documented; `|| true` + continue-on-error redundancy removed and explicit `if` for BASE). Re-validated: validator green, test 5/5 with HEAD + forgejo/main.
