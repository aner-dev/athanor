# tofu/openbao/production/main.tf

module "base" {
  source = "../base"

  openbao_addr            = var.openbao_addr
  linkding_admin_password = random_password.app_credentials["linkding"].result

  forgejo_admin_password = random_password.app_credentials["forgejo"].result
}
