# Workload conformance plan — Audiobookshelf native OIDC (SSO ↔ Authelia)

- **Feature:** `odd/tasks/abs-oidc.md` (S1-S6, T1-T6)
- **Engine / pinned version:** Audiobookshelf `advplyr/audiobookshelf:2.38.0`,
  arch digest `sha256:9bea16b9d1808a117b8a0420182d63961a1792ca4bf07c75114e42106a17a495`
  (`apps/media/audiobookshelf/base/helm-release.yaml:50-51`); identity provider
  Authelia chart `0.11.22`, appVersion `4.39.24`
  (`apps/authelia/base/helm-release.yaml:12,27-28`)
- **Lane:** `live` — the rows below are post-merge, single-writer, agent
  read-only. No disposable lane can host them: the OIDC client secret lives on
  the host plane (OpenBao) and the settings live in ABS's own SQLite row on the
  RWO `longhorn-strict-local` claim, neither of which the k3d lane provisions.
- **Intake:** deployment-intent block absent — the evidence chain is
  `odd/tasks/abs-oidc.md` L1-L5 plus `apps/media/audiobookshelf/base/README.md`; the
  request is a login-surface change, so there is no acquisition/library contract
  to intake (S6 NO-GOALS keeps media untouched).
- **Phase:** `post-exec full` — 2026-11-18. Executed rows carry their date; rows
  blocked on a human click are `human-attest` and say what the human does.

> **What was measured before this file and what was not.** The API verdict (T1),
> the endpoint paths, the PKCE behaviour and the settings field names were read
> from the **pinned tag's source**, not from a blog post, and the issuer document
> was fetched live from the workstation. No row below has been executed against
> the cluster at PR time: the reachability slice must be live before W6-W10 can
> run, so they are declared `not-run` here and their results land in the feature
> doc's `## Log` (and the verdict table of a follow-up docs slice) the moment the
> lane executes. A green on this plan is never inferred from PR CI.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `raw.githubusercontent.com/advplyr/audiobookshelf/v2.38.0/server/auth/OidcAuthStrategy.js` | L1 | 2026-11-18 | PKCE is hand-rolled: the **web** branch generates its own verifier and sends `code_challenge_method=S256`; the mobile branch requires a caller-supplied `code_challenge` and rejects any method but S256. Decided that Authelia can require S256 for this client at zero cost (S2), and that the mobile hop is a second redirect URI, not a second client |
| F2 | `raw.githubusercontent.com/advplyr/audiobookshelf/v2.38.0/server/objects/settings/ServerSettings.js` | L1 | 2026-11-18 | The exact field names the apply task must write (`authOpenIDIssuerURL`, `…AuthorizationURL`, `…TokenURL`, `…UserInfoURL`, `…JwksURL`, `…LogoutURL`, `…ClientID`, `…ClientSecret`, `…TokenSigningAlgorithm`, `…ButtonText`, `…AutoLaunch`, `…AutoRegister`, `…MatchExistingBy`, `…MobileRedirectURIs[]`, `authActiveAuthMethods`) and that `construct()` silently drops `openid` when the set is incomplete |
| F3 | `raw.githubusercontent.com/advplyr/audiobookshelf/v2.38.0/server/controllers/MiscController.js` + `server/routers/ApiRouter.js` | L1 | 2026-11-18 | `PATCH /api/auth-settings` is admin-only and merges a **subset** field by field, then toggles the strategy (`useAuthStrategy`/`unuseAuthStrategy`) live; `PATCH /api/settings` is whitelisted to `PATCHABLE_SETTINGS_KEYS` and cannot carry auth keys since v2.36.1; `GET /api/auth-settings` **returns the client secret** (its body is material, never printed) |
| F4 | `github.com/audiobookshelf/audiobookshelf-web` `content/guides/11.oidc_authentication.md` (rendered: `audiobookshelf.org/guides/oidc_authentication`) | L1 | 2026-11-18 | The two registered redirect URIs (`/auth/openid/callback`, `/auth/openid/mobile-redirect`), the `audiobookshelf://oauth` mobile target, and the documented escape hatch `https://abs/login/?autoLaunch=0` |
| F5 | Release notes `v2.6.0`, `v2.7.0`, `v2.36.1` (`github.com/advplyr/audiobookshelf/releases`) | L2 | 2026-11-18 | OIDC landed in 2.6.0, the mobile redirect in 2.7.0, and 2.36.1 moved auth settings off `PATCH /api/settings` — the deployed 2.38.0 is above all three, so the API path is the supported one |
| F6 | `https://auth.athanor.local/.well-known/openid-configuration` (fetched from the workstation, 2026-11-18) | L2 | 2026-11-18 | The live contract the ABS settings must match byte for byte: `issuer=https://auth.athanor.local`, `jwks_uri=/jwks.json`, `authorization=/api/oidc/authorization`, `token=/api/oidc/token`, `client_secret_basic` supported |
| F7 | Authelia provider reference @ 4.39 (`authelia.com/configuration/identity-providers/openid-connect/…`) | L1 | 2026-11-18 | `enforce_pkce: public_clients_only` binds only public clients; per-client `require_pkce`/`pkce_challenge_method` exist at this version, which is why the client can demand S256 without touching the global |
| F8 | `apps/media/audiobookshelf/base/{helm-release.yaml,networking/cnp.yaml,README.md}` + `apps/authelia/base/networking/in-cluster-issuer/` + `contracts/contract.yaml` | L2 | 2026-11-18 | The envelope this plan asserts against, as it stands after the reachability slice: `/ping` probes, exactly **one** egress lane (the issuer proxy on 8443 - before that slice egress was intentionally absent and there was no `hostAliases`), `hostAliases` to the pinned ClusterIP, the internal CA mounted with `NODE_EXTRA_CA_CERTS`, a `/config` PVC holding `absdatabase.sqlite`, and the pinned-IP issuer endpoint (`10.43.250.10:8443`) that is the only in-cluster name for `auth.athanor.local` |
| F9 | Upstream `test/server/auth/OidcAuthStrategy.test.js` (tag v2.38.0) | L1 | 2026-11-18 | Upstream asserts `isValidWebCallbackUrl` and the auth-session shape, but nothing about `/api/auth-settings` persistence — so a red W3 is ours to diagnose, not theirs to catch |
| F10 | `docs/conventions/workload-conformance-standard.md` §3-§6 + `scripts/check-workload-plan.sh` | L2 | 2026-11-18 | The required columns, the closed sets (`present`/`absent`, class, lane) and the rule that an unexecuted row is `not-run`, never an inferred pass |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint | present | F8 — the chart probes `/ping`; F1-adjacent source: `server/Server.js` registers `/ping` → `{"success":true}` and `/healthcheck` → 200 before the auth mount |
| authenticated status/version endpoint | present | F3 — `POST /api/authorize` (Bearer JWT or `?token=`) returns the login payload including `version`; it is what the progress poller already calls |
| self-hosted API schema or docs surface | present | F3 — the admin API is documented at `api.audiobookshelf.org`; the running server exposes **no** OpenAPI route (that specific surface is absent, the docs surface is present, and the assertions below use the docs one) |
| structured logs + settable level | present | F3 — daily log file is JSON (`DailyLog.appendLogLine(JSON.stringify(...))`), stdout is plaintext, and `PATCH /api/settings` with `logLevel` calls `Logger.setLogLevel` live |
| data model reachable over the API | present | F3 — `GET /api/users` and `PATCH /api/users/:id` with the admin guard, which is how W4 proves the settings carry the right auth posture without reading the secret |
| observable scan/reload trigger | present | F3 — `POST /api/libraries/:id/scan` answers 200 then scans; **completion** is not proven by the response, so no assertion here depends on it |
| upstream test suite asserting the same thing | present | F9 — the OIDC strategy has upstream tests (callback validation, session shape); the auth-settings write path does not |

## 3. Decoupling check

- **Fix locus of every assertion below:** application configuration and data
  (ABS's `settings` row, Authelia's client set) plus the two network lanes that
  only exist to reach the issuer. None of them is a chart/cluster-envelope
  claim.
- **Envelope probes this plan is not repeating:** `P1`/`P2` (scrape inventory)
  hold nothing here — ABS exposes no `/metrics` and this feature adds no scrape;
  `P5` (storage) proves the `/config` claim binds, while `W3` proves the app
  *reads back* what was written to it; `P7` proves the payload projects, while
  `W2` proves Authelia boots with the file that projection produces.
- **Confirmed:** no assertion appears in `P1`-`P7`, and `P1`-`P7` contain nothing
  this plan claims to prove. `W11` is the one row that touches a CNP, and it
  asserts *application behaviour* (the pod still has no world egress), not the
  policy text.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Does the issuer publish the exact document the ABS settings encode? | `curl -sS https://auth.athanor.local/.well-known/openid-configuration \| jq -r '[.issuer,.jwks_uri,.authorization_endpoint,.token_endpoint] \| @tsv'` | one line: `https://auth.athanor.local` + `/jwks.json` + `/api/oidc/authorization` + `/api/oidc/token`, all on that host | api-read | live | F6 | that ABS uses those values — W3 does |
| W2 | Is the `audiobookshelf` client registered with three redirect URIs and required S256? | `kubectl -n authelia get configmap authelia -o jsonpath='{.data.configuration\.yml}' \| yq '.identity_providers.oidc.clients[] \| select(.client_id=="audiobookshelf") \| {require_pkce, pkce_challenge_method, redirect_uris}'` | `require_pkce: true`, `pkce_challenge_method: S256`, `redirect_uris` = the callback, the mobile-redirect and `audiobookshelf://oauth` | api-read | live | F7,F8 | that the client secret matches ABS — W3 does, and neither prints it |
| W3 | Do ABS's stored settings equal the declared spec, and is the run idempotent? | `ABS_TOKEN=… mise run audiobookshelf:oidc-settings -- --check` | `0 field(s) to write, N field(s) match` and exit 0; the `--check` mode opens no write and prints no secret value | api-read | live | F2,F3,F8 | that the browser flow completes — W5/W8 |
| W4 | Does ABS advertise SSO and keep local login (break-glass) enabled? | `curl -sS -H "Authorization: Bearer $ABS_TOKEN" https://audiobookshelf.athanor.local/api/auth-settings \| jq -c '{authActiveAuthMethods, authOpenIDButtonText, authOpenIDAutoLaunch, authOpenIDAutoRegister, authOpenIDMatchExistingBy, authOpenIDTokenSigningAlgorithm}'` | `["local","openid"]`, button text `Login with Authelia`, `false`, `false`, `username`, `RS256` | api-read | live | F2,F3 | that a user actually authenticates — W5/W8; the projection above deliberately omits every secret field |
| W5 | Does the first leg leave ABS for Authelia with a PKCE challenge? | `curl -sS -o /dev/null -D - --resolve audiobookshelf.athanor.local:443:192.168.100.241 "https://audiobookshelf.athanor.local/auth/openid?callback=https%3A%2F%2Faudiobookshelf.athanor.local%2Flogin%2F" \| rg -i '^(HTTP/\|location:)'` | `302` and a `location` at `https://auth.athanor.local/api/oidc/authorization?` containing `client_id=audiobookshelf`, `code_challenge_method=S256` and `redirect_uri=https%3A%2F%2Faudiobookshelf.athanor.local%2Fauth%2Fopenid%2Fcallback` | api-read | live | F1,F4,F6 | that the IdP accepts it and the exchange succeeds — W6/W8. A plain `GET /auth/openid` is not this row: without `callback` it answers 400 `No callback parameter` by design, and a `redirect_uri` query parameter instead sends ABS down the MOBILE branch (its whitelist rejects an https URL) |
| W6 | Can the ABS pod itself reach the issuer's JWKS (the leg that fails first)? | `kubectl -n media exec deploy/audiobookshelf -c audiobookshelf -- node -e "require('https').get('https://auth.athanor.local/jwks.json',r=>{let d='';r.on('data',c=>d+=c);r.on('end',()=>console.log(r.statusCode,JSON.parse(d).keys.length))}).on('error',e=>console.log('ERR',e.code\|\|e.message))"` | `200 1` | api-read | live | F1,F6,F8 | that the browser leg works — it is a different client, W8 proves the round trip |
| W7 | Do existing Bearer-token clients (mobile app, progress poller) still authenticate? | `curl -sS -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $ABS_TOKEN" https://audiobookshelf.athanor.local/api/authorize` | `200` | api-read | live | F3,F8 | that the poller's schedule fires — `mise run abs:…`/cron owns that; this row proves the credential path it uses |
| W8 | Does the full SSO round trip end in a session? | human: open `https://audiobookshelf.athanor.local`, click `Login with Authelia`, authenticate at the portal | lands back on ABS authenticated, username matched to the existing native user (no duplicate account) | human-attest | live | F1,F4,F6 | nothing agent-side: a browser session cannot be fabricated, and a fake attestation here would be the defect |
| W9 | Does native admin login still work (break-glass, S4)? | `printf '%s' "{\"username\":\"admin\",\"password\":\"$ABS_ADMIN_PASSWORD\"}" \| curl -sS -o /dev/null -w '%{http_code}\n' -X POST --data-binary @- -H 'Content-Type: application/json' https://audiobookshelf.athanor.local/login` | `200` (password from the host plane, never argv, never printed) | human-attest | live | F4,F8 | that the UI renders it — the same handler serves it; recorded by the human in the log |
| W10 | Does the mobile app still log in, via the registered mobile hop? | human: sign in in the ABS app (≥ 0.9.70-beta, per F5) against `https://audiobookshelf.athanor.local` | app reaches the library list; an IdP redirect carries `redirect_uri=…/auth/openid/mobile-redirect` and `code_challenge_method=S256` | human-attest | live | F1,F4,F5 | anything about an app build the human does not hold |
| W11 | Did the new egress lane widen the pod's reach beyond the issuer? | `kubectl -n media exec deploy/audiobookshelf -c audiobookshelf -- node -e "require('https').get('https://1.1.1.1/',r=>console.log('REACHED',r.statusCode)).on('error',e=>console.log('blocked',e.code\|\|e.message)).setTimeout(5000,function(){console.log('timeout');this.destroy()})"` | `timeout` or a DNS/dial error — never `REACHED` | api-read | live | F8 | that no *other* destination is reachable: one negative probe refutes "egress opened to the world", not every CIDR |

## 5. Out of scope — what this plan deliberately does not assert

- **The media library.** S6 NO-GOALS: no library, scan or playback assertion
  beyond `W6`'s read of a settings-era pod.
- **Envelope shape** (PVC binding, Service, HTTPRoute resolution, CNP text):
  `conformance` P1-P7 and `scripts/check-testing-contract.sh` own those.
- **Authelia's own engine** (portal login, session policy, JWKS rotation): the
  `sso-authelia` / `authelia-rollout` lanes own those assertions.
- **`authOpenIDAutoLaunch` behaviour.** The declared spec is `false` (S3), so the
  `?autoLaunch=0` escape hatch has no assertion here — flipping it would be a new
  decision, not a test.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 9 passed / 0 failed / 2 not-run (2026-11-19: W1-W7, W9, W11 passed; W8/W10 wait on the operator) |
| Unverifiable surfaces | none — every census row is answered |
| Blocked assertions | W5-W11 need the reachability slice live (post-merge); W8-W10 need the human's clicks |
| Envelope verdict (not this plan's) | `scripts/check-testing-contract.sh` → `INCOMPLETE` without `CONFORMANCE_CLUSTER=live` (measured 2026-11-18: P1/P2 PASS, P3-P7 SKIP, 0 FAIL) |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` = **not a pass**; the PR body says so instead of claiming green |

## 7. Results log (live, post-merge of #690, 2026-11-19)

| W# | Result | Observed |
|---|---|---|
| W1 | passed | issuer document at the internal VIP: `https://auth.athanor.local` + `/jwks.json` + `/api/oidc/authorization` + `/api/oidc/token`, all on that host. Workstation note: `auth.athanor.local` did **not** resolve from this laptop during the check while `grafana.` and `audiobookshelf.` did, so the row ran with `--resolve auth.athanor.local:443:192.168.100.241`; the resolver gap is an infrastructure observation, not this feature's |
| W2 | passed | the **live working config** (ConfigMap `authelia-authelia`, image `4.39.24`) carries `client_id: audiobookshelf`, `public: false`, `require_pkce: true`, `pkce_challenge_method: S256`, and exactly the three redirect URIs; Authelia booted 1/1 with 0 restarts after the change and its log names `client 'audiobookshelf'`. By effect at the authorization endpoint: a request with a registered redirect + PKCE S256 is accepted (302 to the portal flow), an unknown client returns `invalid_client`, an unregistered redirect returns `invalid_request … does not match any pre-registered redirect_uris`. Note: `require_pkce` is NOT enforced at the authorization request (a request without `code_challenge`, and one with `method=plain`, both reach the portal flow), so enforcement sits later in the flow; the passing evidence above is the config plus the accepted/rejected control pair, not a PKCE rejection |
| W6 | passed | from inside the pod: `https://auth.athanor.local/jwks.json` → `200 1`, and the discovery document → `200` with `issuer=https://auth.athanor.local`. This is the leg that used to hang: `hostAliases` → `10.43.250.10`, internal CA via `NODE_EXTRA_CA_CERTS`, one identity-scoped egress lane |
| W11 | passed | from inside the pod: `https://1.1.1.1/` → `EHOSTUNREACH`. The new egress lane did not open the world |
| W3 | passed | before the fix below: `--check` reported drift, the two-phase apply landed (`10 updated / 5 unchanged`), and the re-run reported `in sync: 16 of 16`. After the subfolder fix was applied by force: `0 updated / 16 unchanged`, no PATCH sent. `--check` cannot see the runtime value (it reads the settings object), which is exactly why W5 exists |
| W4 | passed | `authActiveAuthMethods: ["local","openid"]`, button `Login with Authelia`, autoLaunch `false`, autoRegister `false`, matchExistingBy `username`, algorithm `RS256`, issuer `https://auth.athanor.local`, mobile URIs `["audiobookshelf://oauth"]`. Also `GET /api/users` with the admin token → 200 (census row 5 exercised) |
| W7 | passed | `POST /api/authorize` with the admin Bearer → `200`; the same call without a token → `401`. The Bearer path mobile/API/poller depend on is intact (S5) |
| W9 | passed | `POST /login` with the native admin credentials from the host plane → `200` with an access token: the break-glass path still authenticates while OIDC is enabled |
| W5 | passed | after the `ROUTER_BASE_PATH` fix (see §8): `GET /auth/openid?callback=…/login/` → `302` to `https://auth.athanor.local/api/oidc/authorization` with `client_id=audiobookshelf`, `code_challenge`, `code_challenge_method=S256` and `redirect_uri=…/auth/openid/callback` (the registered one). The mobile branch (`redirect_uri=audiobookshelf://oauth` + caller challenge) → `302` with `redirect_uri=…/auth/openid/mobile-redirect`, and a foreign `redirect_uri` is refused |
| W8, W10 | not-run | operator's browser and phone |

Also verified live: `Namespace/media` carries `trust.athanor.io/root-ca: true`, the CA Secret `athanor-homelab-root-ca-bundle` exists there with key `ca.crt`, the pod mounts it read-only, the ABS Deployment carries the `hostAliases` entry and `NODE_EXTRA_CA_CERTS`, and the CNP egress stanza is the single issuer lane. Both workloads restarted (`strategy: Recreate`) and came back `1/1` with 0 restarts.

## 8. Two defects this plan's rows caught, and their fixes

Both were found by executing the rows, not by reading the manifests. Neither is
visible in a `kustomize build`, a `helm template` or a passing offline test.

**D1 — the image's default base path breaks the browser leg.** The entrypoint
sets `ROUTER_BASE_PATH = process.env.ROUTER_BASE_PATH ?? '/audiobookshelf'`
(`/app/index.js:50`), and `OidcAuthStrategy.isValidWebCallbackUrl` rejects any
web callback whose pathname does not begin with the base path. The SPA's own
callback is `/login/`, so the browser login answered `400 Invalid callback URL -
must be same-origin`, while the mobile flow (which never validates a callback)
worked. Measured both ways before touching anything:
`callback=…/audiobookshelf/login` → `302` to Authelia, `callback=…/login` → `400`.
Fix: `ROUTER_BASE_PATH=/` in the HelmRelease env (`/` normalises to the empty
base path). Row that catches a regression: **W5**.

**D2 — an absent subfolder setting renders `/undefined/`.** ABS interpolates
`${authOpenIDSubfolderForRedirectURLs}/auth/openid/{callback,mobile-redirect}`
into the redirect_uri it sends to the IdP, so an absent value produces
`https://audiobookshelf.athanor.local/undefined/auth/openid/mobile-redirect` —
a URI no client has registered. Two fixes: the setting is now declared as `""`
in the spec (pinned, with the reason inline), and the applier compares it
without the null→empty normalisation it applies to the other keys, because for
this key "absent" and `""` are different states. A regression case in
`tests/scripts/test-audiobookshelf-oidc-settings.sh` pins it: with the key
deleted from the server body, `--check` must report `drift` and exit 3.
Note the ordering trap: the `v2.17.4` migration writes `""` only when OIDC is
enabled **at boot**, and this feature enabled it at runtime, so the stored value
stayed absent until it was patched explicitly. Rows that catch a regression:
**W3** (the compare) and **W5** (the redirect_uri).
