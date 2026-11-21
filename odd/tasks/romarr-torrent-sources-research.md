# ROMarr Magnet/Torrenting sources research — T0

Status: Closed — PR #715 merged at `3b868bdcd`. Lane: `docs/romarr-torrent-sources-research` (creada desde `forgejo/main@ee4e4d2f`). SSOT del plan: `odd/tasks/romarr-as-code-plan.md` (worktree `~/workspaces/homelab.docs-romarr-as-code-plan`; espejo Engram #1939/#1940).

## Specs

- **S4** — **Alcance completo, sin reducción**: el ODD incluye explícitamente una lane de research e integración funcional de **Data Sources de Magnet/Torrenting** en ROMarr: indexers (Prowlarr/Torznab/Newznab/RSS torrent), download clients (qBittorrent/Transmission/Deluge/etc.), ROM Hub plugins y storefront connectors. El selector por título debe poder representar esa clase de fuente. Lo que NO hace el agente es elegir o recomendar un tracker concreto para bajar Resident Evil 1 comercial: eso queda gobernado por la política de fuentes que decide el operador.
- **S5** — La restricción de S4 es una **propiedad del sistema**, no una poda del ODD: el mecanismo genérico se implementa y documenta; la habilitación de una fuente concreta es una decisión del operador registrada en política. Un magnet no se auto-admite por existir en ROMarr.
- **S6** — Documentación oficial (`docs/PLUGINS.md`, `docs/GETTING-STARTED.md`, README de ROMarr): ROM Hub es plugin host; instalar ROMarr e instalar un plugin son pasos separados; un plugin agrega source o capability; metadata-only no es game search; los resultados entran por download client → import → verificación DAT; código de terceros corre con los permisos del proceso (seccomp en Linux; `ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` corre sin confinamiento y queda prohibido en producción); credenciales de plugins viven en ROM Hub; un login no abre archivos restringidos por sus dueños; cada upstream puede cambiar, caer o restringir archivos individuales.

## Tasks

- **T0** — S4-S6 — route `docs/romarr-torrent-sources-research` — commit: `6d6dff4a3` (post-rebase onto `forgejo/main@f7a06810`).

## Log

**L1** — 2026-11-19, usuario (verbatim): «Planear ese ODD como un Work Tree separado Y comité al ODD así compacto El contexto de esta sesión y recién ahí ejecutamos en la próxima request No quiero que ejecutes ahora con casi 50% de la ventana de contexto Entonces con todos esos lanes Ya tendríamos a un clic o una selección de Resident Evil 1 por ejemplo Las Data Sources de Magnet o Torrenting Sources? Quiero llegar a ese ideal point»

**L2** — 2026-11-19, usuario (verbatim): «el punto de entrada es #1939 → odd/tasks/romarr-as-code-plan.md → arrancar por T0 y T1.»

**L3** — Lane abierta con `wt switch --create --base forgejo/main --no-cd docs/romarr-torrent-sources-research`; base `ee4e4d2f`; marker `🔎 ODD ROMarr T0`. Fuentes oficiales consultadas: README, `docs/GETTING-STARTED.md`, `docs/PLUGINS.md`, `docs/INSTALL.md` de `github.com/BlizzHacker/romarr`. Ninguna fuente concreta queda habilitada por el agente.
