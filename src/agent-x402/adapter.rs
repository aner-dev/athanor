//! Narrow payment adapter boundary.
//!
//! Production OWS Rust APIs are not verified in this worktree (see README),
//! so the only enabled backend is the offline dry-run adapter. The `ows-pay`
//! Cargo feature is an intentional compile-time guard, not a claim of support.

use crate::error::PaymentError;
use std::fmt;
use std::path::PathBuf;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PaymentRequest {
    /// Full URL passed to the payment adapter. Audit output uses a redacted form.
    pub url: String,
    /// Amount in the token's smallest unit (for example, 6 decimals for USDC).
    pub amount: u128,
    /// Asset label only; no addresses or credentials.
    pub asset: String,
    /// CAIP-2 testnet identifier, for example `eip155:84532`.
    pub network: String,
    /// OWS wallet name, never a mnemonic, key, or seed.
    pub wallet: String,
    /// OWS policy identifier, never a secret.
    pub policy_id: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PaymentOutcome {
    /// Terminal adapter status, for example `dry_run` or a verified settlement status.
    pub status: String,
    /// Opaque transaction identifier, or `None` if the adapter did not produce one.
    pub tx_hash: Option<String>,
}

pub trait PaymentAdapter {
    fn pay(&self, request: &PaymentRequest) -> Result<PaymentOutcome, PaymentError>;
}

/// Offline backend used by this slice. It never opens a vault file, reads a
/// seed, contacts an RPC endpoint, or moves funds.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct DryRunAdapter {
    pub vault_path: PathBuf,
    pub wallet: String,
}

impl DryRunAdapter {
    pub fn from_vault(vault_path: impl Into<PathBuf>, wallet: impl Into<String>) -> Self {
        Self {
            vault_path: vault_path.into(),
            wallet: wallet.into(),
        }
    }
}

impl PaymentAdapter for DryRunAdapter {
    fn pay(&self, request: &PaymentRequest) -> Result<PaymentOutcome, PaymentError> {
        if request.amount == 0 {
            return Err(PaymentError::Adapter(
                "dry-run adapter rejects a zero amount".to_string(),
            ));
        }

        let mut fingerprint = Vec::new();
        fingerprint.extend_from_slice(self.vault_path.to_string_lossy().as_bytes());
        fingerprint.push(0);
        fingerprint.extend_from_slice(self.wallet.as_bytes());
        fingerprint.push(0);
        fingerprint.extend_from_slice(request.url.as_bytes());
        fingerprint.push(0);
        fingerprint.extend_from_slice(request.network.as_bytes());
        fingerprint.push(0);
        fingerprint.extend_from_slice(request.asset.as_bytes());
        fingerprint.push(0);
        fingerprint.extend_from_slice(request.amount.to_string().as_bytes());

        Ok(PaymentOutcome {
            status: "dry_run".to_string(),
            tx_hash: Some(format!("dry-run:{:016x}", fnv1a64(&fingerprint))),
        })
    }
}

impl fmt::Display for DryRunAdapter {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("dry-run payment adapter (no wallet access, no funds moved)")
    }
}

fn fnv1a64(bytes: &[u8]) -> u64 {
    let mut hash = 0xcbf2_9ce4_8422_2325u64;
    for byte in bytes {
        hash ^= u64::from(*byte);
        hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
    }
    hash
}
