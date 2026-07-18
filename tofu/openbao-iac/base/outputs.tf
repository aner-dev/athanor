# infrastructure/tofu/openbao/base/outputs.tf

output "external_secrets_auth_role_name" {
  description = "The explicit role name authorized for the External Secrets Operator"

  # Fix: Changed external_secrets_policy to external_secrets to match kv_apps.tf
  value = vault_kubernetes_auth_backend_role.external_secrets.role_name
}

output "external_secrets_policy_name" {
  description = "The explicit OpenBao policy name granted to the External Secrets Operator"
  value       = vault_policy.external_secrets_policy.name
}


#NOTE: code for pulumi 

output "openbao_endpoint" {
  value       = var.openbao_addr
  description = "The target API address for the homelab OpenBao instance."
}

