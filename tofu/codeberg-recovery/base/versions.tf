terraform {
  required_version = ">= 1.6.0"

  required_providers {
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }

    gitea = {
      source  = "go-gitea/gitea"
      version = "~> 0.8.0"
    }

    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.2.1"
    }

    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.2.0"
    }
  }
}
