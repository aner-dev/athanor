# tofu/cloudflare/base/main.tf
# Import blocks live in production/main.tf (root module only) — this module
# holds the resources. Deliberately ABSENT here and everywhere:
# cloudflare_zero_trust_tunnel_cloudflared_config — ingress rules live in
# apps/portfolio-site/base/cloudflared-config.yaml (locally-managed
# data-plane); a config resource would fight the ConfigMap.

resource "cloudflare_zero_trust_tunnel_cloudflared" "this" {
  account_id = var.cloudflare_account_id
  name       = var.tunnel_name
  # Adopt as-is: the API reports this tunnel as remotely-managed. Pin it so
  # plan stays a pure no-op import. Flipping to "local" would formalize the
  # ConfigMap as source of truth but mutates how ingress resolves — that is a
  # separate slice, only after portfolio 200 (T11).
  config_src = "cloudflare"
  # Tunnel secret is write-only and Vault-held (secret/k8s/cloudflared/tunnel-token);
  # it is intentionally NOT managed here — importing never reads it.

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "portfolio" {
  zone_id = var.cloudflare_zone_id
  name    = var.hostname
  type    = "CNAME"
  # Content must equal "<tunnel-uuid>.cfargotunnel.com" as live;
  # any plan diff here is a STOP, not an apply.
  content = "${var.tunnel_id}.cfargotunnel.com"
  proxied = true
  ttl     = 1 # automatic when proxied

  lifecycle {
    prevent_destroy = true
  }
}

# P0 (personal-site): apex hub + www on the same tunnel. Same shape as
# vpn above; hostname differs, tunnel UUID shared (tunnel fans out by
# hostname). Apex is a CNAME: Cloudflare flattens it at the edge (apex CNAME
# is RFC-illegal as plain DNS — this only works because the zone lives on
# Cloudflare DNS). Neither record exists in CF today (verified 2026-11-01:
# apex has NO record), so plan CREATES both — leave the imports in
# production/main.tf commented unless a later read shows them live.
# LIVE 2026-11-01 (tofu apply: 2 imported, 3 added, 0/0): apex id
# `b80e41fc468fbc6e8aae948f447ec1ac`, www id `d4e20dd0794a795849ff07fbc11b8197`,
# vpn id `207005cf25ced4c2fbcd0c99bf36aa11` (all CNAME → tunnel, proxied).
# Edge verified same date: apex+www → CF anycast; curl -I https://athanor.fyi/
# = 404 via tunnel (cf-ray EZE) — edge→tunnel path proven, catchall until
# backend lands.
resource "cloudflare_dns_record" "apex" {
  zone_id = var.cloudflare_zone_id
  name    = var.apex_hostname
  type    = "CNAME"
  content = "${var.tunnel_id}.cfargotunnel.com"
  proxied = true
  ttl     = 1 # automatic when proxied

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "www" {
  zone_id = var.cloudflare_zone_id
  name    = var.www_hostname
  type    = "CNAME"
  content = "${var.tunnel_id}.cfargotunnel.com"
  proxied = true
  ttl     = 1 # automatic when proxied

  lifecycle {
    prevent_destroy = true
  }
}
# T1 (headscale-access): public tailnet name on the same tunnel. Same shape
# as portfolio; hostname differs, tunnel UUID shared (tunnel fans out by
# hostname). If vpn.athanor.fyi already exists in CF, add the commented
# import in production/main.tf with its live record ID first — otherwise plan
# wants to CREATE it, which is the correct path when absent.
resource "cloudflare_dns_record" "vpn" {
  zone_id = var.cloudflare_zone_id
  name    = var.vpn_hostname
  type    = "CNAME"
  content = "${var.tunnel_id}.cfargotunnel.com"
  proxied = true
  ttl     = 1 # automatic when proxied

  lifecycle {
    prevent_destroy = true
  }
}
