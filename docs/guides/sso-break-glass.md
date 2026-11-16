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
