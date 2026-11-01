# tofu/cloudflare/production/variables.tf
variable "cloudflare_account_id" { type = string }
variable "cloudflare_zone_id" { type = string }
variable "tunnel_id" {
  type    = string
  default = "3201f5f1-1b71-406c-bd80-912c018748f1"
}
variable "tunnel_name" {
  type    = string
  default = "portfolio-site"
}
variable "dns_record_id" { type = string }
variable "hostname" {
  type    = string
  default = "portfolio.athanor.fyi"
}
variable "vpn_hostname" {
  type    = string
  default = "vpn.athanor.fyi"
}
variable "apex_hostname" {
  type    = string
  default = "athanor.fyi"
}
variable "www_hostname" {
  type    = string
  default = "www.athanor.fyi"
}
variable "apex_dns_record_id" {
  type    = string
  default = ""
}
variable "www_dns_record_id" {
  type    = string
  default = ""
}
variable "vpn_dns_record_id" {
  type    = string
  default = ""
}
