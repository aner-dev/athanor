variable "apps_config" {
  description = "Map of apps and their environments. Overridden by environment-specific module calls."
  type = map(object({
    ns   = string
    envs = list(string)
  }))

  # Standard 'Safe-by-Default' values
  default = {
    "external-secrets" = {
      ns   = "external-secrets",
      envs = ["production"]
    }
  }
}

variable "openbao_addr" {
  type    = string
  default = "http://openbao.openbao.svc.cluster.local:8200"
}



variable "linkding_admin_password" {
  type      = string
  sensitive = true
}

variable "forgejo_admin_password" {
  type      = string
  sensitive = true
}


#NOTE: ask AI where this should go 
# Example configuration inside your base module (e.g., base/secrets.tf)
resource "openbao_generic_secret" "linkding" {
  path = "secret/data/linkding"
  data_json = jsonencode({
    admin_password = var.linkding_admin_password
  })
}
