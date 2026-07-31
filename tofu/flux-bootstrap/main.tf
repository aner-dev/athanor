# 1. Ephemeral, in-memory SSH Keypair generation
resource "tls_private_key" "flux_key" {
  algorithm = "ED25519"
}

# 2. Register Deploy Key using the numeric repository ID directly
resource "gitea_repository_key" "flux_deploy_key" {
  repository = var.codeberg_repo_id # e.g., 12345 (Numeric Gitea/Codeberg Repo ID)
  title      = "flux-bootstrap-athanor-cluster"
  key        = tls_private_key.flux_key.public_key_openssh
  read_only  = false
  lifecycle {
    ignore_changes = [key]
  }
}

# 3. Flux Operator Bootstrap Module
module "flux_operator_bootstrap" {
  source  = "controlplaneio-fluxcd/flux-operator-bootstrap/kubernetes"
  version = "~> 0.8.0"

  revision = var.bootstrap_revision

  managed_resources = {
    secrets_yaml = join("\n---\n", [
      templatefile("${path.module}/templates/secret.yaml.tpl", {
        private_key = tls_private_key.flux_key.private_key_openssh
        known_hosts = var.known_hosts
      }),
      templatefile("${path.module}/templates/sops-age-secret.yaml.tpl", {
        age_private_key = var.age_private_key
      })
    ])
  }


  gitops_resources = {
    instance_yaml = file("${path.module}/../../clusters/athanor/flux-system/flux-instance.yaml")
  }

  depends_on = [gitea_repository_key.flux_deploy_key]
}
