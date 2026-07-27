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

variable "git_ssh_private_key_path" {
  type        = string
  default     = "~/.ssh/flux_athanor"
  description = "Path to the dedicated SSH private key used by Flux to pull from Codeberg/GitHub."
}

variable "bootstrap_revision" {
  type        = number
  default     = 2
  description = "Bump this number to force re-execution of the bootstrap job."
}


variable "known_hosts" {
  type        = string
  default     = "codeberg.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIVIC02vnjFyL+I4RHfvIGNtOgJMe769VTF1VR4EB3ZB"
  description = "Public SSH host key fingerprint for codeberg.org to prevent MITM attacks."
}















