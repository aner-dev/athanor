resource "vault_mount" "kvv2" {
  path        = "secret"
  type        = "kv"
  options     = { version = "2" }
  description = "Main secret storage for applications"
}


# Single centralized policy allowing ESO to fetch secrets for all apps and environments
resource "vault_policy" "external_secrets_policy" {
  name   = "external-secrets-operator-policy"
  policy = <<EOT
path "${vault_mount.kvv2.path}/data/apps/*" {
  capabilities = ["read", "list"]
}
EOT
}


# single entrypoint for the cluster's ESO instance
resource "vault_kubernetes_auth_backend_role" "external_secrets" {
  backend   = vault_auth_backend.kubernetes.path
  role_name = "external-secrets-operator-role"

  # Tailor these to match the exact namespace and SA where you deploy ESO via FluxCD
  bound_service_account_names      = ["external-secrets"]
  bound_service_account_namespaces = ["external-secrets"]

  token_policies = [vault_policy.external_secrets_policy.name]
  token_ttl      = 3600
}
