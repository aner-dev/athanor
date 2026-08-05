# infrastructure/tofu/openbao/base/outputs.tf

# ── Existing ESO & Core Outputs ──────────────────────────────────────

output "external_secrets_auth_role_name" {
  description = "The explicit role name authorized for the External Secrets Operator."
  value       = vault_kubernetes_auth_backend_role.external_secrets.role_name
}

output "external_secrets_policy_name" {
  description = "The explicit OpenBao policy name granted to the External Secrets Operator."
  value       = vault_policy.external_secrets_policy.name
}

output "openbao_endpoint" {
  description = "The target API address for the homelab OpenBao instance."
  value       = var.openbao_addr
}

# ── PKI & Developer Workflow Outputs ─────────────────────────────────

output "pki_int_path" {
  description = "Mount path for the Intermediate CA (used by cert-manager & external issuers)."
  value       = vault_mount.pki_int.path
}

output "pki_cert_manager_role_name" {
  description = "PKI role name that cert-manager issues certificates against."
  value       = vault_pki_secret_backend_role.athanor_domain.name
}

output "root_ca_certificate" {
  description = "Public PEM certificate of the Athanor Root CA (for trusting in local OS/browsers)."
  value       = vault_pki_secret_backend_root_cert.root_ca.certificate
  sensitive   = false
}
