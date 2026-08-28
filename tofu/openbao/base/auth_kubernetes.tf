# tofu/openbao-iac/base/auth_kubernetes.tf

# ------------------------------------------------------------------------------
# 1. External Secrets Operator Role
# ------------------------------------------------------------------------------
resource "vault_kubernetes_auth_backend_role" "external_secrets" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "external-secrets"
  bound_service_account_names      = ["external-secrets"]
  bound_service_account_namespaces = ["external-secrets"]
  token_policies                   = [vault_policy.external_secrets.name]
  token_ttl                        = 3600
  token_max_ttl                    = 86400
  alias_name_source                = "serviceaccount_name"
}

# ------------------------------------------------------------------------------
# 2. OpenBao Backup CronJob Role
# ------------------------------------------------------------------------------
resource "vault_kubernetes_auth_backend_role" "backup_executor" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "backup-executor"
  bound_service_account_names      = ["openbao-backup-sa"]
  bound_service_account_namespaces = ["openbao"]
  token_policies                   = [vault_policy.backup_executor.name]
  token_ttl                        = 3600
  token_max_ttl                    = 86400
}
