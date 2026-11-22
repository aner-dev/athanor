# ODD: komga-api-bootstrap — configuración de Komga por API, sin UI

Status: Active. Date: 2026-11-22.
Branch `feat/komga-api-bootstrap`. Base: `forgejo/main@f4f5fe66d`. Lane: feature worktree; no live changes until T5.

## Specs

- **S1**: `Creo que todavía falta un apartado que es el config as code o through API and Agenic Configuration for avoiding UI clicking.`
- **S2**: `Y claramente todo esto tiene que ser configurado through UI como señal al estándar del clúster. Password, una garbage, string, admin como username, etc,etcétera.`
- **S3**: `Ejecutar bootstrap completo` — generar password aleatoria, guardarla en OpenBao host-plane, hacer claim y librerías por API y corregir docs/tests.

## Scope

Cerrar el hallazgo del usuario: el primer arranque de Komga hoy exige crear usuario en la UI y declara las librerías como `UI-declared`, contradiciendo el estándar de configuración agentica. La solución usa `GET/POST /api/v1/claim` y `POST /api/v1/libraries` de la versión fijada 1.30.1, con la credencial en `secret/data/host/agent/komga` (fuera de `contracts/contract.yaml` y ESO, ADR-111 D6). Sin valores secretos en chat, argv ni archivos. La ejecución en vivo queda dentro de esta autorización; push y PR no están incluidos.

## Tasks

- [ ] T1 (S1-S3): abrir este lane desde `forgejo/main@f4f5fe66d` con el documento como primer commit. Route: worktree. Commit: pendiente.
- [ ] T2 (S1-S3): escribir `scripts/komga-bootstrap.sh` con `status`, `claim`, `libraries` y `all`: lee host-plane OpenBao, llama la API con headers por `curl --config -`, idempotente, sin secreto en argv ni salida. Route: worktree. Commit: pendiente.
- [ ] T3 (S1-S3): tests RED primero con API falsa y stubs: claim, librerías, idempotencia y ausencia del password en argv/salida. Route: worktree. Commit: pendiente.
- [ ] T4 (S1-S3): corregir `apps/media/komga/base/README.md` e inventario §6 de `docs/conventions/host-credential-standard.md`; registrar evidencia en este tracker. Route: worktree. Commit: pendiente.
- [ ] T5 (S3): sembrar la credencial con un solo desbloqueo y ejecutar el bootstrap en vivo; verificar `isClaimed=true` y las dos librerías por efecto. Route: host + live. Commit: evidencia aquí.
- [ ] T6 (S1-S3): checks aplicables, work-unit commits firmados, memoria y handoff; sin push/PR sin autorización. Route: worktree. Commit: pendiente.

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

## Log

- L1: usuario 2026-11-22 (verbatim): `Creo que todavía falta un apartado que es el config as code o through API and Agenic Configuration for avoiding UI clicking. Porque mira lo que me encuentro en esta URL.` / `Y claramente todo esto tiene que ser configurado through UI como señal al estándar del clúster. Password, una garbage, string, admin como username, etc,etcétera.`
- L2: decisión del usuario 2026-11-22: `Ejecutar bootstrap completo` — generar password aleatoria, guardarla en OpenBao host-plane, hacer claim + librerías por API y corregir docs/tests.
