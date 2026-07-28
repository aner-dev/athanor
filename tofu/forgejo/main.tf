# Example for Stage 2: tofu/forgejo-config/main.tf
terraform {
  required_providers {
    forgejo = {
      source  = "svalabs/forgejo"
      version = "~> 1.5.0"
    }
  }
}

provider "forgejo" {
  host      = "https://forgejo.homelab.local" # Your in-cluster ingress endpoint
  api_token = var.forgejo_admin_token
}

# Look up an existing repository on your self-hosted Forgejo
data "forgejo_repository" "homelab" {
  username = "aner"
  name     = "athanor"
}

# Add webhooks or deploy keys programmatically
resource "forgejo_deploy_key" "mirror_key" {
  repository = data.forgejo_repository.homelab.id
  title      = "secondary-mirror-key"
  key        = var.public_key
  read_only  = true
}
