# tofu/openbao/base/engines.tf

# ── Secrets Engines ───────────────────────────────────────────────────

# 1. Main KV v2 Engine (Application & Infrastructure Secrets)
resource "vault_mount" "kvv2" {
  path        = "secret"
  type        = "kv"
  options     = { version = "2" }
  description = "Main key-value secret engine for applications and infrastructure"
}


# ── Auth Engines ──────────────────────────────────────────────────────

# 1. Kubernetes Auth Engine (For Pods / ESO)
resource "vault_auth_backend" "kubernetes" {
  type        = "kubernetes"
  path        = "kubernetes"
  description = "Kubernetes service account authentication engine"
}

resource "vault_kubernetes_auth_backend_config" "main" {
  backend                = vault_auth_backend.kubernetes.path
  kubernetes_host        = "https://kubernetes.default.svc.cluster.local:443"
  kubernetes_ca_cert     = "@var/run/secrets/kubernetes.io/serviceaccount/ca.crt"
  token_reviewer_jwt     = "@var/run/secrets/kubernetes.io/serviceaccount/token"
  disable_iss_validation = true
}


# 2. JWT / OIDC Auth Engine (For Authelia humans & Forgejo CI)
resource "vault_auth_backend" "jwt" {
  type        = "jwt"
  path        = "jwt"
  description = "JWT/OIDC authentication engine for humans and CI pipelines"
}
