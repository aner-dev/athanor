variable "openbao_addr" {
  type        = string
  description = "The URL for the OpenBao server"
  default     = "http://127.0.0.1:8200"
}

variable "openbao_token" {
  type        = string
  sensitive   = true
  description = "Root token for Main OpenBao server"
}
