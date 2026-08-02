# tofu/openbao/base/kvv2_secrets_generator.tf

resource "vault_kv_secret_v2" "dynamic_secrets" {
  for_each            = var.app_secrets
  mount               = vault_mount.kvv2.path
  name                = each.key
  delete_all_versions = true

  data_json = jsonencode(each.value)
}
