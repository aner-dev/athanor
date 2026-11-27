# tofu/openbao-iac/base/policies.tf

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

  # Refined ESO policy restricted to k8s path
  eso_policy_hcl = <<-EOT
    path "${vault_mount.kvv2.path}/data/k8s/*" {
      capabilities = ["read"]
    }
    path "${vault_mount.kvv2.path}/metadata/k8s/*" {
      capabilities = ["list", "read"]
    }
  EOT

  backup_policy_hcl = <<-EOT
    path "sys/storage/raft/snapshot" {
      capabilities = ["read"]
    }
  EOT

  # The one policy a cached session child may carry
  # (scripts/bao-session.sh, docs/conventions/host-credential-standard.md §4/§6).
  # It is deliberately the narrowest useful grant: read the host-plane agent
  # records (`bao read secret/data/host/agent/<name>`) and list their metadata.
  # No `sudo`, no write anywhere, no `k8s/*` payload path, no `sys/*` — a lane
  # that writes still needs the root token of the authorized pop-up, so a 6h
  # child can never become a provisioning credential. Same shape as
  # external-secrets-read, scoped to one subtree.
  agent_session_reader_policy_hcl = <<-EOT
    path "${vault_mount.kvv2.path}/data/host/agent/*" {
      capabilities = ["read"]
    }
    path "${vault_mount.kvv2.path}/metadata/host/agent/*" {
      capabilities = ["list", "read"]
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
  name   = "external-secrets-read"
  policy = local.eso_policy_hcl
}

resource "vault_policy" "backup_executor" {
  name   = "backup-executor-policy"
  policy = local.backup_policy_hcl
}

# Consumed by scripts/bao-session.sh (`bao token create -policy=agent-session-reader`).
# The name is load-bearing: the script asserts the child reports it back in
# auth/token/lookup-self before caching, so a rename here must land there too.
resource "vault_policy" "agent_session_reader" {
  name   = "agent-session-reader"
  policy = local.agent_session_reader_policy_hcl
}
