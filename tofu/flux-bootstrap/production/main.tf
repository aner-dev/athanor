module "flux_bootstrap" {
  source = "../base"

  environment        = "production"
  bootstrap_revision = var.bootstrap_revision
  known_hosts        = var.known_hosts
  codeberg_repo_id   = var.codeberg_repo_id
  age_private_key    = var.age_private_key

  # Paths computed relative to the execution root (production/)
  instance_yaml_path = "${path.module}/../../../clusters/athanor/flux-system/flux-instance.yaml"
}
