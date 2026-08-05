# tofu/openbao/production/outputs.tf

output "pki_int_path" {
  description = "Mount path for the Intermediate CA"
  value       = module.base.pki_int_path
}

output "pki_cert_manager_role_name" {
  description = "PKI role name that cert-manager issues certificates against"
  value       = module.base.pki_cert_manager_role_name
}

output "root_ca_certificate" {
  description = "Public PEM certificate of the Athanor Root CA"
  value       = module.base.root_ca_certificate
}

output "openbao_endpoint" {
  description = "Target API address for OpenBao"
  value       = module.base.openbao_endpoint
}
