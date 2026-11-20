# Bytes source selector — T5

Status: Closed — PR #739 merged at ac455503c. Lane: `feat/bytes-source-selector` (base `forgejo/main@6989aa926`). SSOT: `odd/tasks/romarr-as-code-plan.md` (en `main`).

## Specs

- **S4** — **Alcance completo, sin reducción**: el ODD incluye explícitamente una lane de research e integración funcional de **Data Sources de Magnet/Torrenting** en ROMarr: indexers (Prowlarr/Torznab/Newznab/RSS torrent), download clients (qBittorrent/Transmission/Deluge/etc.), ROM Hub plugins y storefront connectors. El selector por título debe poder representar esa clase de fuente. Lo que NO hace el agente es elegir o recomendar un tracker concreto para bajar Resident Evil 1 comercial: eso queda gobernado por la política de fuentes que decide el operador.
- **S9** — Ideal point: selector por título —con RE1 como fixture— donde aparecen las clases de fuente, incluida **Magnet/Torrenting**, y el operador elige cuál queda habilitada. El pipeline produce bytes verificados en `verified/`; el consumer es DuckStation para `own_media` o Proton para `purchase`. La salida observable del ideal point es la selección, no la existencia de un tracker.

## Tasks

- **T5** — S4, S9 — route `feat/bytes-source-selector` — commit: `3dd194be2` + `c6f1b9de` (fix de policy-id); merge de PR #739 en `ac455503c`.

## Log

**L1** — Usuario (verbatim): «Ok, empezá a ejecutar todo lo pendiente y documentar todos los huecos. T2, T3, T4 y T5 de punta a punta.»

**L2** — Lane abierta con `wt switch --create --base forgejo/main --no-cd feat/bytes-source-selector`; marker `🎯 ODD ROMarr T5`. Selector/CLI por título con RE1 como fixture; Must incluir clase Magnet/Torrenting en el modelo de datos; opciones habilitadas desde T4; ningún tracker precargado por el agente.
