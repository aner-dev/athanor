# OWS boundary: CLI, policy and where Rabby fits

## CLI surface measured locally (OWS CLI 1.4.3)

Commands present: `wallet`, `policy`, `key`, `config`, `sign`, `fund`, `pay`.

- `ows pay request --wallet <WALLET> <URL>` performs an x402 paid request.
- `ows pay discover` queries the Bazaar directory.

`<WALLET>` is the **name of a wallet in the OWS vault**, not the Rabby app, not
a phone account, and not a seed phrase. Do not pass "Rabby", a QR payload or an
address as that argument. Node SDK `@open-wallet-standard/core@1.4.3` exports
wallet/policy/key/sign functions but no `pay`; Python `ows` (1.4.2) is installed
but its pay API was not verified; no HTTP API is documented. A Rust `ows-pay`
call remains unverified, so `agent-x402` keeps it compile-guarded and defaults
to a dry-run adapter.

## Policy caps

`agent-x402` reads USDC minor units (6 decimals) before calling any adapter:

- `max_value_per_tx=1000000` = 1 USDC per payment.
- `daily_spending_limit=5000000` = 5 USDC per UTC day.

Rejected attempts are audited but do not consume the daily budget. These are
agent-side preflight caps; a matching OWS policy must exist before real funds
move. Mainnet additionally needs explicit human decisions (receiver, funded
payer wallet, verified adapter, reviewed settlement logic).

## Where Rabby is involved

- Phone/Rabby is human approval and custody; the cluster proposes, the phone disposes above cap.
- A public Rabby address may be the `receiver` destination.
- Rabby seed import into OWS is **not authorized**. OWS vault keys are a separate domain; never bridge them by copying a seed, mnemonic or private key.

## Local pointers

- `../SKILL.md` — hard rule for `--wallet` and seed import.
- `docs/guides/x402-payment-workflow.md` — measured CLI surface and dry run.
- `docs/research/x402-ows-integration.md` — older research; claims there are not all verified.
- `docs/personal/personal-finance-infra.md` — OWS ↔ phone doctrine.
- `sources.md` — source URLs and caveats.
