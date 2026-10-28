# tofu/cloudflare — adopt the UI-created control plane, no clicks to change anything

## Fill (dashboard/API, READ-ONLY lookups — change nothing)

1. `cloudflare_account_id`: dashboard URL or Manage Account > Account ID (32 hex).
2. `cloudflare_zone_id`: athanor.fyi overview page > Zone ID (32 hex).
3. `dns_record_id`: `GET /zones/{zone_id}/dns_records?name=portfolio.athanor.fyi`
   with the existing token (DNS Edit + Zone Read suffices for read).
4. Confirm `tunnel_name` matches dashboard (`portfolio-site` assumed; plan will tell).

## Token (dedicated, least privilege — no widening)

Do NOT widen `secret/k8s/cloudflare/api-token` (cert-manager single-purpose).
A dedicated token `tofu-cloudflare-athanor-fyi` (Account | Tunnel Edit +
Zone | DNS Edit + Zone Read) lives in Vault at
`secret/k8s/cloudflare/tofu-token{api_token}`, mapped by `.teller.yaml`
(`api_token -> CLOUDFLARE_API_TOKEN`). Resolved 2026-10-27; plan + apply
both ran green against it. Mint/rotate per `docs/guides/cloudflare-api-tokens.md`.

## Run (user, secrets stay in Vault)

```bash
cd tofu/cloudflare/production
mise exec -- tofu init -backend=false
mise exec -- tofu validate
# plan only, token via teller (never printed):
mise exec -- teller run -- tofu plan \
  -var cloudflare_account_id=... -var cloudflare_zone_id=... -var dns_record_id=...
```

Teller is BROKEN on hosts without libssl 1.1 (teller 2.0.7 links
`libssl.so.1.1`; current distros ship libssl 3 only, and 2.0.7 is the
latest upstream — no upgrade path). Until the OS provides a compat
package, the supported standard is the direct-export bypass (proven
2026-10-27 for plan + apply; token value never printed, never in history):

```bash
cd tofu/cloudflare/production
read -s "CF?CLOUDFLARE_API_TOKEN: " && export CLOUDFLARE_API_TOKEN="$CF" && unset CF
CLOUDFLARE_API_TOKEN="$(BAO_TOKEN="$(secret-tool lookup Title 'openbao root token')" \
  bao kv get -field=api_token -mount=secret k8s/cloudflare/tofu-token)" \
  mise exec -- tofu plan \
  -var cloudflare_account_id=... -var cloudflare_zone_id=... -var dns_record_id=...
```

Native teller restoration (human, needs the login password — agents have no
passwordless sudo here): install the distro's libssl 1.1 compat package,
then `teller --version` must print `2.0.7` without errors.

Any diff → STOP, open a slice. Clean no-op → apply becomes its own authorized slice.
