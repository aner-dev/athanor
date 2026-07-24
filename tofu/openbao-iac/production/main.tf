# tofu/openbao/production/main.tf

module "base" {
  source = "../base"

  gitea_repository_name = "athanor"
}

