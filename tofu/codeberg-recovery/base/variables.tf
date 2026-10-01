variable "kubeconfig_path" {
  type        = string
  default     = "~/.kube/config"
  description = "Path to the local kubeconfig file for cluster athanor."
}

variable "kubeconfig_context" {
  type        = string
  default     = "athanor"
  description = "Kubeconfig context name for athanor."
}

variable "environment" {
  type        = string
  default     = "production"
  description = "Target environment."
}

variable "codeberg_owner" {
  type        = string
  default     = "aner"
  description = "Codeberg user or organization owning the recovery repository."
}

variable "codeberg_repo" {
  type        = string
  default     = "homelab"
  description = "Codeberg recovery repository name."
}

variable "codeberg_token" {
  type        = string
  sensitive   = true
  description = "Codeberg API token used to manage the recovery deploy key."
}

variable "codeberg_known_hosts" {
  type        = string
  default     = "codeberg.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIVIC02vnjFyL+I4RHfvIGNtOgJMe769VTF1VR4EB3ZB"
  description = "Verified SSH known_hosts entry for codeberg.org."
}

variable "age_private_key" {
  type        = string
  sensitive   = true
  description = "The SOPS Age private key used for decrypting secrets in the cluster."
}

variable "recovery_revision" {
  type        = number
  default     = 1
  description = "Bump to force a recovery bootstrap rerun."
}
