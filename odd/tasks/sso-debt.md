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
- [x] T2 Endurecer gate B1-B6 (S3,S5) — route: worker — files: tests/scripts/test-identity-plane-coverage.sh, tests/scripts/identity-plane-coverage.baseline, docs/conventions/identity-plane-coverage.md — commit: a6d5b82c7
- [ ] T3 Migrar linkding a oidc (S1,S2) — DROPPED por operador 2026-11-17: "linkding es pending analisis, nose si lo usare o no, skipealo". Sin cambios (route 404, sin adoptar). Si se adopta, reabrir como slice propio (opciones A/B/C en L5).
- [x] T4 Navidrome edge-split /rest abierto (S1,S2) — route: worker — files: apps/media/navidrome/** — commit: dfbad3c6
- [x] T5 Slskd edge-candado /api/v0+/metrics abiertos (S1,S2) — route: worker — files: apps/media/slskd/** — commit: dfbad3c6
- [x] T6 Upstream OIDC issues draft+confirm+publish (S7,S8) — route: inline — files: n/a — veredicto: NO abrir (navidrome #2394 open + #858 declinado, slskd #1117 maintainer dijo no 2 veces, linkding #177 ya implementado). Sin bodies porque no hay caso abrir. Publish: requiere confirm humana de todos modos.
- [x] T7 Verificación final: gate + render + k3d lane según toque (S6) — route: inline — estático DONE (gate PASS 64/6/0/0 tras merge, kustomize navidrome+slskd OK, base-integrity PASS vs 48839e81b); lane k3d EN CURSO (ver L6). commit: este.
- [x] T8 fix spoofing Remote-* en reglas abiertas (S1,S2) — route: worker mwkqjntb-7-4zy9 — RequestHeaderModifier remove en /rest,/share,/api/v0,/metrics; regla / intacta a propósito; TrustedSources intacto; gate idéntico PASS 64/6/0/0. commit: pendiente.

## Log

- L1 (2026-11-17): "navidrome, qui, prowlarr, y mas UIs NO tienen \"sign in with authelia\" como tienen forgejo y grafana e.g. hace el explroe necesario para añadir eso a todas las UIs. no deberiamos tener un contrato estandarizado donde toda UI tengo como PASO OBLIGATORIO DE SU DEPLOYMENT el tener un 'authelia SSO integration'? crei que ya existia un contrato-harness de authelia. Buscalo: AGENTS.md, skills, conventions/, etc."
- L2 (2026-11-17): "si, abri el explore y trae toda la informacion necesaria para saldar TODAS las deudas posibles y expandir el harness"
- L3 (2026-11-17): "si, abri y ejecuta de punta a punta. Y analiza si debemos subis issues a todos los que les falte OIDC, arma los bodies y subilos con 'gh' cli"
- L4 explore mwkoqv78-1-lqmp: navidrome ExtAuth header sí/OIDC no; slskd sin OIDC/LDAP/header (issue #1927, #339/#374); linkding OIDC nativo + proxy header, no desplegado, ns linkding ausente de reference-grant; gate gaps B1-B7; hosts sin fila: atuin.homelab.local, www.athanor.fyi, coder stub.
- L5 (2026-11-17): linkding SKIPPED por operador ("pending analisis, nose si lo usare o no") — T3 dropped, sin cambios. T6 upstream: NO abrir (navidrome #858 declinado/#2394 open/#5803 discusión; slskd #1117 maintainer no x2; linkding #177 ya implementado); nada publicado (gh-issues exige confirm). Commits: a6d5b82c7 (gate), dfbad3c6 (edge-split). T7 estático (superado por L6).
- L6 (2026-11-17): lane de validación — k3d NATIVO bloqueado: entrypoint muere en mkdir /sys/fs/cgroup/init (permiso denegado, falta delegación cgroup del host, one-time root, queda del lado humano). Lane manual equivalente (k3s rootless directo): dry-run=server PASS navidrome+slskd contra CRDs gateway-api experimental v1.4.1 (canal que trae ExternalAuth GEP-1494; standard v1.2.0 lo rechaza — el live cluster ya debe llevarlo porque las rutas funcionan); control negativo PASS (BogusFilterXYZ rechazado, lista soportada incluye RequestHeaderModifier+ExternalAuth); BUG REAL cazado y fixeado: slskd usaba path.type PathExact (inexistente) → Exact. Smoke INCOMPLETE (kubelet rootless degradado no levanta contenedores, límite del env, no del diff). 302-por-efecto + Accepted siguen siendo post-merge (ningún lane instala Gateway). Teardown OK, sin residuos.
- L7 (2026-11-17): lane k3d ROOTFUL verde (job-4, socket podman-rootful-k3d): up OK, CRDs experimental v1.4.1 server-side, dry-run PASS navidrome+slskd, control negativo PASS, APPLY real PASS (httproutes creados en ns media), smoke PASS (busybox Succeeded). Teardown agent-owned OK. Resta solo: 302-por-efecto + Accepted (post-merge, hay Gateway de verdad).
