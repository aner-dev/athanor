# Registry Troubleshooting (Forgejo registry)

Diagnose in this order. Every entry: symptom → cause → fix.

## 403 from `server: envoy` on any registry/API/UI URL

**Cause:** the gateway L7 blanket-block (upstream cilium-envoy issue, separate
track) — NOT your token, NOT your URL. **Fix:** none at this layer; use a
direct path (in-cluster Service DNS, `localhost:3000` forward) or wait for the
gateway fix. Do not rotate tokens for a 403.

## 401 / `unauthorized` / `authentication required`

**Cause:** bad, expired, or under-scoped token. **Fix:** verify the PAT has
`write:package` (push) / `read:package` (pull), belongs to a user with org
write membership, and is passed correctly (`--creds user:token`, env-sourced).

## Push to `localhost:3000` dies at `GET https://<real-host>/v2/token → 403`

**Cause:** Forgejo's registry challenge advertises the token URL from its
`ROOT_URL`, so the client leaves the healthy direct path for the broken
gateway hostname (verified 2026-10-12). **Fix:** the hosts-override + 443
tunnel ceremony (`references/push-pull.md` §gateway-down) so the advertised
URL resolves locally — or park until the gateway heals.

## `no such host` / NXDOMAIN on `forgejo.homelab.internal` or `forgejo.home.ar`

**Cause:** dead names from previous network generations baked into old
workflows/consumers. **Fix:** replace with `registry.athanor.local`
(canonical) — never reintroduce either name.

## Ghost failures after the gateway heals (everything 403s/redirects oddly)

**Cause:** stale `/etc/hosts` override from a past tunnel ceremony shadowing
real DNS. **Fix:** remove the override lines, flush resolver, re-verify with
`getent hosts registry.athanor.local` (must return the gateway IP, not
127.0.0.1).

## Login "works" but flux/ORAS get 401

**Cause:** `podman login` wrote to its default authfile, not
`~/.docker/config.json` which flux/ORAS read. **Fix:** re-login with
`--authfile ~/.docker/config.json` (or export `REGISTRY_AUTH_FILE`).

## Rate-limit / 429 from github-backed tool downloads during job setup

**Cause:** unauthenticated GitHub API exhaustion on shared egress — unrelated
to the registry. **Fix:** retry after the reset window; do not touch registry
credentials. (Baked CI images avoid downloads entirely when pins match.)
