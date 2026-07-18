provider "vault" {
  address = var.openbao_addr
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "homelab"
}

provider "gitea" {
  base_url = "https://codeberg.org"
  token    = var.codeberg_token # Automatically populated with the PAT via TF_VAR_ in `mise.toml`
}
