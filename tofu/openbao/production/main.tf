# tofu/openbao/production/main.tf

module "base" {
  source = "../base"

  providers = {
    vault = vault
  }

  openbao_addr          = var.openbao_addr
  gitea_repository_name = "athanor"
  app_secrets           = var.app_secrets
}
