# ODD: komga-api-bootstrap — configuración de Komga por API, sin UI

Status: Closed. Date: 2026-11-22 (closed after live verification, before PR).
Branch `feat/komga-api-bootstrap`. Base: `forgejo/main@f4f5fe66d`.
Lane: L2-L3 local (script/tests). Live only for T5, after local checks.

## Specs

- **S1**: `Creo que todavía falta un apartado que es el config as code o through API and Agenic Configuration for avoiding UI clicking.`
- **S2**: `Y claramente todo esto tiene que ser configurado through UI como señal al estándar del clúster. Password, una garbage, string, admin como username, etc,etcétera.`
- **S3**: `Ejecutar bootstrap completo` — generar password aleatoria, guardarla en OpenBao host-plane, hacer claim y librerías por API y corregir docs/tests.

## Scope

Cerrar el hallazgo del usuario: el primer arranque de Komga hoy exige crear usuario en la UI y declara las librerías como `UI-declared`, contradiciendo el estándar de configuración agentica. La solución usa `GET/POST /api/v1/claim` y `POST /api/v1/libraries` de la versión fijada 1.30.1, con la credencial en `secret/data/host/agent/komga` (fuera de `contracts/contract.yaml` y ESO, ADR-111 D6). Sin valores secretos en chat, argv ni archivos. La ejecución en vivo queda dentro de esta autorización; push y PR no están incluidos.

## Tasks

- [x] T1 (S1-S3): abrir este lane desde `forgejo/main@f4f5fe66d` con el documento como primer commit. Route: worktree. Commit: `c6c9f9048d3a9491b61dc846cdbd95707fd0ed25`.
- [x] T2 (S1-S3): escribir `scripts/komga-bootstrap.sh` con `status`, `claim`, `libraries` y `all`: lee host-plane OpenBao, llama la API con headers por `curl --config -`, idempotente, sin secreto en argv ni salida. Route: worktree. Commit: `a989b85e806d57c49a97c04696ec282396e17fd8`.
- [x] T3 (S1-S3): tests RED primero con API falsa y stubs: claim, librerías, idempotencia y ausencia del password en argv/salida. Route: worktree. Commit: `a989b85e806d57c49a97c04696ec282396e17fd8`.
- [x] T4 (S1-S3): corregir `apps/media/komga/base/README.md` e inventario §6 de `docs/conventions/host-credential-standard.md`; registrar evidencia en este tracker. Route: worktree. Commit: docs slice (`HEAD` at this commit; its full SHA is reported in the handoff — a commit cannot carry its own SHA).
- [x] T5 (S3): sembrar la credencial con un solo desbloqueo y ejecutar el bootstrap en vivo; verificar `isClaimed=true` y las dos librerías por efecto. Route: host + live. Commit: evidencia E6/L5.
- [x] T6 (S1-S3): checks aplicables, work-unit commits firmados, memoria y handoff; sin push/PR sin autorización. Route: worktree. Commit: evidencia E6/L5.

## Acceptance criteria

- `GET /api/v1/claim` en vivo devuelve `isClaimed=true` después de T5.
- `POST /api/v1/libraries` crea `comics` → `/data/media/comics` y `manga` → `/data/media/manga`, una sola vez cada una.
- Ningún comando, test, log, chat o archivo contiene el valor de la password; los headers viajan por `curl --config -`.
- El README de Komga ya no dice `UI-declared` ni `Secrets: None, by design`; el inventario de host-plane nombra el nuevo record.
- `bash tests/scripts/test-komga-bootstrap.sh` pasa; `git diff --check` limpio; commits `-S -s` y Conventional.

## Checks

- Funcional (sin runner de test framework): script de prueba con servidor HTTP local y stubs de `bao`/`curl`; `shellcheck` si está disponible; `git diff --check`; verificación live por effect.
- Risk: item 2 (seguridad/credencial) → verificación independiente del patrón de secretos antes de la ejecución en vivo.

## Evidence

- E0: URL del usuario `https://komga.athanor.local/login?redirect=%2Fdashboard` muestra el alta inicial; `GET /api/v1/claim` en vivo → `{"isClaimed":false}` (2026-11-22, sin credenciales).
- E1: OpenAPI `gotson/komga` tag `1.30.1`: `GET /api/v1/claim` (`operationId getClaimStatus`, `security: []`), `POST /api/v1/claim` (`claimServer`, sin body, headers `X-Komga-Email` y `X-Komga-Password`), `POST /api/v1/libraries` (ADMIN, `LibraryCreationDto`).
- E2: ADR-111 D6 y `docs/conventions/host-credential-standard.md:148-160,188-193`: host-plane fuera de ESO/contract; `scripts/host-seed.sh` escribe por stdin, nunca argv.
- E3: `scripts/airvpn-reissue.sh` precedente de `curl --config -` para headers secretos.
- E4: local close-out on `feat/komga-api-bootstrap`. T1 was first committed as `c6c9f9048d3a9491b61dc846cdbd95707fd0ed25`; the Lane header was corrected to the checker-required `Lane: L2-L3 local ...` shape afterward, in this docs slice. T2/T3 landed in `feat(media)` commit `a989b85e806d57c49a97c04696ec282396e17fd8`: `scripts/komga-bootstrap.sh` exposes `status|claim|libraries|all`, reads `secret/data/host/agent/komga` with BAO_TOKEN, sends secret headers via `curl --config -` on stdin, and treats an already claimed server or existing library as a no-op; `tests/scripts/test-komga-bootstrap.sh` drives a local fake HTTP API plus an argv/config-logging curl stub and asserts the claim, both libraries and roots, unchanged state on a second `all`, and no password in argv or output. `mise.toml` gains `[tasks.komga:bootstrap]` wiring the script. T4 is this docs slice: README replaces `UI-declared` and `Secrets: None, by design` with the API/host-plane account, and host-credential-standard §6 inventories `secret/data/host/agent/komga`. Observed exit 0 for: `shellcheck scripts/komga-bootstrap.sh tests/scripts/test-komga-bootstrap.sh`; `bash tests/scripts/test-komga-bootstrap.sh` (`fake API state OK`, `komga-bootstrap interface tests PASS`); `bash scripts/check-odd-plan.sh odd/tasks/komga-api-bootstrap.md` (`PASS 1 | FAIL 0`); `git diff --check`. No secret value, OpenBao access, live API call, push or PR in this slice; T5 (credential seed + live effect check) stays with the parent.
- E5: independent review found Risk item 2 (security/credential) not live-ready: `scripts/komga-bootstrap.sh` still accepted `KOMGA_BAO_PATH`, `KOMGA_EMAIL` and `KOMGA_PASSWORD` env overrides, and the `tests/scripts/test-komga-bootstrap.sh` curl stub copied credential-bearing config into a persistent `mktemp` file. RED against the unfixed script: `bash tests/scripts/test-komga-bootstrap-credential-source.sh` exited 1 with `FAIL: KOMGA_BAO_PATH override: expected exit 2, got 0`; that new durable regression test uses a local fake API plus stub `bao`/`curl` and dummy values only. GREEN after the fix: the source is the literal `secret/data/host/agent/komga`, all three overrides are refused with exit 2 before any BAO or API call, and the curl stub passes `--config -` on stdin straight to real curl with no temp config. Observed exit 0 for `shellcheck scripts/komga-bootstrap.sh tests/scripts/test-komga-bootstrap.sh tests/scripts/test-komga-bootstrap-credential-source.sh`; `bash tests/scripts/test-komga-bootstrap.sh` (`fake API state OK`, `komga-bootstrap interface tests PASS`); `bash tests/scripts/test-komga-bootstrap-credential-source.sh` (`fake API state OK`, `komga-bootstrap credential-source tests PASS`); `bash scripts/check-odd-plan.sh odd/tasks/komga-api-bootstrap.md` (`PASS odd/tasks/komga-api-bootstrap.md`, `check-odd-plan: PASS 1 | FAIL 0`); `git diff --check`. No secret value, OpenBao access, live API call, push or PR here; T5 live verification stays open. Covers S1-S3; no linked spec left unsatisfied.

- E6: live close-out. A single `eval "$(mise run bao:auth -- --root)"` unlocked the batch; `scripts/host-seed.sh request` reported `record: absent`, nonce `0334382866f3`, and `seed` created `secret/data/host/agent/komga` with properties `email`, `password` (values arrived on stdin; password generated with `openssl rand -hex 24`; no value printed). `scripts/komga-bootstrap.sh all` reported `admin claimed`, `library created: comics`, `library created: manga`. Re-check by effect in a fresh shell: unauthenticated `GET https://komga.athanor.local/api/v1/claim` → `{"isClaimed":true}`; `GET /login` no longer contains `This Komga server is not yet active`; with the cached session child, `komga-bootstrap libraries` → `library exists: comics` and `library exists: manga`. Verifier recheck passed local Risk item 2 before the live step (task `mws0kwuk-a-jqcm`). No push or PR.

## Log

- L1: usuario 2026-11-22 (verbatim): `Creo que todavía falta un apartado que es el config as code o through API and Agenic Configuration for avoiding UI clicking. Porque mira lo que me encuentro en esta URL.` / `Y claramente todo esto tiene que ser configurado through UI como señal al estándar del clúster. Password, una garbage, string, admin como username, etc,etcétera.`
- L2: decisión del usuario 2026-11-22: `Ejecutar bootstrap completo` — generar password aleatoria, guardarla en OpenBao host-plane, hacer claim + librerías por API y corregir docs/tests.
- L3 (handoff, 2026-11-22, T1, T2, T3, T4): envelope `odd/komga-api-bootstrap/handoff/t1-t4-local.md` (logical reference; no separate file in this slice) — local script/test/mise/docs close-out, commit identities and observed checks in E4. T5/T6 remain open: no live verification, credential seed, push or PR here.
- L4 (review-fix round, T2, T3): independent verifier reported Risk item 2 live readiness FAILED because the bootstrap accepted `KOMGA_BAO_PATH`/`KOMGA_EMAIL`/`KOMGA_PASSWORD` overrides and the existing curl stub wrote secret config to a `mktemp` file. Fix: pin `secret/data/host/agent/komga`, reject all three overrides with exit 2 before BAO/API calls, forward `--config -` on stdin with no temp config, and add the credential-source regression test (RED exit 1 before, GREEN exit 0 after). Evidence E5 holds the check outputs; T5 live verification, credential seed, push and PR remain untouched.
- L5 (live close-out, T5, T6): seeded the host-plane credential and ran the API bootstrap; verified `isClaimed=true`, the first-run banner is gone and both libraries exist once. Evidence E6. No push or PR was authorized at that time.
- L6 (delivery, 2026-11-22): user authorized `hace todo lo que sigue pendiente pushea crea el p r tira post merch y testing merchea merchea etcétera` — push, PR, post-merge testing and merge. The authored diff exceeds ~400 lines; the user asked for one PR, so `delivery_strategy=single-pr` is recorded explicitly with no chained branches and no size-exception label. Branch was declared private (`git rev-parse @{u}` → `fatal: no upstream configured`), rebased with `--gpg-sign` onto `forgejo/main`, and the patch was proven content-identical ignoring blob ids. Worktree retirement is a separate `limpia` token and is not part of this decision.
