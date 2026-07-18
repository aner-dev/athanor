# tofu/openbao/production/credentials.tf

locals {
  apps_with_passwords = [
    "linkding",
    "forgejo",
    "victoria_metrics"
  ]
}

resource "random_password" "app_credentials" {
  for_each = toset(local.apps_with_passwords)
  length   = 32
  special  = false
}
