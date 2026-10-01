# Generate the SSH keypair used by Flux to clone the Forgejo repository.
#
# The private key is stored in OpenTofu state and injected into the
# Kubernetes Secret used by Flux.
resource "tls_private_key" "flux_key" {
  algorithm = "ED25519"
}

# Discover the existing Forgejo repository instead of hard-coding its
# numeric repository ID.
data "forgejo_repository" "homelab" {
  owner = var.forgejo_owner
  name  = var.forgejo_repo
}

# Register the Flux SSH deploy key on the Forgejo repository.
#
# Flux only needs to clone/pull the repository, so the deploy key is
# intentionally read-only.
resource "forgejo_deploy_key" "flux_deploy_key" {
  repository_id = data.forgejo_repository.homelab.id
  title         = "flux-bootstrap-${var.environment}-cluster"
  key           = trimspace(tls_private_key.flux_key.public_key_openssh)
  read_only     = true
}

# Bootstrap Flux Operator and hand steady-state reconciliation over to Flux.
module "flux_operator_bootstrap" {
  source  = "controlplaneio-fluxcd/flux-operator-bootstrap/kubernetes"
  version = "~> 0.8.0"

  revision = var.bootstrap_revision

  managed_resources = {
    secrets_yaml = join("\n---\n", [
      templatefile("${path.module}/templates/secret.yaml.tpl", {
        name        = "flux-system"
        private_key = tls_private_key.flux_key.private_key_openssh
        known_hosts = var.forgejo_known_hosts
      }),
      templatefile("${path.module}/templates/sops-age-secret.yaml.tpl", {
        age_private_key = var.age_private_key
      })
    ])
  }

  gitops_resources = {
    instance_yaml = file(var.instance_yaml_path)
  }

  depends_on = [
    forgejo_deploy_key.flux_deploy_key,
  ]
}
