# GitHub Token Broker — Consumer Inventory

Per `odd/tasks/github-token-broker.md` T5: inventory of consumers that hold
long-lived GitHub credentials, and which the broker replaces.

---

## Current State (2026-10-24)

| Consumer | Current Credential | Replaced by Broker? | Purpose |
|----------|-------------------|---------------------|---------|
| **Human (C1)** | OAuth via `gh auth login` (keyring) | **NO** — human interactive use | External issues, daily CLI |
| **Agent Issue Filer (C1a)** | *Not yet provisioned* | **YES** → `broker --purpose labels` | `gh:issue:new --publish` |
| **Notifications Poller (C3)** | Classic PAT `notifications` scope (OpenBao) | **NO** — C3 is exception | `gh:notify:poll/push` |
| **CI / Renovate** | *None* (CI runs on Forgejo) | **N/A** | — |
| **Release Automation** | *None* (releases on Forgejo) | **FUTURE** → `release-publish` | If GH releases needed |
| **Label Sync** | *None* | **FUTURE** → `labels` | If label sync implemented |
| **Mirror Sync** | *None* (KEDA HTTP mirror) | **FUTURE** → `mirror-sync` | If mirror needs write |

---

## Purpose Table Validation

| Purpose | Max TTL | Current Consumer | Status |
|---------|---------|------------------|--------|
| `repo-metadata` | 15 min | *none* | Available |
| `labels` | 15 min | *C1a (planned)* | Ready for C1a |
| `release-publish` | 30 min | *none* | Available |
| `mirror-sync` | 30 min | *none* | Available |

**Conclusion:** Purpose table covers all current + planned consumers. No additions needed today.

---

## Future Consumers (When They Appear)

When a new consumer needs a long-lived token:

1. **Add row to purpose table** in `odd/tasks/github-token-broker.md` (reviewed change)
2. **Add purpose to broker CLI** in `scripts/gh-harness.sh` (`cmd_token`)
3. **Document consumer** here
4. **Migrate consumer** off long-lived token (T6)

---

## C1a Provisioning (Next Step)

The agent issue-filer credential (C1a) is **planned but not yet provisioned**.
When ready:

1. Create classic PAT with minimal scopes (`repo`, `read:org`) in GitHub UI
2. Store in OpenBao: `github_issue_filer_token` property
3. Update `gh-harness.sh` `AGENT_TOKEN_PROPERTY_C1A`
4. Test: `mise run gh:issue:new -- --publish --repo OWNER/NAME ...`

---

## Verification

- [ ] No consumer holds a long-lived token that the broker could issue instead
- [ ] Purpose table deny-by-default enforced
- [ ] C3 exception documented (notifications scope only)
