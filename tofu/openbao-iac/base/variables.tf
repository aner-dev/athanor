# tofu/openbao/base/variables.tf

variable "apps_config" {
  description = "Map of apps and their environments. Overridden by environment-specific module calls."
  type = map(object({
    ns   = string
    envs = list(string)
  }))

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


variable "gitea_repository_name" {
  type        = string
  description = "The name of the target GitOps bootstrap repository."
}
