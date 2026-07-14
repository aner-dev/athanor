# # tofu/openbao/base/apps_user_creds.tf

# Consolidates consumer app tiers (e.g., Linkding, Forgejo) that use variable inputs
resource "vault_kv_secret_v2" "linkding" {
  mount               = vault_mount.kvv2.path
  name                = "apps/linkding/production"
  delete_all_versions = true

  data_json = jsonencode({
    "admin_password" = var.linkding_admin_password
  })
}

resource "vault_kv_secret_v2" "forgejo" {
  mount               = vault_mount.kvv2.path
  name                = "apps/forgejo/production"
  delete_all_versions = true

  data_json = jsonencode({
    "admin_password" = var.forgejo_admin_password
  })
}
