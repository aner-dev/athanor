# tofu/openbao/production/outputs.tf

output "openbao_endpoint" {
  description = "Target API address for OpenBao"
  value       = module.base.openbao_endpoint
}

output "external_secrets_auth_role_name" {
  description = "Role name authorized for External Secrets Operator"
  value       = module.base.external_secrets_auth_role_name
}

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

output "authelia_human_role_name" {
  description = "OIDC role name for human authentication via Authelia"
  value       = module.base.authelia_human_role_name
}

output "forgejo_ci_role_name" {
  description = "JWT role name for Forgejo Actions CI pipelines"
  value       = module.base.forgejo_ci_role_name
}

output "backup_executor_role_name" {
  description = "K8s Auth role name for OpenBao backup CronJob"
  value       = module.base.backup_executor_role_name
}

