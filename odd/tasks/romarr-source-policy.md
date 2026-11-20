# ROMarr source policy catalog — T4

Status: Closed — PR #732 merged at 936c23b4. Lane: `docs/romarr-source-policy` (base `forgejo/main@6989aa926`). SSOT: `odd/tasks/romarr-as-code-plan.md` (en `main`).

## Specs

- **S4** — **Alcance completo, sin reducción**: el ODD incluye explícitamente una lane de research e integración funcional de **Data Sources de Magnet/Torrenting** en ROMarr: indexers (Prowlarr/Torznab/Newznab/RSS torrent), download clients (qBittorrent/Transmission/Deluge/etc.), ROM Hub plugins y storefront connectors. El selector por título debe poder representar esa clase de fuente. Lo que NO hace el agente es elegir o recomendar un tracker concreto para bajar Resident Evil 1 comercial: eso queda gobernado por la política de fuentes que decide el operador.
- **S5** — La restricción de S4 es una **propiedad del sistema**, no una poda del ODD: el mecanismo genérico se implementa y documenta; la habilitación de una fuente concreta es una decisión del operador registrada en política. Un magnet no se auto-admite por existir en ROMarr.
- **S6** — Documentación oficial (`docs/PLUGINS.md`, `docs/GETTING-STARTED.md`, README de ROMarr): ROM Hub es plugin host; instalar ROMarr e instalar un plugin son pasos separados; un plugin agrega source o capability; metadata-only no es game search; los resultados entran por download client → import → verificación DAT; código de terceros corre con los permisos del proceso (seccomp en Linux; `ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` corre sin confinamiento y queda prohibido en producción); credenciales de plugins viven en ROM Hub; un login no abre archivos restringidos por sus dueños; cada upstream puede cambiar, caer o restringir archivos individuales.

## Tasks

- **T4** — S4, S5, S6 — route `docs/romarr-source-policy` — commit: `936c23b4` (merge de PR #732).

## Log

**L1** — Usuario (verbatim): «Ok, empezá a ejecutar todo lo pendiente y documentar todos los huecos. T2, T3, T4 y T5 de punta a punta.»

**L2** — Lane abierta con `wt switch --create --base forgejo/main --no-cd docs/romarr-source-policy`; marker `📜 ODD ROMarr T4`. Catálogo de fuentes permitidas con clase, `repo@ref`/endpoint, capability y motivo; seccomp obligatorio; FlareSolverr como decisión separada.
