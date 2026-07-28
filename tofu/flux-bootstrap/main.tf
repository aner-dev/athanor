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
}

# 3. Flux Operator Bootstrap Module
module "flux_operator_bootstrap" {
  source  = "controlplaneio-fluxcd/flux-operator-bootstrap/kubernetes"
  version = "~> 0.8.0"

  revision = var.bootstrap_revision

  #NOTE: replaced `yamlencode()` with `Heredoc` block due to unknown data at plan time -> see README.md
  # Reconcile the Git pull Secret into flux-system namespace
  managed_resources = {
    secrets_yaml = <<-YAML
      apiVersion: v1
      kind: Secret
      metadata:
        name: flux-system
        namespace: flux-system
      type: Opaque
      stringData:
        identity: ${jsonencode(tls_private_key.flux_key.private_key_openssh)}
        known_hosts: ${jsonencode(var.known_hosts)}
    YAML
  }

  gitops_resources = {
    instance_yaml = file("${path.module}/../../clusters/athanor/flux-system/flux-instance.yaml")
  }

  depends_on = [gitea_repository_key.flux_deploy_key]
}
