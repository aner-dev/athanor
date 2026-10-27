# tofu/cloudflare — adopt the UI-created control plane, no clicks to change anything

## Fill (dashboard/API, READ-ONLY lookups — change nothing)

1. `cloudflare_account_id`: dashboard URL or Manage Account > Account ID (32 hex).
2. `cloudflare_zone_id`: athanor.fyi overview page > Zone ID (32 hex).
3. `dns_record_id`: `GET /zones/{zone_id}/dns_records?name=portfolio.athanor.fyi`
   with the existing token (DNS Edit + Zone Read suffices for read).
4. Confirm `tunnel_name` matches dashboard (`portfolio-site` assumed; plan will tell).

## Token widening (one dashboard action, then Vault as usual)

`secret/k8s/cloudflare/api-token` needs `Account | Cloudflare Tunnel | Edit`
for future plan/apply. Mint/widen per `docs/guides/cloudflare-api-tokens.md`.

## Run (user, secrets stay in Vault)

```bash
cd tofu/cloudflare/production
mise exec -- tofu init -backend=false
mise exec -- tofu validate
# plan only, token via teller (never printed):
mise exec -- teller run -- tofu plan \
  -var cloudflare_account_id=... -var cloudflare_zone_id=... -var dns_record_id=...
```

Any diff → STOP, open a slice. Clean no-op → apply becomes its own authorized slice.
