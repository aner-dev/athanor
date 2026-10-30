# tofu/flux-bootstrap/variables.tf
variable "kubeconfig_path" {
  type        = string
  default     = "~/.kube/config"
  description = "Path to the local kubeconfig file for cluster athanor."
}

variable "kubeconfig_context" {
  type        = string
  default     = "athanor"
  description = "Kubeconfig context name for athanor."
}

variable "bootstrap_revision" {
  type        = number
  default     = 6
  description = "Bump this number to force re-execution of the bootstrap job."
}

variable "forgejo_owner" {
  type        = string
  default     = "forgejo_admin"
  description = "Forgejo user or organization that owns the homelab repository."
}

variable "forgejo_repo" {
  type        = string
  default     = "athanor"
  description = "Forgejo repository containing the homelab GitOps configuration."
}

variable "forgejo_known_hosts" {
  type = string

  default = <<-EOT
  [forgejo.athanor.local]:2222 ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCzuLGD+jfc2rzxEeUeLT8UQeVn3pQd0SWnJETRzvQc33Alhhi5SjmFGQ+o5dou4Y1YbYBF50ublighBroOFxpUFX0pgzqDxyF4ez2cFIXmSDASLotAMG5wzJXZSdzgycfN0Ldd9pjX7bxyBHmVNiToDCARU2hsqmK3h91XDURIvkf9Tw+4738z75CWWcow0IE7leafiRpbGDMqMSYgFvX6T5C3hDQQI9+hoSTHZNVP0B0mrtPucQWlCPIUwRe5blXtTMJGdYNACw5jNvTIfHwmf16Ua6H28dDJeKU0+h2ngLaHO1O2Vw4LBdjKEaX2nnfZZwDeKWaOfj69uTfiSe37lFnQIggTr7Vlq0ZE/oxAskO68yoLqXby37VH/kWV++0DGZg+o4twMmJb/x4Vn3oILTHR24RWDhTf5Cd2CfM8K5DKV5F1D+hPRVa5pZfs+DCfy3M18uRqF0qM2nPg49GlIK5AEyJOtrdAvi0eaWDL0kHrZVgooSuXhz1tB/xZ/oA5Qg0JbWYTefVu9WwtDuCL5ZQVxMDW6u/+f9l38YrIkCmMeJ54n+4gBvAPuip/3D+e/5bZ+spDfiekwFpBBaIAvP1TzaZ45flJWkIQU3Fi2pUdco+Fkagt5LWUOQmEDU6EXQ6NmFO8fcUdJYa/kATmapLzDRmoEDs30Qjs+89HSw==
  [forgejo-forgejo-ssh.forgejo.svc.cluster.local]:2222 ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCzuLGD+jfc2rzxEeUeLT8UQeVn3pQd0SWnJETRzvQc33Alhhi5SjmFGQ+o5dou4Y1YbYBF50ublighBroOFxpUFX0pgzqDxyF4ez2cFIXmSDASLotAMG5wzJXZSdzgycfN0Ldd9pjX7bxyBHmVNiToDCARU2hsqmK3h91XDURIvkf9Tw+4738z75CWWcow0IE7leafiRpbGDMqMSYgFvX6T5C3hDQQI9+hoSTHZNVP0B0mrtPucQWlCPIUwRe5blXtTMJGdYNACw5jNvTIfHwmf16Ua6H28dDJeKU0+h2ngLaHO1O2Vw4LBdjKEaX2nnfZZwDeKWaOfj69uTfiSe37lFnQIggTr7Vlq0ZE/oxAskO68yoLqXby37VH/kWV++0DGZg+o4twMmJb/x4Vn3oILTHR24RWDhTf5Cd2CfM8K5DKV5F1D+hPRVa5pZfs+DCfy3M18uRqF0qM2nPg49GlIK5AEyJOtrdAvi0eaWDL0kHrZVgooSuXhz1tB/xZ/oA5Qg0JbWYTefVu9WwtDuCL5ZQVxMDW6u/+f9l38YrIkCmMeJ54n+4gBvAPuip/3D+e/5bZ+spDfiekwFpBBaIAvP1TzaZ45flJWkIQU3Fi2pUdco+Fkagt5LWUOQmEDU6EXQ6NmFO8fcUdJYa/kATmapLzDRmoEDs30Qjs+89HSw==
  EOT

  description = "Verified SSH known_hosts entries for Forgejo SSH on port 2222: the LAN name (forgejo.athanor.local) and the in-cluster Service DNS (forgejo-forgejo-ssh.forgejo.svc.cluster.local). Flux fetches via the Service DNS; the LAN name stays for operator use."
}

variable "forgejo_api_token" {
  type        = string
  sensitive   = true
  description = "Forgejo API token used by OpenTofu to manage the Flux deploy key."
}

variable "age_private_key" {
  type        = string
  sensitive   = true
  description = "The SOPS Age private key used for decrypting secrets in the cluster."
}
