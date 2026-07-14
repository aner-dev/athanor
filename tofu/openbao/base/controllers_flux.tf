# tofu/openbao/base/controllers_flux.tf

# 1. Generate the cryptographic SSH Keypair for Codeberg
resource "tls_private_key" "flux_gitops_key" {
  algorithm = "ED25519"
}

# 2. Automatically register the Public Key as a Deploy Key on Codeberg
resource "gitea_repository_key" "flux_codeberg_deploy_key" {
  title      = "athanor-flux-operator-bootstrap"
  repository = "athanor"
  username   = "aner"
  key        = tls_private_key.flux_gitops_key.public_key_openssh
  read_only  = true
}

# 3. Create the Native Kubernetes Secret inside the cluster for the Operator
resource "kubernetes_secret" "flux_system_ssh" {
  metadata {
    name      = "flux-gitops-key"
    namespace = "flux-system"
  }

  type = "kubernetes.io/ssh-auth"

  data = {
    identity = tls_private_key.flux_gitops_key.private_key_openssh
  }
}

# 4. Backup the private key safely into OpenBao under the infrastructure/ namespace
resource "vault_kv_secret_v2" "flux_bootstrap_backup" {
  mount               = vault_mount.kvv2.path
  name                = "infrastructure/flux/bootstrap-backup"
  delete_all_versions = true

  data_json = jsonencode({
    private_key = tls_private_key.flux_gitops_key.private_key_openssh
  })
}
