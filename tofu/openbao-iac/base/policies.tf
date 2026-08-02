# tofu/openbao-iac/base/policies.tf

# ── Local Policy Templates ────────────────────────────────────────────
locals {
  homelab_admin_policy_hcl = <<-EOT
    path "*" {
      capabilities = ["create", "read", "update", "delete", "list", "sudo"]
    }
  EOT

  ci_deployer_policy_hcl = <<-EOT
    path "${vault_mount.kvv2.path}/data/ci/*" {
      capabilities = ["read", "list"]
    }
  EOT

  eso_policy_hcl = <<-EOT
    path "${vault_mount.kvv2.path}/data/*" {
      capabilities = ["read"]
    }
    path "${vault_mount.kvv2.path}/metadata/*" {
      capabilities = ["list", "read"]
    }
  EOT

  backup_policy_hcl = <<-EOT
    path "sys/storage/raft/snapshot" {
      capabilities = ["read"]
    }
  EOT
}

# ── Explicit Policy Resources ─────────────────────────────────────────

resource "vault_policy" "homelab_admin" {
  name   = "homelab-admin"
  policy = local.homelab_admin_policy_hcl
}

resource "vault_policy" "ci_deployer" {
  name   = "ci-deployer"
  policy = local.ci_deployer_policy_hcl
}

resource "vault_policy" "external_secrets" {
  name   = "external-secrets-policy"
  policy = local.eso_policy_hcl
}

resource "vault_policy" "backup_executor" {
  name   = "backup-executor-policy"
  policy = local.backup_policy_hcl
}
