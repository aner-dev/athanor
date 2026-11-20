# ROMarr config as code — T2

Status: Closed — PR #729 merged at e42a0b41. Lane: `feat/romarr-as-code` (base `forgejo/main@6989aa926`). SSOT: `odd/tasks/romarr-as-code-plan.md` (en `main`).

## Specs

- **S6** — Documentación oficial (`docs/PLUGINS.md`, `docs/GETTING-STARTED.md`, README de ROMarr): ROM Hub es plugin host; instalar ROMarr e instalar un plugin son pasos separados; un plugin agrega source o capability; metadata-only no es game search; los resultados entran por download client → import → verificación DAT; código de terceros corre con los permisos del proceso (seccomp en Linux; `ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` corre sin confinamiento y queda prohibido en producción); credenciales de plugins viven en ROM Hub; un login no abre archivos restringidos por sus dueños; cada upstream puede cambiar, caer o restringir archivos individuales.
- **S8** — Fronteras arquitecturales inmutables: ADR-129 (un solo writer de `media/games`), RomM como frontend de biblioteca, DAT/checksum como identidad, procedencia registrada (PR #697: ya no se exige pero sí se registra), firmware/keys fuera del corpus, secretos por OpenBao/ExternalSecret nunca en git.

## Tasks

- **T2** — S6, S8 — route `feat/romarr-as-code` — commit: `e42a0b41` (merge de PR #729).

## Log

**L1** — Usuario (verbatim): «Ok, empezá a ejecutar todo lo pendiente y documentar todos los huecos. T2, T3, T4 y T5 de punta a punta.»

**L2** — Lane abierta con `wt switch --create --base forgejo/main --no-cd feat/romarr-as-code`; marker `🛠️ ODD ROMarr T2`. Perfil declarativo + applier idempotente sobre `/config/romarr.json`, backup, `--check`, readback, secretos fuera de git, staging `/downloads/rom-hub`.
