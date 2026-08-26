# tofu/openbao-iac/base/pki.tf

# ── 1. Enable PKI Engine Mounts ────────────────────────────────────────

resource "vault_mount" "pki_root" {
  path        = "pki_root"
  type        = "pki"
  description = "Athanor Root Certificate Authority"

  default_lease_ttl_seconds = 315360000 # 10 Years
  max_lease_ttl_seconds     = 315360000
}

resource "vault_mount" "pki_int" {
  path        = "pki_int"
  type        = "pki"
  description = "Athanor Intermediate Certificate Authority"

  default_lease_ttl_seconds = 78840000 # ~2.5 Years
  max_lease_ttl_seconds     = 78840000
}

# ── 2. Generate Self-Signed Root CA ────────────────────────────────────

resource "vault_pki_secret_backend_root_cert" "root_ca" {
  backend              = vault_mount.pki_root.path
  type                 = "internal"
  common_name          = "Athanor Homelab Root CA"
  ttl                  = "315360000" # 10 Years
  format               = "pem"
  key_type             = "ec"
  key_bits             = 256
  exclude_cn_from_sans = true
}

# ── 3. Generate Intermediate CA CSR ───────────────────────────────────

resource "vault_pki_secret_backend_intermediate_cert_request" "int_csr" {
  backend     = vault_mount.pki_int.path
  type        = "internal"
  common_name = "Athanor Homelab Intermediate CA"
  key_type    = "ec"
  key_bits    = 256
}

# ── 4. Sign Intermediate CSR & Import Signed Cert Chain ────────────────

resource "vault_pki_secret_backend_root_sign_intermediate" "signed_int_cert" {
  backend              = vault_mount.pki_root.path
  csr                  = vault_pki_secret_backend_intermediate_cert_request.int_csr.csr
  common_name          = "Athanor Homelab Intermediate CA"
  ttl                  = "78840000" # ~2.5 Years
  format               = "pem_bundle"
  exclude_cn_from_sans = true
}

resource "vault_pki_secret_backend_intermediate_set_signed" "int_signed" {
  backend     = vault_mount.pki_int.path
  certificate = format("%s\n%s", trimspace(vault_pki_secret_backend_root_sign_intermediate.signed_int_cert.certificate), trimspace(vault_pki_secret_backend_root_sign_intermediate.signed_int_cert.issuing_ca))
}

# ── 4.1. Name the Imported Issuer for Operational Clarity ─────────────

resource "vault_pki_secret_backend_issuer" "int_issuer" {
  backend     = vault_mount.pki_int.path
  issuer_ref  = vault_pki_secret_backend_intermediate_set_signed.int_signed.imported_issuers[0]
  issuer_name = "athanor-intermediate-ca"
}


# ── 5. Configure Distribution URLs & Issuance Roles ───────────────────

resource "vault_pki_secret_backend_config_urls" "config_urls" {
  backend                 = vault_mount.pki_int.path
  issuing_certificates    = ["${var.openbao_addr}/v1/${vault_mount.pki_int.path}/ca"]
  crl_distribution_points = ["${var.openbao_addr}/v1/${vault_mount.pki_int.path}/crl"]

  depends_on = [vault_pki_secret_backend_intermediate_set_signed.int_signed]
}

resource "vault_pki_secret_backend_role" "athanor_domain" {
  backend             = vault_mount.pki_int.path
  name                = "athanor-dot-local"
  ttl                 = "86400"   # 24 Hours
  max_ttl             = "2592000" # 30 Days
  key_type            = "ec"
  key_bits            = 256
  allow_subdomains    = true
  allowed_domains     = ["athanor.local", "svc.cluster.local"]
  allow_bare_domains  = true  # Allows "athanor.local" apex domain
  allow_glob_domains  = true  # Required for "*.athanor.local" wildcards
  require_cn          = false # Allows SAN-only cert requests without CN
  use_csr_common_name = true
  use_csr_sans        = true
  no_store            = true # Prevents Raft storage bloat

  depends_on = [vault_pki_secret_backend_intermediate_set_signed.int_signed]
}

resource "vault_pki_secret_backend_role" "cilium_subsystem" {
  backend             = vault_mount.pki_int.path
  name                = "cilium-hubble-pki"
  ttl                 = "86400"   # 24 Hours
  max_ttl             = "2592000" # 30 Days
  key_type            = "any"     # Allows RSA for Cilium's default templates & ECDSA if updated upstream
  allow_subdomains    = true
  allowed_domains     = ["cilium.io"]
  allow_bare_domains  = true
  allow_glob_domains  = true
  require_cn          = false
  use_csr_common_name = true
  use_csr_sans        = true
  no_store            = true

  depends_on = [vault_pki_secret_backend_intermediate_set_signed.int_signed]
}

resource "vault_pki_secret_backend_role" "k8s_webhooks" {
  backend             = vault_mount.pki_int.path
  name                = "k8s-webhooks"
  ttl                 = "86400"   # 24 Hours
  max_ttl             = "2592000" # 30 Days
  key_type            = "any"     # Allows both RSA and ECDSA key types
  allow_subdomains    = true
  allow_any_name      = true
  allowed_domains     = ["svc", "svc.cluster.local", "external-secrets"]
  allow_bare_domains  = true
  require_cn          = false
  use_csr_common_name = true
  use_csr_sans        = true
  no_store            = true

  depends_on = [vault_pki_secret_backend_intermediate_set_signed.int_signed]
}


# ── 6. Bind K8s Policy & Auth Role for cert-manager ──────────────────

locals {
  pki_policy_hcl = <<-EOT
    # ── Signing & Issuance Paths ──
    path "${vault_mount.pki_int.path}/issue/${vault_pki_secret_backend_role.athanor_domain.name}" {
      capabilities = ["create", "update"]
    }
    path "${vault_mount.pki_int.path}/sign/${vault_pki_secret_backend_role.athanor_domain.name}" {
      capabilities = ["create", "update"]
    }
    path "${vault_mount.pki_int.path}/issue/${vault_pki_secret_backend_role.cilium_subsystem.name}" {
      capabilities = ["create", "update"]
    }
    path "${vault_mount.pki_int.path}/sign/${vault_pki_secret_backend_role.cilium_subsystem.name}" {
      capabilities = ["create", "update"]
    }
    path "${vault_mount.pki_int.path}/issue/${vault_pki_secret_backend_role.k8s_webhooks.name}" {
      capabilities = ["create", "update"]
    }
    path "${vault_mount.pki_int.path}/sign/${vault_pki_secret_backend_role.k8s_webhooks.name}" {
      capabilities = ["create", "update"]
    }

    # ── Metadata & CA Discovery Paths ──
    path "${vault_mount.pki_int.path}/issuer/*" {
      capabilities = ["read"]
    }
    path "${vault_mount.pki_int.path}/issuer/default" {
      capabilities = ["read"]
    }
    path "${vault_mount.pki_int.path}/ca" {
      capabilities = ["read"]
    }
    path "${vault_mount.pki_int.path}/ca_chain" {
      capabilities = ["read"]
    }
    path "${vault_mount.pki_int.path}/certs" {
      capabilities = ["list"]
    }
    path "${vault_mount.pki_int.path}/cert/*" {
      capabilities = ["read"]
    }
  EOT
}


resource "vault_policy" "cert_manager" {
  name   = "cert-manager-pki"
  policy = local.pki_policy_hcl
}

resource "vault_kubernetes_auth_backend_role" "cert_manager" {
  backend                          = vault_auth_backend.kubernetes.path
  role_name                        = "cert-manager"
  bound_service_account_names      = ["cert-manager"]
  bound_service_account_namespaces = ["cert-manager"]
  token_policies                   = [vault_policy.cert_manager.name]
  token_ttl                        = 3600
  alias_name_source                = "serviceaccount_name"
}
