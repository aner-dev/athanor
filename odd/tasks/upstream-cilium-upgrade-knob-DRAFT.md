<!-- DO NOT PUBLISH without explicit human confirm of repo+title+body (house gh-issues gate) AND the author's first-person AI-policy affirmation (Cilium forbids AI-written content; see Engram). Credential was unavailable at draft time (OpenBao down). Status: DRAFT ONLY, supersedes /tmp copy (tmpfs). -->

## Summary

HTTP requests carrying a non-`websocket` `Upgrade` header never reach the
backend when routed through the Cilium Gateway API. The generated Envoy
`HttpConnectionManager` config hardcodes `upgradeConfigs: [{upgradeType:
websocket}]` with no supported knob to add further upgrade types, so a
perfectly valid HTTP/1.1 upgrade (here: Tailscale's TS2021 control-plane
handshake, `POST /machine/register` with `Upgrade:
tailscale-control-protocol`) is answered `403` by Envoy with zero backend
contact. Headscale's own reverse-proxy documentation documents the
Envoy-side fix for this exact protocol, but Cilium exposes no way to apply
it on a Gateway route.

## Environment

- Cilium `v1.20.3` (image `quay.io/cilium/cilium:v1.20.3`), cilium-envoy
  `v1.38.6`, Gateway API implementation (external + internal Gateways,
  HTTPRoutes, TLS termination at Envoy)
- Kubernetes `v1.34.5+k3s1` (k3s), single node, kernel `7.1.9-artix1-2`,
  MetalLB L2 VIPs as Gateway addresses
- Backend: headscale `v0.29.4` (statefulset), Service port 8080, HTTPRoute
  prefix `/`, backend CNP allows `fromEntities: [ingress]`
- Live proof of emitted config (`kubectl get ciliumenvoyconfigs -A -o
  yaml`): both `listener-insecure` and `listener-secure` contain exactly
  `upgradeConfigs: [{upgradeType: websocket}]`, nothing else

## Reproduction

1. Deploy any backend that requires a custom HTTP upgrade (reproduced with
   headscale TS2021; Tailscale clients 1.104.x set ALPN to empty on
   purpose, so the handshake is plain HTTP/1.1 + `Upgrade:
   tailscale-control-protocol`).
2. Expose it through a Cilium Gateway + HTTPRoute (HTTPS, cert valid).
3. From a LAN client (note: the cluster node itself cannot reach Gateway
   L7 VIP listeners, so repro must come from another LAN host):
   `curl -v --no-alpn -X POST https://<gateway-host>/machine/register`
   (or run the real client: `tailscale up
   --login-server=https://<gateway-host>`).
4. Observe `HTTP 403`, empty Envoy access log for the request, zero log
   lines on the backend.

Control experiments (same client, same URL, same bytes):

- Same request **with** ALPN (`curl` default, `h2,http/1.1`) is
  forwarded and logged normally.
- Same request over plain HTTP direct to the pod (port-forward / LB
  plaintext Service bypassing the Gateway) succeeds end to end, and the
  backend registers the node. The backend and its NetworkPolicy are
  therefore exonerated; the denier is the Gateway HCM config.

## Expected

Either the unknown `Upgrade` is passed through to the backend untouched
(Envoy default for unlisted upgrade types), or Cilium offers a supported
knob (annotation / CEC field / HTTPRoute extension) to declare additional
`upgradeTypes` per route — the same way `websocket` is covered today.

## Actual

`HTTP 403` generated pre-proxy with no access-log entry and no backend
contact, for any request whose TLS handshake carries no ALPN and whose
HTTP layer carries a non-websocket `Upgrade`. Response body was not
captured at the time; I can re-capture exact bytes/headers on request.
The existing `websocket` path (covered since #41729) works; only custom
upgrade types are affected.

## Additional Context

- Distinguished from #49297 (same cluster, also Gateway 403, but that one
  is Envoy evaluating EGRESS policy on the upstream hop as identity
  `reserved:ingress`; this one reproduces with backend policy wide open
  and fails before any upstream selection).
- Related: #41123 (websocket broken via Gateway API), #30116 (websocket
  annotation), #11672 (L7 policy vs websockets).
- Upstream prior art showing the proxy-side fix exists: headscale
  `docs/ref/integration/reverse-proxy.md` ("### Envoy — You need to add a
  new …" for `tailscale-control-protocol`); tailscale/tailscale#19856
  (client-side fallback request for stripped upgrades);
  juanfont/headscale#851 (same class on Istio); ricochet's Envoy Gateway
  `EnvoyPatchPolicy` fix (their PR #66) proving an Envoy-level patch
  resolves it where the Gateway implementation allows one.
- Happy to test any CEC/annotation knob on this live single-node cluster
  and report back, or split this into a feature request if maintainers
  prefer (the ask is then: support custom `upgradeConfigs` on Gateway
  routes).
