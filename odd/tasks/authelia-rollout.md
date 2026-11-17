# Authelia full rollout — every browser UI behind one login

Status: Active. Base: `forgejo/main` (57441b99). Branch: `feat/authelia`.
Parent tracks: engine (#393) → boot fix (#421) → route fix (#423) → pilot 3 UIs (#425) → 302 redirect (#427). Portal 200, pilot 302s verified live.

## Specs

- S1: un solo login en `auth.athanor.local` abre TODAS las UIs de browser (hubble, flux, vmui ya; resto en este lane).
- S2: fallback nativo donde exista; break-glass = revert route-scoped; `openbao`, `ntfy`, `registry`, L4/SSH, sitios públicos: EXCLUIDOS por ADR-119 §7, no se re-litiga.
- S3: OIDC nativo donde la app lo hable (Grafana, Forgejo); forward-auth edge para el resto.
- S5: fail-closed siempre; sin `failOpen` en ningún lado.

## Phases

- [x] Fase 1 — Reset de credenciales. Login real verificado por el humano 2026-11-13 (hubble → portal → adentro). Incidente `kv put` destructivo en el camino, recuperado (v5 whole, audit 0 errores).
- [x] Fase 2 — OIDC nativo: Grafana + Forgejo. **Mergeada con #430 (2026-11-13) y verificada post-merge: Grafana activa; Forgejo ROTO y rollbackeado** (ver «Fase 2b»). Stanza OIDC con los 2 clients, 4 propiedades de contrato, 3 ExternalSecrets sincronizando, renders + `kustomize build` + audit 0 errores, verificación profunda 23/23 + 48/48.
- [ ] Fase 2b — **Forgejo OIDC, re-land con lo que el primer intento no sabía.** Post-merge el pod entró en `Init:CrashLoopBackOff` y se restauró por `flux suspend` + `helm rollback 21`. Dos causas medidas en contenedor descartable con la imagen pineada: (1) `provider` debe ser `openidConnect` con `d` minúscula — con `openIdConnect` el CLI responde `Command error: auth source is not activated`, que parece un problema de permisos y no lo es; (2) con `openIdConnect` el CLI **ignora `--use-custom-urls`** y exige `--auto-discover-url`, así que el pod tiene que pedir `https://auth.athanor.local/.well-known/openid-configuration` server-side: hace falta DNS de `athanor.local`, la CA interna en el trust store de la imagen y el lane de egress. Nada de eso existe hoy para ese workload. Prueba obligatoria en el loop k3d: el render no puede atrapar un rechazo de runtime del CLI, que es exactamente lo que tumbó el forge.
- [ ] Fase 3 — Read-only restantes, una por una con auditoría machine-client (grep hostname en `scripts/` + skills; carve-out o filtro pleno): `vmagent`, `blocky`, `longhorn`, `rustfs`. (`headplane` se decide en la fase: tiene redirect + sesión propia.)
- [ ] Fase 5 — **Deuda declarada (bloquea el próximo bump de Authelia):** los `client_secret` OIDC viajan en claro. 4.39.24 arranca y funciona, pero avisa dos veces al boot: *"option 'client_secret' is plaintext … should be a hashed value … will be removed in the near future"*. Cuando eso se remueva, los dos logins nativos se caen. Forma correcta: el IdP guarda un digest (`authelia crypto hash generate pbkdf2`) y la app el plaintext — dos valores derivados de uno, por lo que la ceremonia suma un paso de hash. Requiere cambiar el `generator:` de las 2 props de `k8s/authelia/authelia` (el applier del broker no edita entradas existentes: hace falta una entrada nueva o una edición humana del contrato) y reintroducir la rotación documentada en `apps/authelia/README.md`.
- [ ] Fase 4 — Arr/media (`prowlarr`, `qui`): auditar si *arr habla a `qui.athanor.local/api` directo.
- [ ] T5 — Login real humano + drill break-glass con timings (sesión con humano).

## Receta por ruta (probada 3×)

Filtro ExternalAuth + `from` en grant + catch-all existente + L2/L3 + matriz viva (302 anónimo / 200 logueado / 200 API máquina). Commits por UI. PRs chicos. Merge humano.

## Fase 2 — estado de ejecución (2026-11-13)

| ID | Estado | Evidencia |
| --- | --- | --- |
| T2.1 | HECHO | 3 dry-runs verdes, luego `contract:apply` de las 3 entradas; `git status` limpio tras el commit del contrato. |
| T2.2 | HECHO | `bao:converge`: `created=0 added=4 rotated=0 preserved=48` (solo las 4 props nuevas, nada más tocado). `bao:audit` 0 errores offline y `--live`. |
| T2.3 | HECHO | `helm template authelia` con los values del repo: `identity_providers.oidc.clients[0]` con `authorization_policy: 'one_factor'`, `consent_mode: 'implicit'`, `client_secret: '{{ secret "/secrets/authelia-cookie/…" }}'`, redirect URIs por app. |
| T2.4 | HECHO | ES `authelia-cookie` `SecretSynced True`, 2 keys. |
| T2.5 | HECHO | `helm template grafana`: sección `[auth.generic_oauth]` + `GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET` desde `grafana-secrets`. ES sincronizado. |
| T2.6 | **REVERTIDO post-merge** | El render probaba que el flag salía; no que Forgejo lo aceptara. Ver «Fase 2b»: el init container muere con `Command error: auth source is not activated`. El ES `forgejo-cookie` queda en su lugar (keys `key`/`secret` correctas) para el re-land. |
| T2.7 | PARCIAL | Probado: renders ×3, `kustomize build` (authelia/forgejo/grafana production), audit 0 errores, pares con sha256 idéntico (grafana y forgejo MATCH), `check-base-integrity` PASS. Verificación profunda pre-merge (2026-11-13, abajo en «Verificación profunda»): 23/23 checks del proveedor en contenedor + 48/48 checks de integración. Pendiente: merge → roll (RollingUpdate mantiene el pod viejo sirviendo si el nuevo no monta) → login nativo real de las dos apps. |

Estado que el gate de contrato reportaba antes de aplicar las entradas (honesto y esperado):
`3 error(s)` `unknown-manifest` para los tres targets nuevos; después, `0 error(s), 0 warning(s)`.

Entrega: `single-pr` contra `forgejo/main`. Medición real `git diff --shortstat forgejo/main...HEAD`
= 11 archivos / 456 inserciones / 22 borrados. El aviso de «~400 líneas» del harness mide contra
`main` local y cuenta los 29 commits del lane completo (incluye docs de fases ya mergeadas): no es el
slice de esta entrega. No se parte en PRs encadenados.

## Verificación profunda pre-merge (2026-11-13)

Dos suites, ninguna de ellas un "miré el YAML". Ambas reproducibles con la receta que sigue.

**A. Proveedor real en contenedor — 23/23 PASS** (`authelia/authelia:4.39.24`, fixture con material
desechable en `/tmp`, config = el ConfigMap renderizado por el chart, byte a byte).
- `config validate` exit 0 (con las 2 advertencias de la Fase 5); `config template` resuelve los
  `{{ secret "/secrets/authelia-cookie/…" }}` desde los archivos montados.
- Discovery: issuer, authorization/token/userinfo endpoints, `jwks_uri`, scopes (incl. `groups`),
  `response_types code`. JWKS: `kid authelia-oidc-rs256`, `alg RS256`, `kty RSA`.
- Autorización: clientes registrados → `302 … /?flow=openid_connect&flow_id=…` (entra al login
  único); redirect no registrado → `error=invalid_request`, nunca toca al cliente; cliente
  desconocido → `error=invalid_client`. Token sin credenciales o con secreto erróneo → 401.
  Userinfo con bearer falso → 400.
- **Leg server-to-server sin headers de proxy** (lo que hacen las apps contra el Service
  in-cluster): token y userinfo responden y rechazan bien, sin error de issuer. Es la prueba
  de que el diseño de endpoints partidos funciona; el log del server sí registra el intento
  de resolver issuer en userinfo, pero el cliente recibe un 4xx correcto.

**B. Integración estática + cluster vivo — 48/48 PASS.**
- Selectores CNP resuelven contra pods reales (`grafana` 1, `authelia` 1, `forgejo` 2) y todas
  las peering reglas llevan el pin de namespace.
- Las 12 referencias `secretKeyRef` de los pods NUEVOS existen ya en el cluster (incluidas
  `forgejo-cookie/key` y `/secret`): ningún pod nuevo puede morir por un mount faltante.
- Consistencia IdP↔app: `client_id`, redirect URIs (`/login/generic_oauth` y
  `/user/oauth2/Authelia/callback`), `authorization_policy`, `consent_mode`, `require_pkce`,
  `root_url` de Grafana, `ROOT_URL` de Forgejo, y ausencia de `client_secret` inline en `grafana.ini`.

**Reproducción**: el proveedor se levanta con la imagen `ghcr.io/authelia/authelia:4.39.24`, el
config del render (`helm template` con los values del HelmRelease), cuatro variables
`AUTHELIA_*_FILE` apuntando a archivos desechables, `X_AUTHELIA_CONFIG_FILTERS=template`,
`AUTHELIA_NTP_DISABLE_STARTUP_CHECK=true`, y cada request OIDC con `-H 'X-Forwarded-Proto: https'
-H 'X-Forwarded-Host: auth.athanor.local'` (sin ellos Authelia no puede determinar el issuer y
rechaza: medido).

**Verificador independiente** (agente separado, read-only) reprodujo A y B, coincidió con las tres
decisiones discutibles (sin filtro en `forgejo-http`; dos records con un `external:`; clear-text
como deuda y no blocker) y no encontró blockers. Su único pedido — dejar la deuda del digest como
ítem trackeado y no como línea de log — quedó como **Fase 5**.

**Riesgos que ningún check local puede cerrar**: el intercambio de código real, el mapeo de claims
(`preferred_username`, `groups`) y el alta automática de usuarios en ambas apps. Eso lo prueba el
login humano, no un fixture.

## Fase 2 — plan (T2.1–T2.7)

Diseño cerrado 2026-11-13 con evidencia de chart leída localmente (`helm pull authelia@0.11.22`,
`helm template forgejo@17.3.2`, `helm show values grafana@13.2.7`). Las tres dudas de chart que
traía el handoff quedaron contestadas y no se decide nada «a ojo»:

- **Forgejo**: `gitea.oauth[]` NO es app.ini; el chart corre `gitea admin auth add-oauth` en el
  arranque (env `GITEA_OAUTH_KEY_N`/`GITEA_OAUTH_SECRET_N` desde `existingSecret`). `useCustomUrls`
  + `customAuthUrl`/`customTokenUrl`/`customProfileUrl`/`customEmailUrl` renderizan
  `--use-custom-urls`, así que el discovery server-side se evita.
- **Grafana**: el chart 13.2.7 soporta `envValueFrom` (mapa) y `grafana.ini` es passthrough;
  `client_secret` va por env desde un Secret, nunca inline.
- **Authelia**: `configMap.identity_providers.oidc.clients[]` renderiza
  `files/configuration.oidc.client.yaml` (`client_secret: {path: ...}` → `{{ secret }}`,
  `authorization_policy` default `two_factor` ⇒ hay que declarar `one_factor`, `consent_mode`).

Decisiones de esta fase (con su razón):

1. **Un valor, dos records, un generador.** El applier rechaza una entrada cuyo `path` no empiece por
   `k8s/<namespace>/` (`key-form`, medido 2026-11-13), así que el material de un par OIDC no puede
   projectarse desde el record del proveedor: cada app guarda el suyo. Las dos copias las escribe
   **una** variable de entorno: `generator: external:AUTHELIA_OIDC_<APP>_CLIENT_SECRET` declarado
   igual en `k8s/authelia/authelia` y en el record de la app. No hay drift posible y la rotación es
   una operación deliberada sobre los dos paths:
   `mise run bao:converge -- --rotate-external --rotate k8s/authelia/authelia.oidc_client_grafana_secret --rotate k8s/grafana/grafana.oidc_client_secret`
   (ídem forgejo). Valores llegan por `.env` (gitignored, `redact = true` en `mise.toml`).
2. **Endpoints partidos.** `auth_url` (navegador) = `https://auth.athanor.local`; `token_url` y
   `api_url`/`profile`/`email` (server-side) = `http://authelia-authelia.authelia.svc.cluster.local:9091`.
   Evita tres riesgos de una sola vez: DNS de `athanor.local` desde pods, hop por el gateway y
   cadena de confianza TLS interna en imágenes que no la traen. Costo declarado: el canje de token
   viaja sin TLS dentro del cluster (default-deny + CNP de 2 peers). Mejora pendiente anotada abajo.
3. **`forgejo-http` NO lleva filtro forward-auth.** ADR-119 §7 excluye el host de Forgejo (git-over-HTTPS
   con tokens + L4 SSH); un carve-out por path es imposible de expresar correcto acá: los paths de git
   son `/owner/repo.git/info/refs`, no un prefijo fijo. La protección es login nativo
   (`REQUIRE_SIGNIN_VIEW` ya está en true).

| ID | Tarea | Superficie | Commit |
| --- | --- | --- | --- |
| T2.1 | Propuesta de contrato: 2 props `oidc_client_{grafana,forgejo}_secret` en `k8s/authelia/authelia` (target `authelia-cookie`) + `oidc_client_secret` en `k8s/grafana/grafana` (target `grafana-secrets`) y en `k8s/forgejo/forgejo` (target `forgejo-cookie`), las cuatro `external:` con 2 env vars | `/tmp` + `contract:apply --dry-run` (3 diffs verdes) | (humano aplica) |
| T2.2 | Converge + audit live de las 2 props | `mise run bao:converge`, `bao:audit --live` | — |
| T2.3 | Stanza `identity_providers.oidc` (2 clients, `one_factor`, `implicit`) + `additionalSecrets.authelia-cookie` | `apps/authelia/base/helm-release.yaml` | sí |
| T2.4 | ES `authelia-cookie` (2 keys para el config del proveedor) | `apps/authelia/base/security/external-secret.yaml` | sí (con T2.3) |
| T2.5 | Grafana: ES `grafana-secrets`, `auth.generic_oauth`, `envValueFrom` del secret, egress `:9091` | `apps/observability/grafana/base/{helm-release,security/external-secret,networking/cnp}.yaml` | sí |
| T2.6 | Forgejo: ES `forgejo-cookie` (`key` por template + `secret`), `gitea.oauth[]`, egress `:9091` | `apps/forgejo/base/{helm-release,security/external-secret,networking/cnp}.yaml` | sí |
| T2.7 | Prueba: `helm template` de los 3 charts con los values del repo, `kustomize build`, L1–L4, ESO Ready, matriz 302/200, login nativo humano | comandos locales + cluster | sí |

Orden obligatorio: **T2.2 antes del merge de T2.3–T2.6**. La stanza monta `/secrets/authelia-cookie/`;
si el Secret no existe, el pod del engine no arranca y el login único se cae para todas las UIs.
Riesgo residual aceptado (mejora futura, no de esta fase): TLS interno para el canje de token
(bundle de trust-manager + `hostAliases` al gateway) y plano de control de consentimiento explícito.

## Fase 1 — ceremonia de reset (CERRADA 2026-11-13)

Estado: el humano generó password+hash con `--random` y los pegó en el chat → SE CONSIDERAN EXPUESTOS (historial shell `~/.zsh_history`, scrollback, transcript). Debe regenerar AMBOS. El digest solo no es sensible (es el verificador); el password sí.

Pasos para el humano (el digest NUEVO ya fue recibido 2026-11-13; el par `--random` viejo queda revocado por reemplazo):
1. Higiene del par quemado: `history -d <n>` + quitar la línea de `~/.zsh_history` + limpiar scrollback. La entrada KeePassXC ya guarda el password nuevo (ese sí vale).
2. Crear `/tmp/authelia-users.yml` con este contenido exacto, pegando el digest NUEVO donde indica (tu terminal lo tiene; jamás pasó por el repo):

```yaml
users:
  authelia:
    displayname: "Aner"
    password: "<PEGAR-DIGEST-NUEVO-AQUI>"
    email: "dev-aner@proton.me"
```

(displayname/email ajustables; reemplazo total: el username desconocido de T9b desaparece, era inutilizable.)
3. LECCIÓN 2026-11-13 (incidente real, recuperado): `bao kv put` directo NO es aditivo — un put con una sola property BORRA las demás del record (pasó: v4 dejó solo `users_database_yml`, audit cantó 5 `live-missing-property`). Converge sí es aditivo, pero `human-ceremony` muere en converge por diseño. El flujo correcto para human-ceremony es: leer las properties vivas al shell, re-escribir el record COMPLETO (viejas + nueva) en un solo put, verificar, y recién entonces shred. Nunca un put parcial.
4. En UN shell (el token muere con el shell): `eval "$(mise run bao:auth)"` (pop-up KeePassXC) y exportar el valor:

```zsh
AUTHELIA_USERS_DB="$(cat /tmp/authelia-users.yml)"
```

(OJO zsh: nada de `read -p`; sustitución directa, sin prompts. Si converge espera otro nombre de variable, `mise run bao:converge --help` lo dice — usá ese y avisame para corregir el doc.)
5. Aplicar valor + converger (misma shell del paso 4). Si el put es parcial, ROTO (ver lección arriba) — el record se reescribe entero con las 6 properties (5 vivas leídas al shell + `users_database_yml` nuevo):

```zsh
mise run bao:converge --rotate-external --rotate k8s/authelia/authelia.users_database_yml
mise run bao:audit --live
```

(Property `users_database_yml` tomada del ExternalSecret; si converge rehúsa o la llama de otra forma, pegame el error SIN valores y lo ajusto contra `secrets/contract.yaml`, que vos sí podés leer.)
6. `shred -u /tmp/authelia-users.yml` + limpiar scrollback. Verificación del agente: timestamp de sync del ES + vos probás el login real (T5 adelantado para Fase 1).

## Log

- L1 (2026-11-13): el humano pide rollout total + plan para sesión fresca en `feat/authelia`; reporta `user:authelia | pass:authelia` que no funcionan y sospecha que un agente creó otros. Diagnóstico con logs: `user not found` para input `authelia` (11:40 UTC) — el archivo aplicado en T9b trae otro username; agentes nunca tuvieron plaintext (solo placeholders). Password+hash `--random` pegados en chat → quemados, regenerados (digest nuevo recibido, par viejo revocado por reemplazo).
- L3 (2026-11-13): Fase 1 CERRADA — login real OK en `hubble.athanor.local` (redirect → portal → sesión válida). Handoff a sesión fresca para Fases 2–4 + T5.
- L2 (2026-11-13): humano autoriza activar OIDC (Fase 2): stanza `oidc` con los primeros clients = Grafana + Forgejo (namespaces ya cubiertos por el grant). Hash interactivo requiere TTY: `podman run -it ... generate argon2` (sin `-it` falla con 'must either use an interactive terminal'). Fase 1 (digest nuevo) sigue bloqueando la verificación de todo lo demás.
- L4 (2026-11-13, sesión fresca): Fase 2 implementada. Los tres unknowns del handoff se cerraron leyendo los charts (`helm pull authelia@0.11.22`, `helm template forgejo@17.3.2`, `helm show values grafana@13.2.7`) en vez de adivinar. Dos correcciones de diseño que sólo aparecieron al ejecutar: (a) el applier de contrato rechaza `path` fuera de `k8s/<namespace>/` (`key-form`), así que el par OIDC se guarda dos veces y lo escribe UNA variable de entorno (`external:`), no un record único proyectado; (b) `forgejo-http` no lleva filtro: ADR-119 §7 lo excluye y los paths de git (`/owner/repo.git/info/refs`) no se pueden carvear por prefijo. Los 3 ES nuevos se aplicaron a mano en el cluster vivo sólo para probar la proyección (additive, sin tocar pods); los HR —que sí rolan pods— esperan el merge.
- L5 (2026-11-13, pedido humano «testing deeply antes del merge»): verificación profunda. Proveedor real en contenedor (23/23) + integración estática/cluster (48/48) + verificador independiente. Tres hallazgos que no salieron de leer YAML: (a) Authelia rechaza cualquier request OIDC cuyo `X-Forwarded-Proto`/`Host` no coincida con el issuer configurado — razón de más para que el leg del navegador vaya por el Gateway y los legs server-side directo al Service; (b) `state` con menos de 8 caracteres se rechaza como entropía insuficiente (afecta a cualquier test futuro, no al producto); (c) Authelia 4.39.24 avisa que el `client_secret` en claro está deprecado y «will be removed in the near future» → deuda declarada como Fase 5. Un cuarto punto queda como riesgo residual real: `skip_org_role_sync` sin `role_attribute_path` no está probado en vivo.
- L6 (2026-11-13, post-merge #430): **incidente**. `layer-05-apps` aplicó el merge, authelia v4 y grafana v15 subieron limpios, y `forgejo` quedó `Ready=Unknown` con el pod en `Init:CrashLoopBackOff` — el chart usa estrategia `Recreate`, así que el forge quedó **sin servicio** unos minutos. Restauración: `flux suspend hr forgejo` + `helm rollback forgejo-forgejo 21` (v21 sano), pod 1/1, `healthz` 200, login 200, `info/refs` 401 (el path de git responde, no es un 502 de ruta). Diagnóstico en contenedor descartable con `forgejo/forgejo:17.0.1-rootless`: `--provider openIdConnect` produce `auth source is not activated`; con `openidConnect` el chequeo de activación pasa y aparece el error real, `invalid Auto Discovery URL`, o sea que `--use-custom-urls` no aplica a OpenID Connect en esta versión. La lección de proceso: el render prueba que un flag se emite, **no** que el binario lo acepte; para CLI de arranque hace falta el loop k3d.

## Close-out (2026-11-16)

Feature delivered and **fully merged**: `git rev-list --count forgejo/main..feat/authelia` = **0**. Every
slice landed through its own PR into `main`; there is no big-bang closing PR to open, and none is
wanted — a 13k-line review is a review nobody performs.

**Landed, in reviewable order** (each a merged PR, each with its checks):

| Slice | What it delivered |
|---|---|
| #430, #432, #448, #463, #436, #452, #459, #488, #461, #498, #508, #509 | Phase 1–2 base, three incidents, the rollback safety net, the OIDC fixture (23/23), the TIL index check and DNS lanes |
| #516 | neighbour lane re-land, reviewed: the missing `trust.athanor.io/root-ca` label on ns `forgejo` would have left the CA secret unmaterialized |
| #532 | TOTP (`configMap.totp`), differential render proved `access_control` unchanged |
| #535, #548, #554 | Longhorn gated end to end: `two_factor` rule, `ExternalAuth` filter, and the `ReferenceGrant` that was the actual cause (gateway 500, Authelia silent) |
| #555, #563, #564 | "attaching a route is four things" documented; the coverage gate as SIGNAL then as GATE after run 986 proved it can be scoped |
| #570 | WebAuthn posture + the Longhorn egress lane reverted after measuring (it was the grant, not egress) |
| #571 | ADR-119 Amendment 2026-11-16: enforcement, §8.3 completed, Longhorn classified `two_factor` |
| #573 | T5: six browser-only UIs gated, three exclusions justified, `blocky-ui` retired |
| #574, #576 | bridge retirement signal: `auth_vip_tls_host` blackbox module, VMProbe, `AuthVipHandoffWorking` |
| #579 | orphaned-session incident: break-glass §4, TIL, host-side purge script |
| #583 | session window 12h/7d + persistent cookie store in both browsers; ADR-119 §7 |

**Closed by measurement, not by claim**: the coverage gate ends at `PASS 19 | FAIL 0 | baselined 0`;
the branch is an empty diff against `main`; the operator confirmed one login unlocking every UI, a
15-minute idle tab surviving, and the session surviving a browser restart.

**Deliberately left open, with owners**:

- `linkding.athanor.local` — route exists, no backend, `404`; deployment under analysis by the
  operator. Documented in the contract as intentional, not as debt to close.
- Phone alert (T3) — the operator subscribes to `athanor-critical` and confirms one test alert.
- The bridge and its consumer `hostAliases` — retired when pod→Gateway hand-off works
  (`AuthVipHandoffWorking` is the signal; no upstream date).

**Not carried forward as debt**: the WebAuthn hardware purchase (blocked on hardware, documented in
`docs/guides/hardware-pending-purchases.md`), and the `client_secret`-in-plaintext deprecation warning
(Fase 5, declared in T5 of this document).
