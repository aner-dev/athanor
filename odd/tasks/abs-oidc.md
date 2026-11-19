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

- **T1** (S3): research — ¿expone ABS API de server-settings para OIDC?
  **DONE** → sí: `PATCH /api/auth-settings` (admin Bearer), no `/api/settings`
  (whitelisted desde v2.36.1). Ver L4.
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
- **L4** (evidencia T1, 2026-11-18): ABS **sí** expone escritura de OIDC por API.
  `PATCH /api/auth-settings` (admin `isAdminOrUp`, Bearer de usuario admin,
  merge parcial campo a campo) es el camino; `PATCH /api/settings` ya NO acepta
  claves de auth desde v2.36.1 (`PATCHABLE_SETTINGS_KEYS`). Claves exactas
  (`server/objects/settings/ServerSettings.js`): `authOpenIDIssuerURL`,
  `…AuthorizationURL`, `…TokenURL`, `…UserInfoURL`, `…JwksURL`, `…LogoutURL`,
  `…ClientID`, `…ClientSecret`, `…TokenSigningAlgorithm`,
  `…ButtonText`, `…AutoLaunch`, `…AutoRegister`, `…MatchExistingBy`,
  `…MobileRedirectURIs[]`, `…GroupClaim`, `authActiveAuthMethods`.
  `GET /api/auth-settings` **devuelve el client secret** en claro: su respuesta
  es material y no se imprime.
  Ciclo de vida del cliente OIDC en ABS: `useAuthStrategy`/`unuseAuthStrategy`
  hacen efecto en vivo, pero el `client`/`strategy` está cacheado ⇒ editar
  endpoints **con `openid` ya activo no toma efecto**; el orden seguro es
  (1) PATCH de campos con `authActiveAuthMethods: ["local"]`, (2) PATCH que
  agrega `openid`. `construct()` descarta `openid` si la config está incompleta
  y fuerza `local` si la lista queda vacía.
  Discovery NO es requisito de runtime (`new Issuer({...})` con URLs explícitas);
  el server sí hace legs server-side al **JWKS** y al **token endpoint** en el
  login ⇒ el pod ABS debe alcanzar `auth.athanor.local` (mismo problema del
  forgejo: pod→VIP muerto ⇒ endpoint TLS in-cluster + `hostAliases`).
  ABS v2.38.0 (la desplegada) manda PKCE S256 **también en el flujo web** y
  exige S256 en el móvil (`OidcAuthStrategy.generatePkce`). Rutas:
  `/auth/openid/callback`, `/auth/openid/mobile-redirect`.
  Endpoints Authelia vistos en vivo (`/.well-known/openid-configuration`):
  `jwks_uri=/jwks.json`, `authorization=/api/oidc/authorization`,
  `token=/api/oidc/token`.
  Consecuencia: S3 se cumple sin paso por la UI, pero exige un script idempotente
  (`docs/conventions/runtime-settings-as-code.md`), no clics.
- **L5** (decisión de orden de cutover, 2026-11-18): el cliente Authelia
  referencia `client_secret.path` como **archivo montado**; un path ausente es
  fatal al boot del engine (incidente `odd/tasks/authelia-empty-oidc.md`). Por
  eso la entrada del contrato + la clave del `ExternalSecret` van en un PR
  propio y **mergean antes** que el bloque `clients[audiobookshelf]`
  (TIL `2026-11-16-a-consumer-flip-needs-a-cutover-order.md`).
  Evidencia de la ceremonia: `eval "$(mise run bao:auth -- --root)"` (el hijo de
  sesión es `agent-session-reader`, no lee `k8s/*`: el primer intento dio 403 en
  planificación y no escribió nada), `AUTHELIA_OIDC_AUDIOBOOKSHELF_CLIENT_SECRET`
  generado por `openssl rand -hex 32` dentro del mismo proceso, `bao:converge`
  → `created=0 added=1 rotated=0 preserved=62`,
  `bao:audit` → `0 error(s), 0 warning(s)`. Valor jamás impreso ni commiteado.
- **L6** (evidencia del cutover, 2026-11-19): PR #687 (contrato + clave del
  ExternalSecret) mergeado → `main=f8f7d867d`. `flux reconcile kustomization
  layer-05-apps --with-source` → `applied revision …@sha1:f8f7d867d`; a los 10s
  `Secret/authelia-cookie` ya listaba `oidc_client_audiobookshelf_secret`
  (nombres por `go-template`, nunca el valor) y `ExternalSecret` →
  `Ready=True SecretSynced`. **Recién entonces** se pusheó el bloque
  `clients[audiobookshelf]`. La ventana de riesgo que evitó: si el pod de
  Authelia arranca con un `client_secret.path` sin archivo, el motor no bootea y
  se cae el plano de identidad completo.
- **L7** (slices 2-4, 2026-11-19): PR #690 con cuatro commits — cliente Authelia
  (PKCE S256 exigido por cliente), alcanzabilidad del pod (hostAliases al
  ClusterIP pinneado + CA interna por `NODE_EXTRA_CA_CERTS` + UNA lane de egress
  + consumidor nuevo en la CNP del issuer + label `trust.athanor.io/root-ca` en
  el Namespace `media`), settings-as-code (`oidc.settings.json` + task
  idempotente + test offline) y docs (README, coverage `oidc`, break-glass §5,
  comentario de la route).
  Medido offline: `kustomize build` de las tres capas; `helm template`
  app-template 5.3.0 (las claves `hostAliases` y el branch `secret` de
  persistence existen en su `values.schema.json`) y authelia 0.11.22 (el cliente
  renderiza con `require_pkce: true` / `S256`); test del task → `PASS (7 casos)`;
  `test-identity-plane-coverage.sh` → `PASS 83 | FAIL 6` (los 6 preexistentes y
  baselined, `NEW 0 | STALE 0`, incluido `PASS oidc row has its client`).
  **Corrección de rumbo del scout:** el bundle del CA raíz se entrega por un
  `Bundle` con `namespaceSelector`, y `media` no traía el label ⇒ montar ese
  Secret sin el label habría dejado el único pod en `FailedMount` (con
  `Recreate`, outage). El label es parte del slice, no un extra.
- **L8** (gap abierto, 2026-11-19): `W3/W4/W7/W9` necesitan `ABS_TOKEN`
  (host-plane). `secret/host/abs` existe en OpenBao pero el hijo de sesión
  (`agent-session-reader`) no lo puede leer; el humano eligió sembrar
  `admin_token` con `host-seed` bajo root. Sin ese token la matriz queda
  `not-run` y el veredicto del plan sigue `unverifiable`: no se declara verde.
- **L9** (humano, 2026-11-19, verbatim): "Hacer el Seed Voss, todo el Secret
  Management Harness fue refinado y refactorizado para que los agentes sigan al
  estándar y apliquen tanto la username como password credentials. Ejecutada
  punto a punta voz ahora." → ejecutado de punta a punta por el agente:
  la entrada `audiobookshelf-admin` del machine DB (path sin diálogo, el mismo
  que usa `bao:auth`) aporta **username** y **password**; `host-seed request`
  → `record absent / mode: create-only`; `host-seed seed --ack` →
  `result=created properties=username,password`; verificación por forma
  (`username len=5`, `password len=44`, nunca el valor). El primer intento
  falló con "cannot read … the failure is not 'record absent'": fue una lectura
  transitoria, no un problema del registro (el read crudo devolvía
  `No value found`).
- **L10** (dos defectos hallados al ejecutar la matriz, no leyendo manifests,
  2026-11-19): (a) el entrypoint de la imagen define
  `ROUTER_BASE_PATH ?? '/audiobookshelf'` (`/app/index.js:50`) y
  `isValidWebCallbackUrl` exige que el callback empiece con esa base ⇒ el flujo
  web del browser devolvía `400 Invalid callback URL`; medido:
  `callback=…/audiobookshelf/login` → 302 a Authelia, `callback=…/login` → 400.
  Fix: `ROUTER_BASE_PATH=/` en el HelmRelease. (b)
  `authOpenIDSubfolderForRedirectURLs` ausente se interpola como
  `/undefined/auth/openid/…` en el `redirect_uri`; la migración `v2.17.4` lo
  escribe recién si OIDC está habilitado **al boot**, y acá se habilitó en
  runtime ⇒ hubo que forzar el PATCH. Además el applier normalizaba `null`→`""`
  y daba "match" mientras el runtime seguía roto: ahora esa clave se compara sin
  normalizar y hay caso de regresión en el test offline.
  Resultado medido: W1-W7, W9, W11 en verde; W8/W10 esperan browser y teléfono.
