# SSO debt — saldar app-login y endurecer harness identity-plane

Feature branch: `feat/authelia-ui`. Base: `forgejo/main`.
Contrato SSOT: `docs/conventions/identity-plane-coverage.md` + `docs/conventions/ui-authentication.md` + skill `identity-plane-audit`. Gate: `tests/scripts/test-identity-plane-coverage.sh` (GATE en `pr-gate.yaml:269-286`).

## Specs

- S1: "navidrome, qui, prowlarr, y mas UIs NO tienen \"sign in with authelia\" como tienen forgejo y grafana e.g."
- S2: "hace el explroe necesario para añadir eso a todas las UIs."
- S3: "no deberiamos tener un contrato estandarizado donde toda UI tengo como PASO OBLIGATORIO DE SU DEPLOYMENT el tener un 'authelia SSO integration'?"
- S4: "crei que ya existia un contrato-harness de authelia. Buscalo: AGENTS.md, skills, conventions/, etc."
- S5: "si, abri el explore y trae toda la informacion necesaria para saldar TODAS las deudas posibles y expandir el harness"
- S6: "si, abri y ejecuta de punta a punta."
- S7: "Y analiza si debemos subis issues a todos los que les falte OIDC, arma los bodies y subilos con 'gh' cli"
- S8: Restricción harness gh-issues: draft → confirm humana de repo+título+body → publish. "Silence is not confirmation. Auto-publishing is forbidden." Sin confirm no hay publish upstream.

## Tasks

- [x] T1 Auditar SSO por app y definir deuda (S1,S2,S4) — route: inline — evidencia: tabla host|imagen|mecanismos|migratable|blocker + hosts sin fila. commit: - (explorer mwkoqv78-1-lqmp)
- [x] T2 Endurecer gate B1-B6 (S3,S5) — route: worker — files: tests/scripts/test-identity-plane-coverage.sh, tests/scripts/identity-plane-coverage.baseline, docs/conventions/identity-plane-coverage.md — commit: pendiente
- [ ] T3 Migrar linkding a oidc (S1,S2) — route: worker — files: apps/linkding/**, apps/authelia/base/helm-release.yaml, apps/authelia/base/networking/reference-grant.yaml — commit: - — BLOQUEADO: necesita superficies extra (contracts/contract.yaml, apps/authelia/base/security/external-secret.yaml) o recorte a fix chart (opciones A/B/C del worker)
- [x] T4 Navidrome edge-split /rest abierto (S1,S2) — route: worker — files: apps/media/navidrome/** — commit: pendiente
- [x] T5 Slskd edge-candado /api/v0+/metrics abiertos (S1,S2) — route: worker — files: apps/media/slskd/** — commit: pendiente
- [x] T6 Upstream OIDC issues draft+confirm+publish (S7,S8) — route: inline — files: n/a — veredicto: NO abrir (navidrome #2394 open + #858 declinado, slskd #1117 maintainer dijo no 2 veces, linkding #177 ya implementado). Sin bodies porque no hay caso abrir. Publish: requiere confirm humana de todos modos.
- [ ] T7 Verificación final: gate + render + k3d lane según toque (S6) — route: inline — commit: -

## Log

- L1 (2026-11-17): "navidrome, qui, prowlarr, y mas UIs NO tienen \"sign in with authelia\" como tienen forgejo y grafana e.g. hace el explroe necesario para añadir eso a todas las UIs. no deberiamos tener un contrato estandarizado donde toda UI tengo como PASO OBLIGATORIO DE SU DEPLOYMENT el tener un 'authelia SSO integration'? crei que ya existia un contrato-harness de authelia. Buscalo: AGENTS.md, skills, conventions/, etc."
- L2 (2026-11-17): "si, abri el explore y trae toda la informacion necesaria para saldar TODAS las deudas posibles y expandir el harness"
- L3 (2026-11-17): "si, abri y ejecuta de punta a punta. Y analiza si debemos subis issues a todos los que les falte OIDC, arma los bodies y subilos con 'gh' cli"
- L4 explore mwkoqv78-1-lqmp: navidrome ExtAuth header sí/OIDC no; slskd sin OIDC/LDAP/header (issue #1927, #339/#374); linkding OIDC nativo + proxy header, no desplegado, ns linkding ausente de reference-grant; gate gaps B1-B7 (app-login sin check, class no enum, conteo por host no por regla, oidc sin cross-check, grant sin assert, sufijo DNS, baseline vacío); hosts sin fila: atuin.homelab.local, www.athanor.fyi, coder stub.
