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

variable "transit_openbao_addr" {
  type        = string
  description = "URL for secondary OpenBao Transit server."
  default     = "http://127.0.0.1:8201"
}

variable "transit_openbao_token" {
  type        = string
  sensitive   = true
  description = "Root token for Transit OpenBao instance"
}

variable "codeberg_token" {
  type        = string
  sensitive   = true
  description = "Personal access token generated via Codeberg settings."
}

variable "app_secrets" {
  type        = map(map(string))
  sensitive   = true
  description = "Map of secret paths and payloads to populate OpenBao KV v2 dynamically."
  default     = {}
}
