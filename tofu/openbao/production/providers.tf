# tofu/openbao-iac/production/providers.tf
provider "vault" {
  address = var.openbao_addr
  # Uses VAULT_TOKEN / OPENBAO_TOKEN env var, or token set via TF_VAR_
}

# Provider Alias for Transit Server
provider "vault" {
  alias   = "transit_server"
  address = var.transit_openbao_addr
  token   = var.transit_root_token
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "athanor"
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/config"
    config_context = "athanor"
  }
}

provider "gitea" {
  base_url = "https://codeberg.org"
  token    = var.codeberg_token # Automatically populated via TF_VAR_codeberg_token in mise.toml
}

