# Feature: abs-oidc — SSO nativo Audiobookshelf ↔ Authelia

Branch `feat/abs-oidc`. Objetivo: login con Authelia en ABS sin romper
nada (móviles, API tokens, poller, break-glass nativo).

## Specs

- **S1:** OIDC nativo, NUNCA edge-filter (ExternalAuth) delante de ABS.
  Motivo: el filtro edge rompe clientes con Bearer token (apps móviles,
  API, poller) al mandarlos al login web. OIDC mantiene tokens nativos
  funcionando y da SSO en el browser. Precedentes: grafana + forgejo
  (OIDC), navidrome (edge-split solo porque no tiene OIDC).
- **S2:** Cliente OIDC `audiobookshelf` en Authelia: PKCE S256 + code flow,
  `redirect_uris` = `https://audiobookshelf.athanor.local/auth/openid/callback`,
  `.../auth/openid/mobile-redirect`, `audiobookshelf://oauth`;
  scopes `openid profile email` (+ `groups` solo si se usa);
  `authorization_policy: one_factor` + `consent_mode: implicit`
  (S1: un login abre todo, igual que grafana).
  `client_secret` generado via ESO contract (`oidc_client_audiobookshelf_secret`),
  nunca en el repo.
- **S3:** Lado ABS: OIDC habilitado, Issuer `https://auth.athanor.local`
  (auto-populate), client ID/secret del contrato, RS256, match-existing-users
  por username, auto-launch OFF, auto-register OFF, botón "Login with Authelia".
  Vía UI (Settings > Authentication) salvo que T1 encuentre API de server-settings.
- **S4:** `admin` nativo queda como break-glass (doctrina S2 sso-authelia:
  credenciales por app siempre alcanzables sin el proxy). Documentado, nunca removido.
- **S5:** Móviles y API tokens siguen intactos (sin forward-auth en el camino).
- **S6:** Matriz de verificación: SSO login OK, nativo OK, token API OK,
  poller OK, mobile-redirect registrado, Admin break-glass probado.
- **NO-GOALS:** edge-filter alternativo (rechazado con motivo arriba);
  auto-register (acceso explícito); tocar la librería/media.

## Tasks

- **T1** (S3): research — ¿expone ABS API de server-settings para OIDC
  (evitar el paso UI)? Si no, UI one-time documentado con screenshots descritos.
- **T2** (S2): entrada ESO `oidc_client_audiobookshelf_secret` en
  `contracts/contract.yaml` + `bao:converge` (ceremonia humana) + cliente
  Authelia en `apps/authelia/base/helm-release.yaml` (molde grafana).
- **T3** (S3): configurar OIDC del lado ABS (UI one-time humana o API si T1 la encuentra).
- **T4** (S6): matriz de verificación (SSO/nativo/token/poller/mobile/break-glass).
- **T5** (S4): documentar break-glass (qué revierte, dónde está el secreto, drill).
- **T6:** PR + CI + merge + post-merge L6 (route intacta, CNP sin cambios).

## Log

- **L1** (humano, verbatim 2026-11-18): "no me sale el sign in with authelia... porque no integraste authelia OIDC todavía? ... todas las UI tienen que tener OIDC y SSO así me puedo loguear simplemente con Authelia".
- **L2** (análisis previo, verificado): guía oficial Authelia↔ABS (PKCE S256, code flow, 3 redirect URIs); Authelia responde 200 y ya corre grafana+forgejo OIDC; ABS expone `/auth/openid/*`; forward-auth rompería Bearer/mobile (por eso S1).
- **L3** (humano, verbatim): "tira research con scouters para el feat/abs-oidc, analiza y racionalizá deeply, luego crea el worktree y commitealo, que yo lo ejecuto en sesion fresca".
