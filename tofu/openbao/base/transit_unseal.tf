# tofu/openbao-iac/base/transit_unseal.tf

# tofu/openbao-iac/base/transit_unseal.tf

# ── 1. Mount Transit Secret Engine ─────────────────────────────────────
resource "vault_mount" "transit_unseal" {
  provider    = vault.transit_server
  path        = "transit"
  type        = "transit"
  description = "Auto-unseal key engine for Main OpenBao"
}

# ── 2. Create Key Encryption Key (KEK) ─────────────────────────────────
resource "vault_transit_secret_backend_key" "autounseal_key" {
  provider         = vault.transit_server
  backend          = vault_mount.transit_unseal.path
  name             = "autounseal-key"
  deletion_allowed = false
}

# ── 3. Policy for Auto-Unseal Capabilities ─────────────────────────────
resource "vault_policy" "autounseal" {
  provider = vault.transit_server
  name     = "autounseal-policy"

  policy = <<-EOT
    path "transit/encrypt/autounseal-key" {
      capabilities = ["update"]
    }
    path "transit/decrypt/autounseal-key" {
      capabilities = ["update"]
    }
  EOT
}

# ── 4. Issue Orphan Token for Main OpenBao ────────────────────────────
resource "vault_token" "autounseal_token" {
  provider  = vault.transit_server
  policies  = [vault_policy.autounseal.name]
  no_parent = true
  renewable = true
  ttl       = "720h"
}

# ── 5. Write Token Directly to Kubernetes Secret ─────────────────────
resource "kubernetes_secret" "openbao_transit_token" {
  metadata {
    name      = "openbao-transit-token"
    namespace = "openbao"
  }

  data = {
    token = vault_token.autounseal_token.client_token
  }

  type = "Opaque"
}
