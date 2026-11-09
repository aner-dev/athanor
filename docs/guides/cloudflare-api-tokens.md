# Cloudflare API tokens — least-privilege map (homelab GitOps)

Source of truth for every Cloudflare API token this repo needs. Rule: one
single-purpose token per consumer, zone-scoped, no templates except where
noted. Dashboard wording is `Category | Item | Level` (`Edit` = API `Write`).

References: <https://developers.cloudflare.com/fundamentals/api/reference/permissions/>,
<https://developers.cloudflare.com/fundamentals/api/reference/template/>.
Researched 2026-10-27 (scout `mvqrl28t`); re-verify against those pages before
minting a token with wider scope.

## Recipes

| Consumer | Permissions (dashboard labels) | Template? | Resources |
|---|---|---|---|
| cert-manager DNS-01 | `Zone \| DNS \| Edit` + `Zone \| Zone \| Read` | Custom (or `Edit Zone DNS` + add `Zone Read`) | Zone: `Include \| Specific zone \| athanor.fyi` |
| ExternalDNS | `Zone \| DNS \| Edit` + `Zone \| Zone \| Read` (same pair) | Custom (or `Edit Zone DNS` + add `Zone Read`) | Zone: `Include \| Specific zone` (prefer over `All zones`) |
| Tunnel create/config/run-token fetch | `Account \| Cloudflare Tunnel \| Edit` (+ `Zone \| DNS \| Edit` for public hostnames) | **Custom required** (no tunnel template) | Account: `Include \| <account>`; Zone: specific zone for hostnames |
| Email Routing rules | `Zone \| Email Routing Rules \| Edit` (`Read` for read-only) | **Custom required** | Zone: specific zone (`DNS Edit` does NOT cover rules) |
| Zone SSL/TLS settings | Read: `Zone \| SSL and Certificates \| Read`; Write: `... \| Edit` (some endpoints also accept `Zone \| Zone Settings \| Edit`) | **Custom required** | Zone: specific zone |
| Origin CA issue/revoke/list | `Zone \| SSL and Certificates \| Edit` | **Custom required** | Zone: specific zone (`?zone_id=` filter) |

Gotchas (measured or documented):

- `DNS Edit` WITHOUT `Zone Read` fails zone resolution (`Actor requires
  permission ... zone.list`). Always grant the pair.
- Tunnel run-token fetch (`GET .../cfd_tunnel/{id}/token`) requires **Write**
  (`Tunnel`/`One Connectors`/`cloudflared` Write). Read-only tokens fail.
- `Zone Settings Edit` covers generic zone flags (e.g. `ssl` mode) but NOT
  Universal-SSL/cert endpoints — those need `SSL and Certificates`.
- Dashboard human Origin CA creation additionally needs account API Access
  role; token-only API calls work with the perm above.
- Spanish UI equivalents: `Zona | DNS | Editar`, `Zona | Zona | Leer`,
  `Cuenta | Cloudflare Tunnel | Editar`.

## Never grant for these use-cases

- `Zone | Zone | Edit` (zone management write) — `Zone Read` suffices.
- `Zone | DNS | Read` as substitute for Edit — read-only can't write TXT.
- `Account | Cloudflare Tunnel | Read` for token fetch — demands Write.
- `Workers/R2/KV/AI Gateway` (via Workers template), `User | API Tokens Write`,
  `Read All Resources`, Global API Key (`X-Auth-Key`) — wildcard/minting powers.
- `Cache Purge`, `Page Rules Edit`, `Firewall/WAF Edit`, `Billing/Notifications`
  (often bundled via e.g. WordPress template — unnecessary here).

## Current tokens (names only — values live in Vault, never in git)

| Vault record | Purpose | Scope |
|---|---|---|
| `secret/k8s/cloudflared/tunnel-token` | cloudflared run-token (dashboard-issued) | Tunnel `portfolio-site` |
| `secret/k8s/cloudflare/origin-cert` | Origin cert+key (dashboard-issued, T11; superseded by LE-CF lane) | `*.athanor.fyi` |
| `secret/k8s/cloudflare/api-token` | cert-manager + future tofu/ESO automation | DNS Edit + Zone Read on `athanor.fyi` |

## Mint/rotate without the dashboard (API + `cf` CLI)

Tokens are fully API-managed (`/user/tokens`: list/get/create/update/delete/roll,
`GET .../verify`; account mirror under `/accounts/{id}/tokens`), and the
official `cf` CLI (beta, pin exact in `mise.toml`, auth via
`CLOUDFLARE_API_TOKEN` env, `--dry-run` before any write) covers
`cf user|accounts tokens list|get|create|update|delete|roll|verify` and
`cf dns records *`. `wrangler` has no dns/zones/tokens surface (and is on its
way out); `flarectl` is dead — do not pin either. Researched 2026-11-09,
not executed live: re-verify subcommands against the pinned beta.

Tension with this doc: minting needs `User | API Tokens Write`, which the
*Never grant* list above forbids as wildcard power. Coherent exits: a
short-TTL, IP-filtered, human-gated minting token revoked after the
operation — or keep long-lived tokens manual and automate only `roll`.

Agent-to-agent: no. The dashboard copilot is not API/CLI-exposed; the Agents
SDK hosts *your own* agents (not Cloudflare's); the Cloudflare MCP server
with a bearer token is real but overkill here — tofu already owns the 4
CNAMEs and the tunnel needs no DNS agent (outbound-only).
