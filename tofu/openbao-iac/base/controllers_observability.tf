# tofu/openbao-iac/base/controllers_observability.tf

resource "vault_kv_secret_v2" "vmalertmanager" {
  mount               = vault_mount.kvv2.path
  name                = "infrastructure/observability/vmalertmanager"
  delete_all_versions = true

  data_json = jsonencode({
    "vm-alertmanager.yaml" = file("${path.module}/../../../infrastructure/controllers/observability/victoriametrics/base/reference/values-vmalertmanager.yaml")
  })
}
