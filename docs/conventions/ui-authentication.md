# UI Authentication — protecting a route with the identity plane

**Decision:** ADR-119 (Authelia as single identity plane, hybrid OIDC + edge
ext-authz). **This file owns the procedure.** It adds no new decision; if they
disagree, the ADR wins and this file is the defect.

## The one rule

A browser UI on `internal-gateway` is protected either by **OIDC** (the app speaks
it) or by an **`ExternalAuth` filter** (it does not). Both resolve against the same
`access_control` policy in `apps/authelia/base/helm-release.yaml`. There is no
third path — no per-app proxy, no sidecar, no second identity system.

Apps that keep their own login **keep it enabled**. The native login is the
fallback spec S2 requires: with the filter reverted, the app still works.

## Protect a route (three edits, one reviewable each)

1. **Filter** in the route rule that serves the UI. Template and every field's
   reason: `apps/authelia/README.md` §Protecting a route.
2. **ReferenceGrant**: add the route's namespace to
   `apps/authelia/base/networking/reference-grant.yaml`. `from` has no wildcards,
   so this line is where new trust is granted — treat it as the review point.
3. **Policy**: only if the app needs something other than the default
   `one_factor` on `*.athanor.local`. Policy is ordered, first-match-wins, so a
   new rule goes *above* the catch-all.

Nothing else. In particular: do **not** add per-app `auth` values that duplicate
what the edge already enforces, and do **not** disable the app's native login.

## Never protect these

Recorded here so a "just protect everything" sweep cannot break them:

| Surface | Why not |
|---------|---------|
| `bao.athanor.local` | Break-glass root of trust **and** the store that feeds Authelia's own secrets. Gating it makes recovery circular. |
| `ntfy.athanor.local`, TCP `ntfy-tls` `:9444` | Clients present bearer tokens from a phone or CLI; no cookie, no redirect. |
| `registry.athanor.local`, Forgejo git-over-HTTPS API | Machine clients. `ExternalAuth` is HTTP-only and no CI job completes an interactive login. |
| `forgejo` SSH `:2222` + any TCPRoute | L4. `ExternalAuth` does not exist below HTTP. |
| `athanor.fyi`, `*.athanor.fyi` | External plane: public static sites and the headscale API, and a second registrable domain cannot share the session cookie. |

`access_control` already carries the matching `bypass` rules, so a mistakenly
attached filter fails open **for these hosts only** — the exception is explicit
and auditable, not an accident of omission.

## Verification matrix (per protected route, on the `k3d-local-dev` lane first)

| Case | Expected |
|------|----------|
| No session, browser request | `302` to `https://auth.athanor.local/?rd=<encoded original url>` |
| Valid session | `200` from the **backend**, with `Remote-User` / `Remote-Groups` reaching it |
| Authelia pod deleted, request in flight | `403` — fail-closed is the only behaviour the CRD defines (no `failOpen` field exists) |
| Filter removed from the route, Flux reconciled | app's native login works again; no gateway change was needed |
| Filter attached to a host on the bypass list | request reaches the backend unauthenticated |

The matrix is the gate. Cilium's GEP-1494 support is recent and Authelia
documents Envoy Gateway, not Cilium, so "it should work" is not evidence — and the
`Cookie` header is **not** in the always-forwarded set, which is the single most
likely cause of a route that authenticates nobody.

## Two things that surprise people

- **`filters` is per rule, not per route.** A route with a redirect rule and a
  backend rule has two rules; protecting only one leaves the other open.
- **The session cookie domain is `athanor.local`** (no leading dot; RFC 6265
  §5.2.3 makes it cover every subdomain). One login covers the plane precisely
  because every protected host is a subdomain of it. A host outside that domain
  is a separate login and a separate decision.

## Related

- ADR-119 (decision, exclusions, rollout order), ADR-050/026 (exposure and
  gateway placement), ADR-061/081 (CNP lanes), ADR-088 (secret payloads).
- `apps/authelia/README.md` (the engine's operations and filter template),
  `docs/guides/sso-break-glass.md` (what to do when it is down),
  `docs/guides/gateway-backends-hierarchy.md` (which Service each host reaches).
