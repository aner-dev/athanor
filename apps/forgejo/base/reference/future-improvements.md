# valkey (cache database)
Forgejo defaults to ADAPTER: memory (or twoqueue), which stores transient cache data directly inside the Forgejo container's RAM.

Phase 1 (Right now - Pre-Valkey): You don't need to write any cache keys in your ConfigMap. The default in-memory cache handles a single-instance homelab smoothly.

Phase 2 (Post-Valkey Deployment): Once your Valkey pod/cluster is running (e.g., at valkey.database.svc.cluster.local:6379), you will switch the adapter to offload memory consumption and maintain cache persistence across Forgejo restarts.


```yaml
# -----------------------------------------------------------------------
  # Cache Engine (Valkey Integration - Post Deployment)
  # -----------------------------------------------------------------------
  FORGEJO__cache__ADAPTER: "redis"
  FORGEJO__cache__HOST: "redis://:YOUR_PASSWORD@valkey.database.svc.cluster.local:6379/0?pool_size=100&idle_timeout=180s"
  FORGEJO__cache__ITEM_TTL: "16h"

  # Commit Tree Cache Tuning (Speed up directory rendering in large repos)
  FORGEJO__cache_last_commit__ITEM_TTL: "8760h"
  FORGEJO__cache_last_commit__COMMITS_COUNT: "100" # Lowered from 1000 for faster homelab rendering
```
# stalwart deplyoment (self-hosted e-mail server)
## `configmap-forgejo.yaml` changes 
```yaml
# -----------------------------------------------------------------------
  # Mailer Engine (Stalwart SMTP Integration)
  # -----------------------------------------------------------------------
  FORGEJO__mailer__ENABLED: "true"
  FORGEJO__mailer__PROTOCOL: "smtp+starttls"
  FORGEJO__mailer__SMTP_ADDR: "stalwart-service.mail-system.svc.cluster.local"
  FORGEJO__mailer__SMTP_PORT: "587"
  FORGEJO__mailer__FROM: "Forgejo <git-notifications@yourdomain.dev>"
  FORGEJO__mailer__USER: "git-notifications@yourdomain.dev"
  # Injected securely via secret reference (file mounted into pod):
  FORGEJO__mailer__PASSWD_URI: "file:/etc/forgejo/secrets/stalwart_smtp_password"

  # -----------------------------------------------------------------------
  # Incoming Email (Reply to Issues via Email)
  # -----------------------------------------------------------------------
  FORGEJO__email_incoming__ENABLED: "true"
  FORGEJO__email_incoming__REPLY_TO_ADDRESS: "incoming+%{token}@yourdomain.dev"
  FORGEJO__email_incoming__HOST: "stalwart-service.mail-system.svc.cluster.local"
  FORGEJO__email_incoming__PORT: "993"
  FORGEJO__email_incoming__USE_TLS: "true"
  FORGEJO__email_incoming__USERNAME: "incoming@yourdomain.dev"
  FORGEJO__email_incoming__PASSWORD_URI: "file:/etc/forgejo/secrets/stalwart_imap_password"
```
## `HelmRelease` changes
- see -> [`mailer` configuration reference | Forgejo coinfguration cheat sheet](https://forgejo.org/docs/latest/admin/config-cheat-sheet/#mailer)
```yaml
# Forgejo HelmRelease snippet for Stalwart integration
gitea:
  config:
    mailer:
      ENABLED: true
      FROM: "Forgejo <git-notifications@yourdomain.com>"
      PROTOCOL: "smtp+starttls" # or "smtps" on port 465 depending on Stalwart config
      SMTP_ADDR: "stalwart-mail.mail-system.svc.cluster.local"
      SMTP_PORT: "587"
      USER: "git-notifications@yourdomain.com"
      
  # Pull the SMTP password safely from a K8s secret
  additionalConfigFromEnvs:
    - name: FORGEJO__MAILER__PASSWD
      valueFrom:
        secretKeyRef:
          name: stalwart-smtp-credentials
          key: password
```
