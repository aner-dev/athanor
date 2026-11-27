# SSO break-glass — getting back in when the identity plane is down

**Read this before you need it.** The identity plane (ADR-119) is fail-closed:
if Authelia is unreachable, every route carrying an `ExternalAuth` filter returns
`403`. That is correct behaviour, and it is also why recovery must not depend on
the thing that is broken.

There is **no gateway-scoped bypass**, and one must never be added: the external
gateway is internet-reachable, so a global switch is a global hole. Recovery is
route-scoped, in git, and reversible the same way.

## Decide which failure you have (30 seconds)

| Symptom | Likely cause | Go to |
|---------|--------------|-------|
| Every protected UI `403`s; `auth.athanor.local` does not respond | Authelia pod down, PVC unwritable, or Secret missing | §1 |
| One UI `403`s, others fine | that route's filter or its ReferenceGrant/CNP lane | §3 |
| Login page loads, credentials rejected | users file (ESO/OpenBao) stale or hash rotated | §2 |
| `auth.athanor.local` 404s / no route | route detached (namespace label, Gateway selector) | §3 |
| **One app answers `401 Credentials are incorrect or have expired` on `/`, while the same URL returns `200` to `curl`** | **orphaned session cookie in the browser** — the principal it names was deleted or renamed | §4 |
| **Audiobookshelf's login page loads and its own users still log in, but `Login with Authelia` fails** (`Failed to get token`, a certificate error, or the button is gone) | that app's OIDC settings row drifted, its client secret rotates out of sync, or the pod lost the in-cluster issuer route | §5 |

Fast check:

```
kubectl -n authelia get pods,pvc
kubectl -n authelia logs deploy/authelia --tail=50
kubectl -n authelia get externalsecret authelia-secrets authelia-config
kubectl -n authelia get helmrelease authelia -o jsonpath='{.status.conditions[?(@.type=="Ready")]}'
```

## 1. Authelia is down — restore access per route

Break-glass is **one filter removal on one route**, which restores that UI's own
login. The app's native credentials were never removed (spec S2):
per-app payloads stay in KeePassXC (`grafana UI credentials`, `forgejo`, …) and in
OpenBao.

```
# in the app's route file, delete ONLY the filters: block, then
git commit -S -s -m "fix(<app>): drop externalAuth filter — break-glass"
# push, then let Flux reconcile (or: flux reconcile kustomization apps --with-source)
```

Record the time from commit to working login — that number is the drill result
T5 asks for, and it is the only honest measure of this recovery path.

Restore the filter (revert the commit) once Authelia answers. Do **not** leave the
AUTHELIA Service scaled to zero and do **not** edit live objects: git is the only
writer, so a live `kubectl patch` would be reverted anyway and would leave the
cluster and the repo disagreeing.

## 2. Nobody can log in — fix the users file

The argon2id hash file lives in OpenBao (`k8s/authelia/authelia`,
property `users_database_yml`) and is projected by ESO into `authelia-config`.
There is no in-cluster user store to repair by hand.

```
# authorized root-token unlock, then
mise run bao:converge -- --rotate k8s/authelia/authelia.users_database_yml
kubectl -n authelia annotate deploy/authelia reloader.stakater.com/match=$(date +%s) --overwrite
```

Regenerate a hash with `authelia crypto hash generate argon2`. Never write a hash
or a password into this repository.

## 3. One route is broken

- **Filter present but anonymous**: check that the route's namespace appears in
  `apps/authelia/base/networking/reference-grant.yaml` (a missing grant can fail
  silently) and that the app's own CNP admits `fromEntities: [ingress]` on its
  port.
- **Filter attached to the wrong rule**: `filters` is per rule; a route with a
  redirect rule and a backend rule has two rules.
- **Host on the bypass list** (`bao`, `ntfy`, `registry`, the external plane):
  the request should pass unauthenticated by design
  (`docs/conventions/ui-authentication.md` §Never protect these).

## 4. One app rejects the browser but answers `200` to curl

Measured 2026-11-16: Forgejo answered `401 Credentials are incorrect or have expired` on `/` to the
operator's browser while the same URL returned `200` to a clean client, and a private window logged
in normally.

That signature is an **orphaned session**, not a broken route: the browser is presenting a cookie for
a principal that no longer exists (a deleted or renamed account), and the app's web-auth path answers
401 because a credential was presented and it resolves to nobody.

```bash
curl -sk -o /dev/null -w '%{http_code}\n' https://<app>.athanor.local/    # 200 ⇒ the app is fine
```

The fix is a client-side purge, and it is operational — the cookie is persistent by design, because
that persistence is what single sign-on is:

```bash
# close the browser first
~/sysadmin/scripts/sso-session-purge.sh athanor.local
```

**Whenever an identity-plane account is deleted or renamed, plan the purge with it.** The same class
applies to `db.sqlite3` restores: sessions that name vanished principals are cookies nobody cleans.

## 5. Audiobookshelf — SSO is broken, the app's own login is not

Audiobookshelf is an `oidc` host (`docs/conventions/identity-plane-coverage.md`):
the app has its own login screen and Authelia is one of the two buttons on it.
That gives this app a break-glass path with no route edit, no reconcile and no
clock — **the native account**, which stays enabled on purpose.

What break-glass means here: `authActiveAuthMethods` is `["local","openid"]`,
and the apply task never drops `local` (S4). The native `admin` account created
in the UI is the credential of last resort, and it is reachable without Authelia
because no `ExternalAuth` filter exists on this route — the app itself is the
login surface.

### Where each piece of state lives (names only)

| Piece | Home |
|-------|------|
| Native accounts **and** the OIDC settings row | ABS's own SQLite settings table, `/config` claim (`longhorn-strict-local`). Not a file to read by hand: reach it through the app |
| Desired OIDC state (the spec) | `apps/media/audiobookshelf/settings/oidc.settings.json`, applied by `mise run audiobookshelf:oidc-settings` |
| Authelia client | `apps/authelia/base/helm-release.yaml` → `clients[audiobookshelf]` (PKCE S256 required, three redirect URIs) |
| Client secret | OpenBao host plane `k8s/authelia/authelia`, key `oidc_client_audiobookshelf_secret`; read into one process as `ABS_OIDC_CLIENT_SECRET`, never in the repo and never in argv |
| Issuer route used by the pod | `hostAliases` + `NODE_EXTRA_CA_CERTS` in `apps/media/audiobookshelf/base/helm-release.yaml`, egress lane in `base/networking/cnp.yaml` |

### What each revert does — and does not do

| Action | Effect | What still works |
|--------|--------|------------------|
| Set `authActiveAuthMethods` to `["local"]` in the spec and re-apply with `mise run audiobookshelf:oidc-settings` | the `openid` strategy is dropped from the config at the next read; the SSO button and the mobile hop stop | native login; every existing `Bearer` token (mobile app, API, progress poller) — an OIDC setting was the only thing that changed |
| Revoke / rotate the client secret (re-converge the OpenBao key, let ESO re-project it, then re-apply the ABS settings so both sides carry the same value) | SSO logins fail at the token exchange (`invalid_client`); a one-sided rotation fails every SSO login until both sides agree | native login, unchanged |
| Revert the HelmRelease slice (drop `hostAliases`, the CA mount, the CNP egress lane) | the pod loses its route to the issuer, so the JWKS/token legs fail and the app falls back to native login | native login and all data: accounts, libraries and listening progress are in SQLite on `/config`, none of it inside an OIDC setting |

None of these deletes a user, a library or listening progress. That is the
reason this app's break-glass is a one-line settings change instead of the
filter-removal drill in §1.

### Drill — prove the native login survives a broken SSO

1. Break SSO on purpose, cheaply: apply the spec with
   `authActiveAuthMethods: ["local"]` (or stop the IdP with
   `kubectl -n authelia scale deploy/authelia --replicas=0`). Note the clock.
2. Confirm the host is still served and **not** gated:
   `curl -sk -o /dev/null -w '%{http_code}\n' https://audiobookshelf.athanor.local/`
   → `200`. A `302` to `auth.athanor.local` would mean someone put a filter on
   this route, which is the regression §5 exists to catch.
3. Log in natively with the `admin` account in the app's own form (credentials
   from the host plane; `printf '%s' "$BODY" | curl --data-binary @-`, never
   argv, never printed) → `200` and a session.
4. Restore: put `["local","openid"]` back in the spec, re-apply, then
   `mise run audiobookshelf:oidc-settings --check` → `0 field(s) to write` and
   exit `0`; scale the IdP back if you stopped it.
5. Healthy looks like: `/` answers `200`; the login screen shows both the
   username/password form and `Login with Authelia`;
   `curl -sS -H "Authorization: Bearer $ABS_TOKEN" …/api/auth-settings | jq -c '{authActiveAuthMethods}'`
   → `["local","openid"]`; and an API client still authenticates with its own
   token. Record both timings and anything that needed a live edit (there should
   be none — the settings are data, the route is git).

## Out-of-band access that does not involve the gateway

| Path | Use | Notes |
|------|-----|-------|
| `kubectl port-forward -n <ns> svc/<svc> <local>:<port>` | any UI, when the gateway path is suspect | needs cluster credentials; proves the app itself is fine |
| `auth.athanor.local` from the LAN | portal only | reaches the same VIP as every other internal host |
| `bao.athanor.local` | root of trust | deliberately **outside** the SSO perimeter — this is why recovery never depends on Authelia |
| Forgejo SSH `:2222` / `git` remotes | code access | L4 lane, never filtered |
| Tailnet | **not** a fallback today | zero nodes enrolled (recorded in the SSO ODD, L2) |

## Drill (T5) — what must be recorded

1. Pick one protected route. Note the clock.
2. `kubectl -n authelia scale deploy/authelia --replicas=0` (or delete the pod).
3. Confirm `403` on the protected route **and** that `bao.athanor.local` still
   answers (the exclusions hold).
4. Remove that route's filter, commit, push, reconcile. Note the clock.
5. Confirm the app's native login works.
6. Restore: `git revert` the break-glass commit, reconcile, confirm `302` again,
   scale back to 1.
7. Record both timings and any step that needed a live edit (there should be
   none) in `odd/tasks/sso-authelia.md`.

A drill that only measured "it 403s" measured the failure, not the recovery.
