# infrastructure/tofu/base/versions.tf
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    vault = {
      source                = "hashicorp/vault"
      version               = "~> 4.0"
      configuration_aliases = [vault.transit_server]
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.25.0"
    }
    gitea = {
      source  = "go-gitea/gitea"
      version = "~> 0.7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    helm = {
      source  = "opentofu/helm"
      version = "3.2.0"
    }
  }
}
