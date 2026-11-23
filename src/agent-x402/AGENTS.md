# `src/agent-x402` local contract

- Rust 2021, standard library only. Do not add dependencies without an
  explicit, verified need and parent authorization.
- The enabled backend is `dry-run`: no wallet files, seeds, RPC URLs, or funds.
  The `ows-pay` feature is a compile-time guard, not an implemented backend.
- Limits are checked before `PaymentAdapter::pay`; never move that check after
  the adapter call.
- Audit records must contain no secret values. URLs are redacted before
  serialization; wallet and policy identifiers are names only.
- Tests use `TMPDIR` and `CARGO_TARGET_DIR` outside `/tmp` and outside the
  worktree.
- Keep artifacts in English. Do not commit from this crate slice.
