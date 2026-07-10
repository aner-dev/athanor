# Generate the cryptographic SSH Keypair for Codeberg
resource "tls_private_key" "flux_gitops_key" {
  algorithm = "ED25519"
}

# Write the private key safely into OpenBao under the permitted apps/ path
resource "vault_kv_secret_v2" "flux_ssh_secret" {
  mount = vault_mount.kvv2.path # Dynamically references your "secret" mount
  name  = "apps/flux/gitops"    # Matches your policy wildcard: secret/data/apps/*
  data_json = jsonencode({
    private_key = tls_private_key.flux_gitops_key.private_key_openssh
  })
}

# Output the public key string to your terminal
output "flux_public_key_for_codeberg" {
  value       = tls_private_key.flux_gitops_key.public_key_openssh
  description = "Copy and paste this deployment key directly into your Codeberg repository settings."
}
