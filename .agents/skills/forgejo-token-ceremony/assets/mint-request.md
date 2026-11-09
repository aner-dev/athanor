# Mint request (hand to the human)

`mise run host:mint -- request --account <name> --scope <scope> --purpose
"<track>"` prints this block. Paste its output **verbatim** — do not retype it,
because the nonce must match the arguments the mint will use — then stop and
wait.

```text
Forgejo token mint request
- Account: <account, e.g. renovate-bot>
- Scopes: <exact list, from `request`>
- Purpose: <track>
- Token name: <display name the script derived>
- Delete plan: mise run host:revoke -- --account <account> --id <id printed at mint>
- Nonce: <nonce>
```

Answer: **yes** / **no** / **adjust** (change the scopes and re-run `request`;
the nonce changes with them, so an old yes cannot cover the new request).

There is **no expiry field**: Forgejo has no token TTL (see
`docs/conventions/forgejo-token-lifecycle.md`), so the lifecycle is
mint-use-DELETE, not time-bounded. Never put a date in this block that the API
cannot honour.

Rules for this template: placeholders only, never a real value; the human's yes
is recorded in the driving plan's Log together with this block; the minted value
never comes back into chat.
