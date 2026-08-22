# tofu/openbao-iac/production/providers.tf

# tofu/openbao-iac/production/providers.tf
provider "vault" {
  address = var.openbao_addr
  token   = var.openbao_token
}

# Provider Alias for Transit Server
provider "vault" {
  alias   = "transit_server"
  address = var.transit_openbao_addr
  token   = var.transit_openbao_token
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
  token    = var.codeberg_token
}
