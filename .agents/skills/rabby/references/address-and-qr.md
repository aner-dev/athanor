# Copy address, QR and receiver

## What "Copy" and the QR encode

In Rabby Mobile, "Copy" on a receiving/account screen puts the account's public
receiving address into the clipboard as text. The receiving QR is another
encoding of that same public destination (sometimes as a payment URI containing
the address). Both are safe to share with a payer. Neither is a secret.

Distinguish the **receiving QR** from any backup/recovery QR: the latter encodes
the seed or mnemonic and must never be shown, copied or sent.

Official documentation is sparse on the exact UI wording and URI format, so
treat "same public destination" as a local operating interpretation, not a
quoted upstream promise. The human verifies the prefix/suffix in the app before
pasting the address into a config.

## EVM address shape

- `0x` followed by 40 hex characters (42 characters total), case-insensitive; mixed-case checksum is a nicety, not a different address.
- The same address can exist on multiple EVM chains; the chain (Base `8453` or Base Sepolia `84532`) must be stated separately.
- Never shorten an address in a config, and never infer a missing address from a QR image alone.

## Receiver is a destination, not an alias

`receiver` is the public address that receives funds when a paid request
settles. It is analogous to MercadoPago only in the narrow sense of "where money
should arrive". It is **not** an alias, username, account name or identity
claim, and it is not a secret.

Local workflow: the x402 testnet receiver is a derived disposable address in
the facilitator config, not the operator's Rabby account. When the operator
supplies a public Rabby address, an authorized manifest slice may replace it.
A public address is safe to commit as configuration data; the seed controlling
it is not.

## Local pointers

- `../SKILL.md` — hard rules and gates.
- `docs/guides/x402-payment-workflow.md` — receiver config and public/secret split.
- `docs/personal/personal-finance-infra.md` — receiver is a destination, not a secret.
- `docs/research/rabby-vendored-context.md` — evidence and unknowns.
- `sources.md` — external source URLs and caveats.
