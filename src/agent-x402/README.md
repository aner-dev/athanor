# agent-x402

Testnet-only outbound x402 payment client for the homelab (T7/S7). This is a
code slice only: no deployment manifests, image digest, resource requests, or
live cluster behavior are claimed here. It is not deployable until the normal
`src/` exit contract is satisfied in a separate, authorized slice.

## Behavior

- Reads OWS vault metadata (`vault_path`, wallet **name**) and an OWS-style
  policy document. It never opens wallet files, reads a mnemonic/private key,
  or accepts an RPC credential.
- Checks `max_value_per_tx` and `daily_spending_limit` before the payment
  adapter is called. A rejected attempt is audited and no adapter call occurs.
- Rejects non-testnet CAIP-2 networks; mainnet is disabled in this slice.
- Writes append-only JSONL audit records with `timestamp`, redacted `url`,
  `amount`, `asset`, `network`, `wallet`, `policy_id`, `status`, and `tx_hash`.
- Sends all payment attempts through the `PaymentAdapter` trait. The only
  enabled backend is `DryRunAdapter`, which makes no network or wallet call and
  moves no funds.

Amounts are integer minor units of the asset (for USDC: 1 unit = 10^-6 USDC).
No floating-point money arithmetic is used.

## OWS payment API evidence / blocked dependency

The research document
`docs/research/x402-ows-integration.md` claims a Rust `ows-pay` crate with
`ows_pay::pay()`, `WalletAccess`, and `ows-pay = "1.4"`. That claim could not be
verified from available crate metadata:

- The resolved OWS skill at
  `/home/aner/.config/opencode/skills/ows/SKILL.md` describes the product as
  "Available as **CLI**, **Node.js SDK** ..., and **Python SDK**" and documents
  `ows pay request` plus Node/Python `createPolicy` APIs. It documents no Rust
  crate or Rust payment function.
- `/home/aner/.config/opencode/skills/ows/references/node.md` and
  `references/python.md` likewise contain no `ows-pay` Rust API.
- The copied facilitator crate `src/x402-facilitator/Cargo.toml` declares only
  `x402-*` crates; it contains no `ows-pay`, `ows-lib`, or `ows-core` dependency
  or lockfile metadata.
- No network lookup, dependency install, or unverified API reconstruction was
  authorized.

Therefore the `ows-pay` Cargo feature is a deliberate compile-time guard.
Building with it enabled fails with a `compile_error!` that names this gap.
The default `dry-run` feature is the only supported backend. No wallet seed,
funds, RPC credential, or mainnet address is invented.

## Inputs

| Environment variable | Meaning |
|---|---|
| `AGENT_X402_VAULT_PATH` | Existing OWS vault directory; path metadata only |
| `AGENT_X402_WALLET` | OWS wallet name, not a secret value |
| `AGENT_X402_POLICY_FILE` | JSON policy file containing the two limit fields |
| `AGENT_X402_AUDIT_PATH` | Path to the append-only JSONL audit file |
| `AGENT_X402_URL` | HTTP(S) URL for the request |
| `AGENT_X402_AMOUNT` | Integer amount in minor units |
| `AGENT_X402_NETWORK` | CAIP-2 testnet id (default `eip155:84532`) |
| `AGENT_X402_ASSET` | Asset label (default `USDC`) |

Policy document shape:

```json
{
  "id": "agent-x402-testnet",
  "rules": [],
  "max_value_per_tx": 1000000,
  "daily_spending_limit": 5000000
}
```

Only `id`, `max_value_per_tx`, and `daily_spending_limit` are read. Other
policy rules are left to OWS; no rule semantics are invented.

Allowed testnets: `eip155:84532` (Base Sepolia), `eip155:11155111` (Ethereum
Sepolia), `eip155:80002` (Polygon Amoy), and `eip155:421614` (Arbitrum Sepolia).

## Audit and limit semantics

Each accepted attempt writes a `pending` record before the adapter call and a
terminal record (`dry_run`, `settled`, or `payment_failed`) afterwards. A
policy rejection writes one `rejected_policy` record. Accepted attempts count
toward the UTC daily limit on restart; rejected attempts do not. URL userinfo
is dropped and query keys containing token/key/secret/auth/signature-like
markers are replaced with `redacted`.

## Build and test

```sh
TMPDIR=/var/tmp/agent-x402-tmp CARGO_TARGET_DIR=/var/tmp/agent-x402-target \
  cargo test --manifest-path src/agent-x402/Cargo.toml
```

The command intentionally keeps `TMPDIR` and `CARGO_TARGET_DIR` outside `/tmp`
and outside the worktree.

## Operate

No Kubernetes job, CronJob, registry image, digest, resource requests, or live
health endpoint exists for this slice. Do not treat this crate as a deployable
homelab app yet.
