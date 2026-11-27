# Rabby Mobile setup and approval (human custody)

Rabby and Ravi are the same app in this project. The phone is the custody layer:
the human creates/imports, backs up, reviews and signs. The agent may explain
and prepare; it never holds, types, pastes or stores a key.

## Create or import

- **Create**: human opens Rabby Mobile and creates a new wallet/account. No agent-generated phrase, no remote "recovery help".
- **Import**: only if the human already controls an existing backup and explicitly chooses to restore it in Rabby Mobile. Import is a human action on the phone.
- Importing a Rabby seed into OWS is **not authorized**; the OWS vault and the phone are separate custody domains.

## Offline backup

Write the recovery phrase offline and verify it by reading it back offline.
Never put it in chat, git, a ConfigMap, Engram, the cluster, a screenshot, a
clipboard or a note app. If a request needs the phrase, stop and say the backup
stays offline and human-owned.

## Base networks

- Base mainnet: chain ID `8453`.
- Base Sepolia testnet: chain ID `84532`.

Testnet first. Mainnet is a named human decision; do not authorize real funds
or add an unverified RPC just because a task mentions "Base". Confirm the chain
ID shown in the app before approving anything.

## dApp approval and phishing

The human reads the origin, chain, requested permissions and amount on the
phone screen. Approve only policy-capped amounts; the cluster proposes, the
phone signs. Unknown origins, blank/unlimited allowances and "connect to
continue" pressure are stop signals. No website, support chat or agent gets a
seed phrase to "fix" a connection.

## Local pointers

- `../SKILL.md` — activation contract and hard rules.
- `docs/guides/x402-payment-workflow.md` — Rabby Mobile workflow and caps.
- `docs/personal/personal-finance-infra.md` — phone/Waydroid custody doctrine.
- `docs/research/rabby-vendored-context.md` — curated context and unknowns.
- `sources.md` — external source URLs, retrieval date, caveats.
