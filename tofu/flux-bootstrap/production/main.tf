module "flux_bootstrap" {
  source = "../base"

  environment        = "production"
  bootstrap_revision = var.bootstrap_revision

  forgejo_owner       = var.forgejo_owner
  forgejo_repo        = var.forgejo_repo
  forgejo_known_hosts = var.forgejo_known_hosts

  age_private_key = var.age_private_key

  instance_yaml_path = "${path.module}/../../../clusters/athanor/flux-system/flux-instance.yaml"
}
