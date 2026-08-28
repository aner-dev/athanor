# tofu/openbao/base/workload_roles.tf

locals {
  # Raw application map:
  # - Empty block `{}` uses sensible defaults: namespace = app, SA = app, secret_path = "secret/data/k8s/<namespace>/*"
  # - Override specific attributes only when a workload diverges from standard naming conventions.
  apps = {
    # Apps Layer
    atuin          = {}
    forgejo        = {}
    forgejo-runner = { namespace = "forgejo-runner", service_account = "forgejo-runner" }
    linkding       = {}
    ntfy           = {}

    # Core Infrastructure
    cert-manager = {}
    flux-operator = {
      namespace       = "flux-system"
      service_account = ["flux-operator", "flux-system-flux-operator", "kustomize-controller"]
      # Covers flux-operator, receiver-api, provider-api, and ntfy secrets in flux-system
    }
    cloudnative-pg    = { namespace = "cnpg-system" }
    stakater-reloader = { namespace = "kube-system", service_account = "stakater-reloader" }

    # Extended Infrastructure
    victoriametrics = {}
    rustfs          = {}
    velero          = {}
  }

  # Generator logic: normalizes inputs and computes fallback values dynamically
  workloads = {
    for name, config in local.apps : name => {
      namespace        = lookup(config, "namespace", name)
      service_accounts = flatten([lookup(config, "service_account", name)])
      secret_path      = lookup(config, "secret_path", "secret/data/k8s/${lookup(config, "namespace", name)}/*")
    }
  }
}

# 1. Granular Read-Only Policy per Workload
resource "vault_policy" "workload_policy" {
  for_each = local.workloads

  name = "workload-${each.key}-read"

  policy = <<EOT
path "${each.value.secret_path}" {
  capabilities = ["read"]
}
EOT
}

# 2. Kubernetes Auth Backend Role per Workload
resource "vault_kubernetes_auth_backend_role" "workload_role" {
  for_each = local.workloads

  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "workload-${each.key}"
  bound_service_account_names      = each.value.service_accounts
  bound_service_account_namespaces = [each.value.namespace]
  token_policies                   = [vault_policy.workload_policy[each.key].name]
  token_ttl                        = 3600
}
