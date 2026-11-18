# GitHub Token Broker — Audit & Revocation Runbook

Operational companion to `docs/conventions/github-cli-standard.md` and
`odd/tasks/github-token-broker.md`. This document covers auditing issued
tokens and revoking credentials.

---

## Audit Trail

Every broker issuance writes exactly one audit line to stderr (captured by
the task runner, never to disk by the broker itself):

```
gh-harness: broker issuance — purpose=repo-metadata ttl=10min app_id=5448502 installation_id=174645083 token_sha256=a1b2c3d4e5f67890
```

### Fields

| Field | Meaning |
|-------|---------|
| `purpose` | One of: `repo-metadata`, `labels`, `release-publish`, `mirror-sync` |
| `ttl` | Requested TTL in minutes (capped per purpose table) |
| `app_id` | GitHub App numeric ID |
| `installation_id` | Installation numeric ID |
| `token_sha256` | First 16 hex chars of SHA-256(token) — **never the token value** |

### Querying Audit Log

```bash
# From mise task output (last N runs):
mise run gh:token -- --purpose repo-metadata 2>&1 | grep "broker issuance"

# From shell history (if run interactively):
history | grep "gh:token" | tail -20
```

---

## Revocation

### Revoke a Single Issued Token

Installation tokens are **self-expiring** (TTL ≤ 30 min). To revoke immediately:

```bash
# 1. Identify the token by its SHA-256 prefix from audit log
# 2. Delete the installation token via GitHub API (requires App JWT)
# One unlock per shell: the harness adopts the live 6h session child.
# Never inline `secret-tool lookup` per command (one Allow per command).
eval "$(mise run bao:auth)"
scripts/gh-harness.sh --credential broker run api \
  -X DELETE "/app/installations/174645083/tokens/<TOKEN_ID>"
```

> **Note:** GitHub does not support revoking by token value directly. You need the
> token ID from the creation response (not logged). In practice, wait for TTL
> expiry (max 30 min) — the blast radius is bounded by design.

### Revoke the Root Credential (GitHub App Private Key)

**Emergency only** — if the private key is compromised:

1. **Go to GitHub App settings** → `https://github.com/settings/apps/athanor-gh-harness`
2. **"Regenerate private key"** — immediately invalidates all JWTs signed with old key
3. **Update OpenBao** with the new PEM:
   ```bash
   # One unlock per shell — never `secret-tool` inline per command.
   eval "$(mise run bao:auth)"
   bao kv put -mount=secret secret/data/host/agent/gh \
     github_app_private_key=@new-key.pem \
     github_app_id=5448502 \
     github_app_installation_id=174645083
   ```

   (Human or agent: one `eval "$(mise run bao:auth)"` per shell, then run
   the `bao` / harness commands in that same shell. Never `secret-tool`
   inline per command — each inline lookup is a new KeePassXC Allow.)
4. **Shred the new PEM locally** immediately after.

5. **Verify broker works**:
   ```bash
   mise run gh:token -- --purpose repo-metadata
   ```

### Revoke Installation (Nuclear)

If the installation itself is compromised:

1. **Uninstall the App** from `@aner-dev` in GitHub UI
2. **Reinstall** → new `installation_id`
3. **Update OpenBao** with new installation_id
4. **Rotate private key** (same as above)

---

## Verification Checklist

- [ ] Audit log shows only expected purposes
- [ ] No token values in logs / transcripts / Engram
- [ ] TTL caps respected per purpose table
- [ ] Unknown purposes rejected (exit 2)
- [ ] Root key never appears in logs / argv / commits

---

## Incident Response

| Severity | Trigger | Action |
|----------|---------|--------|
| Low | Unexpected purpose in audit | Review consumer, update purpose table if valid |
| Medium | Token used beyond TTL | Check consumer clock skew, investigate |
| High | Private key exposure suspected | Rotate private key immediately (see above) |
| Critical | Installation compromise | Uninstall + reinstall App, rotate key |
