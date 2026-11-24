# X402 payment workflow — receiver, limits and OWS

Scope: Base Sepolia testnet first. This guide does not authorize mainnet funds, a wallet seed, or a real payment. The facilitator is already live in `finance-hub`; this document explains the human-owned inputs and the agent-owned dry run.

## The three different identities

| Item | Who owns it | Where it lives | Purpose |
| --- | --- | --- | --- |
| **Receiver** | Human | `apps/x402-facilitator/testnet/config.toml` | Address that receives USDC when a paid request settles. |
| **Facilitator signer** | Agent ceremony, disposable on testnet | OpenBao `k8s/finance-hub/x402-facilitator-testnet`, property `facilitator_signer_key` | Key that broadcasts/attests settlement on Base Sepolia. |
| **Payer wallet** | Human, phone/Rabby or OWS vault | Rabby Mobile or `~/.ows/` | Wallet that signs the EIP-3009 payment authorization. |

Do not put a seed phrase, private key or mnemonic in chat, git, ConfigMap, OpenBao payload logs or a PR.

## Receiver: what it means and what exists now

`receiver` is the destination address in the facilitator's exact scheme config:

```toml
schemes."eip155:84532".exact.receiver = "0x..."
```

The current testnet receiver is the address derived from the disposable facilitator signer: `0x7F319Eb3E3846f7514a4D82dB07A59F76129dD9e`. That is valid for a testnet loop because there is no real money at stake, but it is **not** the operator's Rabby account.

When the operator creates the Rabby account and provides the public `0x...` address, that address can replace the testnet receiver in an authorized manifest slice. A public address is not a secret; the seed that controls it is.

## Limits: what they mean

`agent-x402` reads two fields from a policy JSON document:

| Field | Unit | Meaning |
| --- | --- | --- |
| `max_value_per_tx` | USDC minor units | Maximum amount for one payment request. |
| `daily_spending_limit` | USDC minor units | Maximum accepted amount in a UTC day. |

USDC has 6 decimals on Base. Therefore:

- `1000000` = 1 USDC.
- `5000000` = 5 USDC.

The committed example is `src/agent-x402/examples/testnet-policy.json`:

```json
{
  "id": "agent-x402-testnet",
  "rules": [],
  "max_value_per_tx": 1000000,
  "daily_spending_limit": 5000000
}
```

These are conservative testnet caps: 1 USDC per payment and 5 USDC per day. `rules` is intentionally empty because the agent does not invent OWS rule semantics. The two caps are enforced before the payment adapter is called; rejected attempts are written to the audit ledger but do not consume the daily budget.

This is an agent-side preflight, not yet a live OWS-enforced cap in the cluster. The real OWS policy must be created with the same fields before real funds move.

## Rabby Mobile workflow (human)

Rabby is installed; account creation remains human-owned:

1. Open Rabby Mobile and create a new wallet/account.
2. Write the recovery phrase offline. Never paste it into chat, git, the cluster or Engram.
3. Verify the backup by reading it back offline.
4. Add Base Sepolia (`84532`) for testnet and Base (`8453`) only when mainnet is explicitly authorized.
5. Copy the public receiving address only after the account exists; that is the value a future slice may use as `receiver`.
6. Connect only policy-capped amounts. Phone signs; the cluster proposes. Waydroid never holds keys.

If “RADI” was intended as another app: the homelab SSOT names Rabby Mobile and Rainbow (read-only). There is no RADI wallet in the repo.

## OWS integration surface

Measured locally with OWS CLI `1.4.3`:

- CLI has `wallet`, `policy`, `key`, `config`, `sign`, `fund`, and `pay`.
- `ows pay request --wallet <WALLET> <URL>` performs an x402 paid request.
- `ows pay discover` queries the Bazaar directory.
- Node SDK `@open-wallet-standard/core@1.4.3` is installed globally. Its exported API includes wallet, policy, key and signing functions; the measured export list has no `pay` function.
- Python SDK `open-wallet-standard` is installed as the `ows` module (v1.4.2), but it was not used for this dry run and no `pay` API was verified there.
- No HTTP API is documented.
- A Rust `ows-pay` crate is referenced in older research but remains unverified; `agent-x402` keeps its `ows-pay` feature compile-guarded and uses a dry-run adapter by default.

Therefore the integration is viable for testnet through the CLI and wallet/policy SDK surface, but a native Rust `ows_pay::pay()` call is not a verified fact.

## Is it 100% free?

No. Separate the layers:

| Layer | Free? |
| --- | --- |
| OWS CLI / Node / Python SDK | Local software; no subscription documented. Python bindings are installed as module `ows`. |
| Wallet creation and signing locally | Free/offline-first. |
| Testnet USDC and gas | Faucet, not a purchase; availability and faucet limits vary. |
| RPC calls | Public endpoints may be free/rate-limited; production RPC can cost money. |
| Mainnet x402 request | Costs USDC plus gas. |
| MoonPay/ramp funding | Can charge fees; not part of testnet dry-run. |

The safe statement is: **local tooling is free; on-chain settlement is not**. For testnet we can prove the flow with faucet assets and no purchase.

## Dry run now

No wallet seed, real address, mainnet asset or paid API call is needed:

```sh
TMPDIR=/var/tmp/agent-x402-next/tmp \
CARGO_TARGET_DIR=/var/tmp/agent-x402-next/target \
AGENT_X402_VAULT_PATH=/var/tmp/agent-x402-next/vault \
AGENT_X402_WALLET=dry-run-wallet \
AGENT_X402_POLICY_FILE=src/agent-x402/examples/testnet-policy.json \
AGENT_X402_AUDIT_PATH=/var/tmp/agent-x402-next/audit.jsonl \
AGENT_X402_URL='https://api.example.test/data?page=1' \
AGENT_X402_AMOUNT=100000 \
AGENT_X402_NETWORK=eip155:84532 \
AGENT_X402_ASSET=USDC \
cargo run --manifest-path src/agent-x402/Cargo.toml
```

The adapter emits a dry-run transaction hash and moves no funds. With the exact environment shown above, the observed result was `status=dry_run tx_hash=dry-run:9b2173833d20e915`; the hash is an FNV-1a fingerprint of the NUL-joined vault path, wallet name, URL, network, asset and amount, so changing any input changes it. This proves policy parsing, limit enforcement, audit writes and redaction behavior; it does not prove an on-chain settlement.

## Mainnet gate

Mainnet requires explicit human decisions:

- real receiver address from the operator's wallet,
- real payer wallet and funded gas,
- real OWS policy with the same caps,
- verified payment adapter,
- independent review of any on-chain settlement logic.

No mainnet action is authorized by this guide.
