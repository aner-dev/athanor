# openbao 
## file management & responsibilites
`infrastructure/tofu/openbao-iac/main.tf` should now only be responsible for:

Mounts: vault_mount (Where the secrets live).

Policies: vault_policy (Who can see what).

Auth Backends: vault_auth_backend (Enabling the K8s login method inside Vault).

Roles: vault_kubernetes_auth_backend_role (Mapping K8s identities to Vault policies).

Everything else stays in YAML for Flux.

## tasks 
- create a CI pipeline or IaC code for all the `bao enable <engine-name>` commands

## Summary Checklist for Future Code

- **Functions (`yamlencode`, `jsonencode`, `md5`)** $\rightarrow$ All inputs must be known at plan time, or the entire output becomes `(known after apply)`.
    
- **String Templates (`<<-EOF`, `"hello ${var}"`)** $\rightarrow$ Static text segments remain known at plan time, allowing string-length assertions to succeed.

