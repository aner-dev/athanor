variable "openbao_addr" {
  type        = string
  description = "The URL for the OpenBao server"
  default     = "http://openbao.openbao.svc.cluster.local:8200"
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

variable "transit_openbao_addr" {
  type        = string
  description = "Cluster-internal URL for secondary OpenBao Transit server."
  default     = "http://openbao-transit.openbao.svc.cluster.local:8200"
}

variable "transit_root_token" {
  type        = string
  sensitive   = true
  description = "Root token for secondary OpenBao Transit server."
  default     = "transit-root-token"
}
