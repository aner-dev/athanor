# tofu/openbao-iac/production/providers.tf

# tofu/openbao-iac/production/providers.tf
provider "vault" {
  address = var.openbao_addr
  token   = var.openbao_token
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
