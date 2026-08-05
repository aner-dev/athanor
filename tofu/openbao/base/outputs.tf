# infrastructure/tofu/openbao/base/outputs.tf

# ── Core & Endpoint Outputs ──────────────────────────────────────────

output "openbao_endpoint" {
  description = "Target API address for the homelab OpenBao instance."
  value       = var.openbao_addr
}

# ── External Secrets Operator (ESO) Outputs ──────────────────────────

output "external_secrets_auth_role_name" {
  description = "Role name authorized for External Secrets Operator."
  value       = vault_kubernetes_auth_backend_role.external_secrets.role_name
}

output "external_secrets_policy_name" {
  description = "OpenBao policy name granted to External Secrets Operator."
  value       = vault_policy.external_secrets.name
}

# ── PKI & cert-manager Outputs ────────────────────────────────────────

output "pki_int_path" {
  description = "Mount path for the Intermediate CA."
  value       = vault_mount.pki_int.path
}

output "pki_cert_manager_role_name" {
  description = "PKI role name that cert-manager issues certificates against."
  value       = vault_pki_secret_backend_role.athanor_domain.name
}

output "root_ca_certificate" {
  description = "Public PEM certificate of the Athanor Root CA."
  value       = vault_pki_secret_backend_root_cert.root_ca.certificate
  sensitive   = false
}

# ── Authentication & Backup Roles Outputs ─────────────────────────────

output "authelia_human_role_name" {
  description = "Role name for Authelia human OIDC authentication."
  value       = vault_jwt_auth_backend_role.authelia_human.role_name
}

output "forgejo_ci_role_name" {
  description = "Role name for Forgejo CI JWT authentication."
  value       = vault_jwt_auth_backend_role.forgejo_ci.role_name
}

output "backup_executor_role_name" {
  description = "Role name for OpenBao Raft backup execution CronJob."
  value       = vault_kubernetes_auth_backend_role.backup_executor.role_name
}

# ── Transit Auto-Unseal Outputs ───────────────────────────────────────

output "transit_unseal_engine_path" {
  description = "Mount path for the Transit auto-unseal secret engine."
  value       = vault_mount.transit_unseal.path
}

output "transit_unseal_key_name" {
  description = "Name of the Transit key used by Main OpenBao for auto-unseal."
  value       = vault_transit_secret_backend_key.autounseal_key.name
}
