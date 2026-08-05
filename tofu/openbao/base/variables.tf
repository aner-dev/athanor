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

# ── Transit Auto-Unseal Variables ─────────────────────────────────────

variable "transit_openbao_addr" {
  type        = string
  description = "Cluster-internal URL for the secondary OpenBao Transit auto-unseal server."
  default     = "http://openbao-transit.openbao.svc.cluster.local:8200"
}

variable "transit_root_token" {
  type        = string
  sensitive   = true
  description = "Root token used to configure the secondary OpenBao Transit server."
  default     = "transit-root-token"
}
