variable "environment" {
  type        = string
  description = "Target environment (e.g. production, staging)."
}

variable "bootstrap_revision" {
  type        = number
  description = "Bump this number to force re-execution of the bootstrap job."
}

variable "known_hosts" {
  type        = string
  description = "Public SSH host key fingerprint for codeberg.org."
}

variable "codeberg_repo_id" {
  type        = number
  description = "Numeric internal ID of the Codeberg repository."
}

variable "age_private_key" {
  type        = string
  sensitive   = true
  description = "The SOPS Age private key used for decrypting secrets in the cluster."
}

variable "instance_yaml_path" {
  type        = string
  description = "Absolute or relative path to the flux-instance.yaml manifest."
}


