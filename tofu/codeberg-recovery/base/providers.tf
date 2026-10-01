provider "gitea" {
  # Codeberg exposes the Gitea-compatible API.
  base_url = "https://codeberg.org/api/v1/"
  token    = var.codeberg_token
}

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
