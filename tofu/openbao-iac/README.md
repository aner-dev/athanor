# engines
- I don't need PostgreSQL engine because I'll handle psql databases security through `cloudnative-pg` CRDs 
  - `Database`& `DatabaseRole`
- I don't need `kubernetes secrets engine`
  - it is to make openbao a `"kubernetes ServiceAccount tokens` factory
  - I don't need that.
  - it is needded in non-GitOps environments.
### LDAP engine 
- I don't need it; it is not suitable nor interesting to deploy in a homelab 

| Environment | Uses LDAP? | Purpose / Reason |
| :--- | :--- | :--- |
| **Corporate IT & Enterprise Banks** | **YES** | Managing 10,000+ employee logins across Windows domain controllers, VPNs, and legacy systems. |
| **Traditional University Networks** | **YES** | Central student/faculty authentication across library PCs, campus Wi-Fi, and portals. |
| **Kubernetes / GitOps Homelab (`athanor`)** | **NO** | Replaced by K8s native ServiceAccounts, OIDC (Keycloak/Authelia), and ESO secret sync. |


#### When IS an LDAP Server Worth It in a Homelab?

There are only two scenarios where running an LDAP server (or an IdP with an embedded LDAP interface like Authentik) makes sense long-term:

1. **Integrating Legacy Self-Hosted Apps:** Some older self-hosted tools or self-hosted network hardware (like enterprise switches, older NAS firmware, or legacy wikis) do not support OIDC—they _only_ support LDAP authentication.
    
2. **Linux PAM / SSH Centralization:** If you want a single password to log into physical Linux bare-metal hosts via SSH or console (using `pam_ldap` or `sssd`), LDAP is still the native protocol for Linux host-level user management.


