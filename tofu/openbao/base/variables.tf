variable "openbao_addr" {
  type        = string
  description = "The URL for the OpenBao server"
}

variable "gitea_repository_name" {
  type        = string
  description = "The name of the target GitOps bootstrap repository."
}

variable "app_secrets" {
  type        = map(map(string))
  sensitive   = true
  description = "Map of secret paths and key-value pairs to write to OpenBao."
  default     = {}
}
