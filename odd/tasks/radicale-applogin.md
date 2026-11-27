# fix/radicale-applogin — edge→app-login para DAV nativo

Status: Active
Lane: ~/workspaces/homelab.fix-radicale-applogin — branch fix/radicale-applogin off forgejo/main

## Specs

S1 — Post-merge #627: el filtro edge ExternalAuth exige SSO Authelia en cada request. DAVx5/Thunderbird no hacen SSO (no hay OIDC en radicale) → sync contract roto. Precedentes linkding/komga: app-login con blocker cuando el hop Authelia rompe clientes no-browser.
S2 — Cambios: quitar filter edge de la ruta radicale, fila coverage → app-login/n-a con blocker, sacar líneas radicale del grant (tiles queda edge).

## Tasks

- T1 [x] Ruta sin filter + coverage app-login + grant sin radicale
- T2 [ ] Gates + push + PR + merge + verify 401/207 DAV

## Log

L1 — 2026-11-18: ESO sync True, mount non-empty, edge 302 OK — pero todo eso solo sirve a browsers. El sync real (DAVx5) necesita Basic nativo.
