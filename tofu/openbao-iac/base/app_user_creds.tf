# Enable JWT Auth Engine
resource "vault_auth_backend" "jwt" {
  type        = "jwt"
  path        = "jwt"
  description = "JWT/OIDC authentication engine for humans and CI pipelines"
}

# Human Admin Policy & Authelia Role
resource "vault_policy" "homelab_admin" {
  name   = "homelab-admin"
  policy = <<EOT
path "*" {
  capabilities = ["create", "read", "update", "delete", "list", "sudo"]
}
EOT
}

resource "vault_jwt_auth_backend_role" "authelia_human" {
  backend               = vault_auth_backend.jwt.path
  role_name             = "authelia-human"
  role_type             = "oidc"
  oidc_scopes           = ["openid", "profile", "email", "groups"]
  bound_audiences       = ["openbao-client-id"]
  user_claim            = "preferred_username"
  allowed_redirect_uris = ["https://openbao.yourdomain.com/ui/vault/auth/oidc/oidc/callback"]
  token_policies        = [vault_policy.homelab_admin.name]
  token_ttl             = 28800
}

resource "vault_policy" "ci_deployer" {
  name   = "ci-deployer"
  policy = <<EOT
path "secret/data/ci/*" {
  capabilities = ["read", "list"]
}
EOT
}

resource "vault_jwt_auth_backend_role" "forgejo_ci" {
  backend           = vault_auth_backend.jwt.path
  role_name         = "forgejo-ci"
  role_type         = "jwt"
  bound_audiences   = ["https://openbao.yourdomain.com"]
  user_claim        = "sub"
  bound_claims_type = "string"
  bound_claims = jsonencode({
    repository = "athanor/homelab"
  })
  token_policies = [vault_policy.ci_deployer.name]
  token_ttl      = 3600
}
