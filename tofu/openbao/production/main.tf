# tofu/openbao/production/main.tf

module "base" {
  source = "../base"

  providers = {
    vault = vault
  }

  openbao_addr = var.openbao_addr
}
