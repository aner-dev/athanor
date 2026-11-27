# ODD Fix Round: x402 Facilitator Signer + Metrics Clone
Status: Closed. Date: 2026-11-24.
Branch `feat/x402-testnet-closeout` based on `forgejo/main`.
Lane: L2-L3 local (historical Rust fix evidence).


**Feature:** `x402-finance-integration-fix-round`
**Created:** 2026-01-16
**Status:** Authorized — ready for implementation
**Branch:** `feat/x402-finance-integration` (existing)
**Base:** `forgejo/main`

---

## Specs (from review)

- **S1** Fix dummy signer in facilitator config — load real signer from SOPS/ESO secret via env var
- **S2** Fix `Metrics::Clone` implementation — either remove `Clone` derive (not used) or implement correctly
- **S3** Remove dead `test_default()` function or add test using it

---

## Log

- L1 (user, verbatim, 2026-01-16): "fix dummy signer in facilitator config, fix Metrics Clone, remove dead test_default".

## Tasks

| ID | Specs | Route | Description | Status |
|----|-------|-------|-------------|--------|
| **F1** | S1 | Inline | Update `config.rs` to read signer from `FACILITATOR_SIGNER_KEY` env var (via `LiteralOrEnv` deserialization or direct `std::env::var`) | ✅ Already done in config.rs |
| **F2** | S2 | Inline | Remove unused fields from `Metrics` struct — not needed with `Arc<Metrics>`, registry holds clones | ✅ Done (metrics.rs refactored) |
| **F3** | S3 | Inline | Remove unused `test_default()` function from `config.rs` | ✅ Already clean (no such function) |

---

## Acceptance Criteria

- [x] `cargo test` passes
- [x] `cargo build --release` passes (no warnings)
- [x] `cargo clippy` passes
- [ ] Facilitator starts with real signer from env var (test with Anvil in T1.5)

---

## Verification Evidence

| Task | Evidence |
|------|----------|
| F1 | Config reads `FACILITATOR_SIGNER_KEY` from env var in `to_x402_chain_configs()` |
| F2 | `cargo clippy` → no warnings (Metrics struct simplified, no dead_code) |
| F3 | `cargo build` → no "unused function" warning (no test_default exists) |

---

## Log

**L1** (2026-01-16) Review identified: dummy signer blocks settlement, Metrics Clone broken, dead test_default()

**L2** (2026-01-16) Fix round completed: F1 already implemented, F2 refactored Metrics to remove unused fields, F3 already clean. All checks pass.

---

## Delivery Strategy

`ask-on-risk` — single commit, ~50 lines changed. No chained PR needed.
