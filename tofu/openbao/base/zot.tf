# Generate a secure, randomized password for the Zot registry admin/puller
resource "random_password" "zot_auth_token" {
  length  = 32
  special = false
}

# Write the Zot credentials safely under the permitted `apps/` wildcard path
resource "vault_kv_secret_v2" "zot_secret" {
  mount = vault_mount.kvv2.path
  name  = "apps/zot/auth" # Fits perfectly within secret/data/apps/*
  data_json = jsonencode({
    username = "thanor-admin"
    password = random_password.zot_auth_token.result
  })
}

# Output the password securely for initializing the Zot config or UI
output "zot_admin_password_raw" {
  value     = random_password.zot_auth_token.result
  sensitive = true
}
