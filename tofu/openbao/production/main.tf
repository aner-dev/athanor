# tofu/openbao/production/main.tf

module "base" {
  source = "../base"

  providers = {
    vault                = vault
    vault.transit_server = vault.transit_server
  }

  openbao_addr          = var.openbao_addr
  gitea_repository_name = "athanor"
  app_secrets           = var.app_secrets
  transit_openbao_addr  = var.transit_openbao_addr
  transit_root_token    = var.transit_root_token
}
