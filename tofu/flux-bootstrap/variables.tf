# tofu/flux-bootstrap/variables.tf
variable "kubeconfig_path" {
  type        = string
  default     = "~/.kube/config"
  description = "Path to the local kubeconfig file for cluster athanor."
}

variable "kubeconfig_context" {
  type        = string
  default     = "default"
  description = "Kubeconfig context name for athanor."
}

variable "bootstrap_revision" {
  type        = number
  default     = 6
  description = "Bump this number to force re-execution of the bootstrap job."
}

variable "known_hosts" {
  type        = string
  default     = "codeberg.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIVIC02vnjFyL+I4RHfvIGNtOgJMe769VTF1VR4EB3ZB"
  description = "Public SSH host key fingerprint for codeberg.org to prevent MITM attacks."
}

variable "codeberg_owner" {
  type        = string
  default     = "aner" # Change this to your Codeberg username/org
  description = "Codeberg user or organization that owns the target repository."
}

variable "codeberg_repo" {
  type        = string
  default     = "homelab"
  description = "Target repository name for the homelab cluster."
}

variable "codeberg_repo_id" {
  type        = number
  default     = 1192539
  description = "Numeric internal ID of the Codeberg repository."
}

variable "codeberg_token" {
  type        = string
  sensitive   = true
  description = "Codeberg Personal Access Token with repository write access."
}

variable "age_private_key" {
  type        = string
  sensitive   = true
  description = "The SOPS Age private key used for decrypting secrets in the cluster."
}
