# A deleted account leaves a cookie nobody cleans

**Date**: 2026-11-16
**Context**: Forgejo refused the operator's browser after the native OIDC rollout, while the same URL
answered normally everywhere else.

## What happened

`GET https://forgejo.athanor.local/` returned **401 `Credentials are incorrect or have expired`** to
the operator's browser (that string points at `codeberg.org/forgejo/forgejo#2809`, which is about git
credentials and sends you the wrong way). The same URL from a shell was `200`, and a private window
logged in fine.

The account named in the browser's session cookie had been **deleted minutes earlier** — it was the
stray account the first OIDC login had created. Gitea's web-auth path sees a credential, cannot
resolve it to a user, and answers 401 instead of showing the login page. Nothing was broken; the
cookie was orphaned.

## Why it feels like a server bug

- The message names "credentials", so the instinct is to look at passwords and at Forgejo's config.
- It only affects **one client**, which reads as "my browser is special" rather than "my browser is
  holding stale state".
- It started at the same moment as several server-side changes (identity rollout, `two_factor`, a
  WebAuthn posture), so the correlation points at the wrong cause. The tell that it is *not* server
  side: a clean client gets `200`, and the 401 is returned by the web-auth route, not by the app.

## The signature, in one line

```bash
curl -sk -o /dev/null -w '%{http_code}\n' https://<app>.athanor.local/   # 200 ⇒ server fine, client stale
```

401 in the browser **and** 200 from curl is an orphaned session. Both being 401 is a real auth
change. Both being 403 is the edge filter.

## The part that is not a browser bug

Cookies are persistent across restarts on purpose — in qutebrowser the `athanor.local` exception to
`content.cookies.accept: never`, in Zen `privacy.clearOnShutdown_v2.cookiesAndStorage = false`. That
persistence **is** single sign-on. So no setting prevents this class; the purge is a step that
belongs to the change that causes it.

Recorded as: `~/sysadmin/scripts/sso-session-purge.sh <domain>` (refuses while a managed browser is
open, backs the store up, rewrites only the matching cookies), plus a §4 in
`docs/guides/sso-break-glass.md`.

**Rule**: deleting or renaming an identity-plane account is a two-sided change — the server side, and
every client's stale session. The same applies to restoring `db.sqlite3`: sessions naming vanished
principals are cookies nobody cleans.
