# premium-api

Standalone Axum demo API protected by `x402-axum`. **Testnet-only**: it prices
Base Sepolia USDC, uses an unspendable zero-address receiver, and contains no
wallet seed, credential, real funds or mainnet configuration.

## Behaviour

- `GET /premium` without a payment header returns `402 Payment Required` with
  a base64 `Payment-Required` header describing one accepted payment.
- A valid `Payment-Signature` header returns `200` and a `Payment-Response`
  header. Validity is decided by the configured
  `x402_types::facilitator::Facilitator`; the in-memory test implementation is
  in `tests/payment_flow.rs`.
- `x-user-tier: premium` prices at `0.02` USDC; every other value prices at
  `0.01` USDC (dynamic pricing callback).
- `PREMIUM_API_SETTLE_MODE=before|after` explicitly selects settlement timing.
  `before` settles before the handler runs (handler sees a settlement
  extension); `after` verifies first, runs the handler, then settles.

## Run

```sh
PREMIUM_API_FACILITATOR_URL=http://127.0.0.1:8080 \
PREMIUM_API_SETTLE_MODE=after \
cargo run
```

## Test

```sh
cargo test
```

The tests exercise 402 → pay → 200, tier pricing, invalid-payment rejection,
and both settlement timings through the public HTTP interface.
