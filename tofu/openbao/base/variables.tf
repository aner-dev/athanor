variable "openbao_addr" {
  type        = string
  description = "The URL for the OpenBao server"
}

variable "app_secrets" {
  type        = map(map(string))
  sensitive   = true
  description = "Map of secret paths and key-value pairs to write to OpenBao."
  default     = {}
}
