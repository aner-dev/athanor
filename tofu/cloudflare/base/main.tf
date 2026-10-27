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
