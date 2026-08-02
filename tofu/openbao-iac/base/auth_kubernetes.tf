# tofu/openbao-iac/base/auth_kubernetes.tf

# OpenBao Backup CronJob Role
resource "vault_kubernetes_auth_backend_role" "backup_executor" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "backup-executor"
  bound_service_account_names      = ["openbao-backup-sa"]
  bound_service_account_namespaces = ["openbao"]
  token_policies                   = [vault_policy.backup_executor.name]
  token_ttl                        = 3600
}
