# tofu/flux-bootstrap/providers.tf
provider "kubernetes" {
  config_path    = var.kubeconfig_path
  config_context = var.kubeconfig_context
}

provider "helm" {
  kubernetes = {
    config_path    = var.kubeconfig_path
    config_context = var.kubeconfig_context
  }
}

provider "gitea" {
  base_url = "https://codeberg.org"
  token    = var.codeberg_token
}

