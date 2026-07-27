# tofu/openbao-iac/production/providers.tf
provider "vault" {
  address = var.openbao_addr
  # Uses VAULT_TOKEN / OPENBAO_TOKEN env var, or token set via TF_VAR_
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "homelab"
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/config"
    config_context = "homelab"
  }
}

provider "gitea" {
  base_url = "https://codeberg.org"
  token    = var.codeberg_token # Automatically populated via TF_VAR_codeberg_token in mise.toml
}

