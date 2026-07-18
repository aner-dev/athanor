# tofu/openbao/base/controllers_observability.tf

# Consolidates all controllers layer credentials (e.g., VictoriaMetrics, Alertmanager, ntfy targets)
resource "vault_kv_secret_v2" "vmalertmanager" {
  mount               = vault_mount.kvv2.path
  name                = "infrastructure/observability/vmalertmanager"
  delete_all_versions = true

  data_json = jsonencode({
    "vm-alertmanager.yaml" = file("${path.cwd}/../../../infrastructure/controllers/observability/victoriametrics/base/observability/alerts/vm-alertmanager.yaml")
  })
}
