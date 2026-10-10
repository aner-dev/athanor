# Secret Rotation Debt — 2026-10-10 runner unblock session

No values in this file, ever. Inventory + procedure only.

| # | Secret | Where it leaked | Rotate procedure | Status |
|---|--------|-----------------|------------------|--------|
| 1 | Forgejo admin password | Pasted in chat + shell history | UI (forgejo_admin settings) → KeePassXC → `bao kv put` full-set on `secret/k8s/forgejo/forgejo` admin_password → ESO resync → verify login | [ ] |
| 2 | `forgejo-db-creds` password | Seen by agent DB queries | CNPG password rotation for `forgejo` role, then app reconnect check (heavier; plan it, do not skip) | [ ] |
| 3 | tea tokens (codeberg + athanor) | Printed by agent `grep` into chat | Regenerate both in UIs → `tea login add` again → KeePassXC | [ ] |
| 4 | Runner UUID/token pairs (chat history) | Pasted during debugging | Dead rows already deleted via API; verify live row id 13 pair was never pasted, else re-register once more | [ ] |
| 5 | Short-lived admin API PAT (`$F_PAT`) | Env only, value never shown | Delete it in UI (purpose done) | [ ] |

Explicitly SAFE (never exposed): Bao root token (only lengths/names handled),
Bao KV runner values currently live (hash-verified, never displayed).
