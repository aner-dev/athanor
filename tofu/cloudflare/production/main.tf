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

# T1 (headscale-access): uncomment ONLY if vpn.athanor.fyi already exists in
# CF (API: GET zones/{zone_id}/dns_records?name=vpn.athanor.fyi). If absent,
# leave commented — plan creates the record via cloudflare_dns_record.vpn.
# import {
#   to = module.cloudflare.cloudflare_dns_record.vpn
#   id = "${var.cloudflare_zone_id}/${var.vpn_dns_record_id}"
# }

# P0 (personal-site): uncomment ONLY if athanor.fyi / www.athanor.fyi already
# exist in CF (API: GET zones/{zone_id}/dns_records?name=...). If absent,
# leave commented — plan creates the records. Both verified absent 2026-11-01.
# import {
#   to = module.cloudflare.cloudflare_dns_record.apex
#   id = "${var.cloudflare_zone_id}/${var.apex_dns_record_id}"
# }
# import {
#   to = module.cloudflare.cloudflare_dns_record.www
#   id = "${var.cloudflare_zone_id}/${var.www_dns_record_id}"
# }

module "cloudflare" {
  source = "../base"

  cloudflare_account_id = var.cloudflare_account_id
  cloudflare_zone_id    = var.cloudflare_zone_id
  tunnel_id             = var.tunnel_id
  tunnel_name           = var.tunnel_name
  dns_record_id         = var.dns_record_id
  hostname              = var.hostname
  vpn_hostname          = var.vpn_hostname
  vpn_dns_record_id     = var.vpn_dns_record_id
  apex_hostname         = var.apex_hostname
  www_hostname          = var.www_hostname
  apex_dns_record_id    = var.apex_dns_record_id
  www_dns_record_id     = var.www_dns_record_id
}
