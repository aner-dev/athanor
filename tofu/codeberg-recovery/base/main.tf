# Generate a dedicated SSH keypair used only for Flux recovery from Codeberg.
resource "tls_private_key" "flux_recovery_key" {
  algorithm = "ED25519"
}

# Discover the Codeberg repository instead of hard-coding its numeric ID.
data "gitea_repo" "homelab" {
  username = var.codeberg_owner
  name     = var.codeberg_repo
}

# Register the recovery-only Flux deploy key on Codeberg.
#
# Flux only needs to clone/pull the repository.
resource "gitea_repository_key" "flux_recovery_key" {
  repository = tonumber(data.gitea_repo.homelab.id)
  title      = "flux-recovery-${var.environment}"
  key        = trimspace(tls_private_key.flux_recovery_key.public_key_openssh)
  read_only  = true
}

locals {
  # Name of the SSH credential Secret for the Codeberg recovery source. It must
  # stay distinct from the primary `flux-system` Secret: a recovery bootstrap
  # that reused that name would overwrite the deploy key the steady-state
  # cluster clones from Forgejo with, and a recovery that breaks the primary
  # source is not a recovery.
  recovery_secret_name = "flux-system-codeberg-recovery"

  # Rendered here instead of through
  # ../flux-bootstrap/base/templates/secret.yaml.tpl because that template
  # hard-codes `metadata.name: flux-system` and silently ignores its `name`
  # argument, which would put this key under the primary Secret's name.
  recovery_secret_yaml = <<-EOT
    apiVersion: v1
    kind: Secret
    metadata:
      name: ${local.recovery_secret_name}
      namespace: flux-system
    type: Opaque
    data:
      identity: ${base64encode(trimspace(tls_private_key.flux_recovery_key.private_key_openssh))}
      known_hosts: ${base64encode(trimspace(var.codeberg_known_hosts))}
  EOT
}

# Re-bootstrap Flux Operator using Codeberg as the Git source.
#
# This module is useful here because the recovery path must work even if
# Flux/Flux Operator itself needs to be repaired.
module "flux_operator_recovery" {
  source  = "controlplaneio-fluxcd/flux-operator-bootstrap/kubernetes"
  version = "~> 0.8.0"

  revision = var.recovery_revision

  managed_resources = {
    secrets_yaml = join("\n---\n", [
      local.recovery_secret_yaml,
      templatefile(
        "${path.module}/../flux-bootstrap/base/templates/sops-age-secret.yaml.tpl",
        {
          age_private_key = var.age_private_key
        }
      )
    ])
  }

  gitops_resources = {
    instance_yaml = file(
      "${path.module}/templates/flux-instance-codeberg.yaml"
    )
  }

  depends_on = [
    gitea_repository_key.flux_recovery_key,
  ]
}
