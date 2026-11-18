---
name: identity-plane-audit
description: "Trigger: identity plane audit, authelia coverage, is this UI gated, new UI onboarding, OIDC client review, oauth/oidc audit, who can reach this host, policy column, two-factor surface. Audit and classify every internal hostname against ADR-119 and the coverage contract, by inventory, classification, attach proof, policy proof and OIDC client checks."
---

# Identity plane audit

Answer one question per hostname, with evidence: **who can reach it, and what proves it.**

The contract lives in `docs/conventions/identity-plane-coverage.md`; the decision in
`docs/adr/119-identity-plane-authelia-hybrid-sso.md`. This skill is the procedure; it never restates
the table.

## When this runs

- A new internal workload is being onboarded (before its route merges).
- Someone asks whether a UI is protected, or why a login is missing.
- An OIDC client is added or re-landed.
- A periodic sweep: "verifiquemos todo".

## Phase 0 — inventory (never from memory)

```bash
kubectl get httproute -A -o json | jq -r '.items[] | . as $r |
  [$r.spec.rules[] | ([.filters[]? | if .type=="ExternalAuth" then "AUTH" else .type end] | join("+")) as $f |
   "\($r.spec.hostnames[0])\t\(if $f=="" then "NO-AUTH" else $f end)"] | .[]' | sort -u
```

The filter is `ExternalAuth` — **not** forward-auth, and never `extensionRef`. If your extraction
prints a uniform column, the key is wrong: inspect one route raw before trusting the table.

## Phase 1 — classify: four questions, in order, first "yes" decides

1. **Does it serve machines only?** Bearer tokens, CLI, S3, docker credentials, no browser session.
   → `bypass` (machine endpoint).
2. **Is it public on purpose?** Static sites, the external `*.athanor.fyi` plane, an API another
   system calls. → `public`, and it needs an owner.
3. **Does it manage privileged state?** Volumes, snapshots, secrets, identity, network, backups.
   → `edge` + **`two-factor`**.
4. **None of the above?** → `edge` + `one-factor`, and the only thing left to prove is that Authelia
   is actually consulted.

Follow-ups that decide the awkward cases:

- **Does it speak OIDC natively?** → class `oidc`; the app keeps its login UI and the audit becomes
  the four checks in Phase 4.
- **Does it have its own password login?** → `app-login`, recorded as debt with what blocks the
  migration. Debt with no named blocker is a resting state.
- **Does it have L4 lanes the HTTP filter never sees?** SSH `:2222`, `ntfy-tls :9444`, TCP routes.
  Those need their own answer; `externalAuth` only covers HTTP.
- **Can it survive Authelia being down?** ADR-119 §6 accepts fail-closed for read-only surfaces. Ask
  again for `two-factor` ones: a lockout there has a bigger radius and must be stated.
- **Is the row stale?** A hostname in the table whose route is gone, or vice versa, is drift.

## Phase 2 — prove attach, by effect

```bash
curl -sk -o /dev/null -w '%{http_code} %{redirect_url}\n' https://<host>/
```

Accepted green for `edge`: **`302` to `https://auth.athanor.local`**. Everything else is a finding:
`200` means open, `5xx` means the route is broken (and a broken route is not a protected route).

## Phase 2b — attach mechanics, before blaming the network

A `500` from the gateway after attaching the filter is **not** a policy verdict. It is one of two
mechanical misses, and the route status tells them apart in one command:

```bash
kubectl -n <ns> get httproute <route> -o json \
  | jq -r '.status.parents[]?.conditions[]? | "\(.type)=\(.status) \(.reason)"'
```

| Status | Meaning | Fix |
|--------|---------|-----|
| `ResolvedRefs=False RefNotPermitted` | The `ExternalAuth.backendRef` crosses namespaces and no `ReferenceGrant` names this namespace | add the namespace to `allow-externalauth-routes` in `apps/authelia/base/networking/reference-grant.yaml` |
| `ResolvedRefs=True` and still `500` | The check is being dropped on the wire, usually egress in a restrictive namespace | add an egress lane to the IdP on `9091` in that namespace's CNP |
| `ResolvedRefs=True` and `302` | Correct. Authelia answered; the console asks for the second factor | nothing |

Corroborate with Authelia's own log: if it logs the authorization decision for the host, the filter
works and the request arrived. **No log line at all** means the request never left the namespace.

Also verify the ACL half independently — a `302` proves attach, not policy. Grep the rendered
`access_control` order for the host and confirm the explicit rule precedes the wildcard.

## Phase 3 — prove policy

Read `access_control` in `apps/authelia/base/helm-release.yaml`. Check, in order:

1. `default_policy` is `deny`.
2. The host is covered by the internal wildcard (`one-factor`) or by an explicit rule.
3. Every `two-factor` row has **its own** rule — the wildcard silently downgrades it.
4. Every `bypass`/`public` row has a rule or an ADR-119 §7 sentence with the reason.

## Phase 4 — the four checks, for every `oidc` client
Discovery 200 is not a login. All four, in order, and stop at the first failure:

| # | Check | How |
|---|-------|-----|
| a | discovery with the right issuer | `curl -sk https://auth.athanor.local/.well-known/openid-configuration \| jq -r .issuer` |
| b | the advertised `token_endpoint` **responds** | `curl -sk -o /dev/null -w '%{http_code}' -X POST <token_endpoint> -d 'grant_type=authorization_code&code=x&client_id=x'` → `400/401` with an OAuth body counts; timeout does not |
| c | provider registered + client ready | `forgejo admin auth list`, or the app's own auth source list; pod `1/1` |
| d | a real browser login ends in a session | the app's log: redirect out, callback back, no error |

Check (b) is the one everybody skips and the one that has taken a production UI down here three
times. A client pod reaching the issuer needs either a ClusterIP reachable issuer (the TLS bridge,
`authelia-in-cluster-issuer`) plus `hostAliases`, or a working pod→Gateway path — which does not
exist. See `docs/research/postmortem-2026-11-15-datapath-handoff.md`.

### When the token leg hangs instead of answering

A hang followed by a client-side timeout (`Failed to get token from provider`, `context deadline
exceeded`) is a dropped packet, not an application bug. Two identity lanes are owed and both are
often missing:

1. the **bridge's ingress** must name this client's pods (`fromEndpoints` with the client namespace);
2. the **client's egress** must allow the bridge, and the port is the **container** port (`8443`),
   not the Service port (`443`) — Cilium matches `toPorts` post-DNAT against the pod.

An existing egress rule for `authelia:9091` looks like it covers "the identity plane" and does not.
Measured twice; see `docs/til/2026-11-16-service-port-is-not-the-cnp-port.md`.

## Report format

One row per hostname, and a verdict word. No prose verdicts.

```
host | class | policy | attach (probe) | policy rule | verdict
longhorn.athanor.local | edge | two-factor | 200 → OPEN | n/a | FAIL (open + unclassified)
```

Then: the ordered fix list, each item naming the layer it fixes (attach, policy, classification,
client) so a review can tell them apart.

## Anti-patterns

- **`rg` as proof.** A filter in the repo proves intent; only the probe proves the control.
- **Discovery as proof.** It validates the path, not the login.
- **Assuming the wildcard protects.** `default_policy: deny` and `*.athanor.local: one_factor`
  execute only when a route calls `/api/authz/ext-authz/`.
- **Adding a row without the filter** (or the reverse). Both are the same defect class.
- **`two-factor` by inheritance.** It never inherits.
