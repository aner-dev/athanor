# tofu/openbao/production/variables.tf
variable "openbao_addr" {
  type        = string
  description = "The URL for the OpenBao server"
  # You can keep the default in base, but declaring it here allows 
  # you to override it in production/terraform.tfvars if needed.
}


variable "codeberg_token" {
  type        = string
  sensitive   = true
  description = "Personal access token generated via Codeberg settings."
}

