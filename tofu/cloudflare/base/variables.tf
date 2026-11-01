# tofu/cloudflare/base/variables.tf
variable "cloudflare_account_id" {
  description = "Cloudflare account ID (dashboard: Manage Account > Account ID; read-only lookup)."
  type        = string

  validation {
    condition     = can(regex("^[a-f0-9]{32}$", var.cloudflare_account_id))
    error_message = "Must be the 32-hex-char account ID."
  }
}

variable "cloudflare_zone_id" {
  description = "Zone ID for athanor.fyi (dashboard: domain overview > Zone ID; read-only lookup)."
  type        = string

  validation {
    condition     = can(regex("^[a-f0-9]{32}$", var.cloudflare_zone_id))
    error_message = "Must be the 32-hex-char zone ID."
  }
}

variable "tunnel_id" {
  description = "Existing tunnel UUID (import-only; NEVER taint/recreate — the run-token in Vault would rotate)."
  type        = string
  default     = "3201f5f1-1b71-406c-bd80-912c018748f1"

  validation {
    condition     = can(regex("^[a-f0-9-]{36}$", var.tunnel_id))
    error_message = "Must be the tunnel UUID."
  }
}

variable "tunnel_name" {
  description = "Existing tunnel name as shown in dashboard (must match live object or plan diffs and we STOP)."
  type        = string
  default     = "portfolio-site"
}

variable "dns_record_id" {
  description = "Existing DNS record ID for portfolio.athanor.fyi (API: GET zones/{zone_id}/dns_records?name=...; read-only)."
  type        = string
}

variable "hostname" {
  description = "Public hostname served by the tunnel."
  type        = string
  default     = "portfolio.athanor.fyi"
}

variable "vpn_hostname" {
  description = "Public tailnet hostname on the same tunnel (T1 headscale-access)."
  type        = string
  default     = "vpn.athanor.fyi"
}

variable "apex_hostname" {
  description = "Apex hub hostname on the same tunnel (P0 personal-site)."
  type        = string
  default     = "athanor.fyi"
}

variable "www_hostname" {
  description = "www alias of the apex hub, same tunnel (P0 stretch)."
  type        = string
  default     = "www.athanor.fyi"
}

variable "apex_dns_record_id" {
  description = "Existing DNS record ID for athanor.fyi, if any (API: GET zones/{zone_id}/dns_records?name=...; read-only). Empty when absent and tofu should create it — leave the import in production/main.tf commented in that case."
  type        = string
  default     = ""
}

variable "www_dns_record_id" {
  description = "Existing DNS record ID for www.athanor.fyi, if any (same lookup as apex). Empty when absent and tofu should create it."
  type        = string
  default     = ""
}

variable "vpn_dns_record_id" {
  description = "Existing DNS record ID for vpn.athanor.fyi, if any (API: GET zones/{zone_id}/dns_records?name=...; read-only). Empty when the record is absent and tofu should create it — leave the import in production/main.tf commented in that case."
  type        = string
  default     = ""
}
