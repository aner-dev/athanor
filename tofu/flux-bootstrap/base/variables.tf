variable "environment" {
  type        = string
  description = "Target environment (e.g. production, staging)."
}

variable "bootstrap_revision" {
  type        = number
  description = "Bump this number to force re-execution of the bootstrap job."
}

variable "forgejo_owner" {
  type        = string
  description = "Forgejo user or organization that owns the homelab repository."
}

variable "forgejo_repo" {
  type        = string
  description = "Forgejo repository containing the homelab GitOps configuration."
}

variable "forgejo_known_hosts" {
  type        = string
  description = "Verified SSH known_hosts entries for Forgejo SSH on port 2222 (LAN name and in-cluster Service DNS; see production default)."
}

variable "age_private_key" {
  type        = string
  sensitive   = true
  description = "The SOPS Age private key used for decrypting secrets in the cluster."
}

variable "instance_yaml_path" {
  type        = string
  description = "Path to the FluxInstance manifest."
}
