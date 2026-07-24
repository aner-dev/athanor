# tofu/openbao/base/apps_user_creds.tf

# --- Forgejo Unique Secret Generators ---
resource "random_password" "forgejo_admin" {
  length  = 24
  special = false
}

resource "random_password" "forgejo_db" {
  length           = 32
  special          = true
  override_special = "!#%*()-_=+[]{}:?"
}

resource "random_password" "forgejo_token" {
  length  = 48
  special = false
}

resource "random_password" "forgejo_key" {
  length  = 64
  special = false
}

resource "vault_kv_secret_v2" "forgejo" {
  mount               = vault_mount.kvv2.path
  name                = "apps/forgejo/production"
  delete_all_versions = true

  data_json = jsonencode({
    "admin_password" = random_password.forgejo_admin.result
    "db_password"    = random_password.forgejo_db.result
    "internal_token" = random_password.forgejo_token.result
    "secret_key"     = random_password.forgejo_key.result
  })
}

# --- Linkding Unique Secret Generators ---
resource "random_password" "linkding_admin" {
  length  = 24
  special = false
}

resource "random_password" "linkding_db" {
  length  = 32
  special = false
}

resource "vault_kv_secret_v2" "linkding" {
  mount               = vault_mount.kvv2.path
  name                = "apps/linkding/production"
  delete_all_versions = true

  data_json = jsonencode({
    "admin_password" = random_password.linkding_admin.result
    "db_password"    = random_password.linkding_db.result
  })
}
