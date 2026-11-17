# Gateway TCP Workaround — Reusable Component Standard

> **STATUS: TEMPORARY — REVERT WHEN UPSTREAM SHIPS THE FIX.**
> Upstream: `cilium/cilium#49297` (`kind/bug + sig/policy`, open).
> Live state and revert order: `odd/tasks/fix-gateway-403.md` (SSOT).
> Agent runtime contract: none live — the `.opencode/` skill that shipped with
> this standard was retired and never migrated into `.agents/skills/`; this
> document is the contract.

## When this applies

Any `*.athanor.local` through `internal-gateway/websecure` returns `403
Access denied` (`server: envoy`) while direct `port-forward` to the backend
returns `200`. Proven signature: `cilium monitor -t l7` shows `8->2 Denied`
(`reserved:ingress` → `reserved:world` on the Envoy upstream hop).

There is no agnostic fix that preserves centralized TLS termination on the
Gateway. `CNP world` widening, `CCNP egress to world`, and `TLS passthrough`
were all tried and all fail (evidence in the SSOT: F1-verdict, CEC-7-verdict).
The only proven path is bypassing Envoy with `protocol: TCP` + `TCPRoute`.

## Component shape (per app, ~3 min)

1. **Gateway listener** (centralized, one hunk per app) in
   `infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml`:

   ```yaml
   - name: <app>-tls
     protocol: TCP
     port: <port>
     allowedRoutes:
       namespaces:
         from: All
   ```

   Rules: `protocol: TCP` (never `TLS` + `Passthrough` — that still
   traverses Envoy); one dedicated port per app (no SNI routing on TCP);
   `from: All` matches the existing listeners.

2. **TCPRoute** (owned by the app) at
   `apps/<area>/<app>/base/networking/route-tcp-ui.yaml` (full working template:
   `apps/observability/ntfy/base/networking/route-tcp-ui.yaml`). Register it in
   that app's own `base/networking/` kustomization.

3. **Backend serves TLS itself.** The Gateway never sees the key (wildcard
   `Certificate` in the app namespace, `PROTOCOL=https` or equivalent).
   App-generated URLs must carry `:<port>` (`ROOT_URL` for Forgejo).

## Costs and limits

- One port per app from the node/LB range; clients must use
  `https://<app>.athanor.local:<port>`.
- The `:443` HTTPRoutes stay registered but broken-harmless until the
  upstream fix; they are NOT an instant fallback.
- The `:9443`-style `CCNP` Envoy-ingress lane becomes dead config once the
  lane goes TCP (nothing enters Envoy anymore) — drop it, do not keep it.

## Precedent

Forgejo F3 (`f31f3e44`, verified live 2026-10-17): `:9443` TCP lane answers
`200` node-local + LAN, registry `401`, zero SNI chains in the CEC.

## Revert trigger

Upstream closes #49297 AND portless `https://<app>.athanor.local/` probes
green with `fromEntities: [ingress]` alone. Then follow the SSOT revert
order (listener hunk + TCPRoute + app TLS-serving bits + `ROOT_URL`).
