# tofu/cloudflare/production/main.tf
# Import blocks live ONLY in the root module (tofu constraint).
# Addresses target into the child module; IDs verified against provider docs.
import {
  to = module.cloudflare.cloudflare_zero_trust_tunnel_cloudflared.this
  id = "${var.cloudflare_account_id}/${var.tunnel_id}"
}

import {
  to = module.cloudflare.cloudflare_dns_record.portfolio
  id = "${var.cloudflare_zone_id}/${var.dns_record_id}"
}

module "cloudflare" {
  source = "../base"

  cloudflare_account_id = var.cloudflare_account_id
  cloudflare_zone_id    = var.cloudflare_zone_id
  tunnel_id             = var.tunnel_id
  tunnel_name           = var.tunnel_name
  dns_record_id         = var.dns_record_id
  hostname              = var.hostname
}
