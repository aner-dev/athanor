---
name: native-oidc-consumer
description: "Trigger: native OIDC consumer, Authelia SSO, sign in with Authelia, OIDC redirect, proxy bypass, CNP consumer. Validate end-to-end SSO rollout."
license: Apache-2.0
metadata:
  author: "aner"
  version: "0.1.0"
  status: experimental
  tags: "oidc,sso,authelia,proxy,cnp"
  adr: "119"
---

# Native OIDC Consumer

## Activation Contract

Apply when adding or debugging an app that creates its own session through Authelia OIDC. Covers rollout and incident work; does not replace app-specific authoring skills.

## Hard Rules

- Load the references first. Never infer this flow from a discovery `200`.
- One identity check: if the app owns the session, remove the edge `ExternalAuth` filter.
- If the pod sets `HTTP_PROXY`/`HTTPS_PROXY`, add `NO_PROXY`/`no_proxy` for the issuer FQDN and the pinned in-cluster bridge IP.
- CNP policy matches after DNAT: allow the bridge container port `8443`, not Service `443`; add the consumer explicitly to the destination CNP.
- First-boot admin flags do not rotate an existing user. Use the app's supported CLI/API reset and prove it through the app API. Never print secret material.
- Keep local auth as break-glass unless an ADR explicitly removes it.

## Decision Gates

| Observed | Action |
|---|---|
| Edge authz + app OIDC both configured | Remove the edge filter; keep one identity decision. |
| Pod has feed/proxy env | Bypass issuer FQDN and bridge IP; preserve other proxy lanes. |
| CNP lane names `443` | Change to post-DNAT `8443`. |
| Destination CNP omits consumer | Add namespace/identity lane before testing. |
| Admin payload changed but login fails | Reset existing user through supported CLI/API; check local username. |
| Only discovery/JWKS probed | Not done: follow the app redirect into the portal. |

## Execution Steps

1. Read the TIL and both conventions in References; inspect route, env, CNPs and admin bootstrap.
2. Verify session ownership, client binding, redirect URI, scopes and break-glass.
3. Verify proxy bypass and both CNP halves; prove from inside the consuming pod.
4. Verify admin/bootstrap semantics; reset through supported tooling if needed; digest-compare only.
5. Call `GET <app>/oauth2/oidc/redirect` (or the app's equivalent), follow the 302 into Authelia, and confirm the authenticated session.
6. Return per-check evidence with commands and outcomes; mark any browser-only step as human-owned.

## Output Contract

Return a table with `Check | Verdict | Evidence`; include proxy, CNP, bootstrap, real-redirect and break-glass rows. Report secret operations by property name and digest only. Never claim success from discovery alone.

## References

- [Miniflux OIDC TIL](../../../docs/til/2026-11-23-miniflux-oidc-proxy-and-cnp-dnat.md)
- [OIDC/Authelia convention](../../../docs/conventions/oidc-authelia.md)
- [In-cluster client endpoints](../../../docs/conventions/in-cluster-client-endpoints.md)
- [ADR-119](../../../docs/adr/119-identity-plane-authelia-hybrid-sso.md)
