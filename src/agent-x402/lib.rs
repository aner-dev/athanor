//! Testnet-only outbound x402 payment client.
//!
//! The default `dry-run` backend performs no wallet access, no RPC call, and
//! no value transfer. Spending limits are enforced before the adapter is
//! called, and every accepted or rejected attempt is appended to JSONL audit.

pub mod adapter;
pub mod audit;
pub mod config;
pub mod error;
pub mod json;
pub mod payment;
pub mod policy;
pub mod time;
pub mod url;

#[cfg(feature = "ows-pay")]
compile_error!(
    "The `ows-pay` feature is intentionally unavailable: this worktree has no verified Rust crate/API metadata for ows-pay (the OWS skill documents CLI, Node.js, and Python SDKs only). Keep the default `dry-run` feature until a real API is verified and this adapter is implemented."
);

#[cfg(not(any(feature = "dry-run", feature = "ows-pay")))]
compile_error!("enable exactly one payment backend: `dry-run` (default) or `ows-pay`");

pub use adapter::{
    DryRunAdapter, PaymentAdapter, PaymentOutcome, PaymentRequest,
};
pub use audit::{AuditError, AuditLog, AuditRecord};
pub use error::PaymentError;
pub use payment::PaymentClient;
pub use policy::{PolicyError, SpendingLedger, SpendingPolicy};
pub use time::{format_rfc3339, now_rfc3339};
