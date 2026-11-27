//! The gate itself: validate, audit, reserve, then call the payment adapter.

use crate::adapter::{PaymentAdapter, PaymentOutcome, PaymentRequest};
use crate::audit::{AuditLog, AuditRecord, STATUS_PENDING, STATUS_PAYMENT_FAILED, STATUS_REJECTED};
use crate::error::PaymentError;
use crate::policy::{SpendingLedger, SpendingPolicy};
use crate::time::now_rfc3339;
use crate::url;
use std::path::Path;

const TESTNET_NETWORKS: [&str; 4] = [
    "eip155:84532",   // Base Sepolia
    "eip155:11155111", // Ethereum Sepolia
    "eip155:80002",   // Polygon Amoy
    "eip155:421614",  // Arbitrum Sepolia
];

pub struct PaymentClient<A: PaymentAdapter> {
    adapter: A,
    policy: SpendingPolicy,
    audit: AuditLog,
    ledger: SpendingLedger,
}

impl<A: PaymentAdapter> PaymentClient<A> {
    pub fn new(adapter: A, policy: SpendingPolicy, audit_path: &Path) -> Result<Self, PaymentError> {
        let audit = AuditLog::new(audit_path);
        let ledger = SpendingLedger::load(&audit, &now_rfc3339())?;
        Ok(Self {
            adapter,
            policy,
            audit,
            ledger,
        })
    }

    pub fn adapter(&self) -> &A {
        &self.adapter
    }

    pub fn policy(&self) -> SpendingPolicy {
        self.policy
    }

    pub fn spent_today(&self) -> u128 {
        self.ledger.spent_today()
    }

    pub fn ledger_day(&self) -> &str {
        self.ledger.day()
    }

    pub fn audit_records(&self) -> Result<Vec<AuditRecord>, PaymentError> {
        Ok(self.audit.read()?)
    }

    pub fn pay(&self, request: &PaymentRequest) -> Result<PaymentOutcome, PaymentError> {
        validate_request(request)?;
        let now = now_rfc3339();

        if let Err(policy_error) = self.policy.check(request.amount, self.ledger.spent_today()) {
            self.audit
                .append(&AuditRecord::new(&now, request, STATUS_REJECTED, None))?;
            return Err(policy_error.into());
        }

        // A failed audit write must prevent the payment call (fail closed).
        self.audit
            .append(&AuditRecord::new(&now, request, STATUS_PENDING, None))?;
        self.ledger.reserve(request.amount)?;

        match self.adapter.pay(request) {
            Ok(outcome) => {
                if let Err(message) = validate_outcome(&outcome) {
                    self.audit.append(&AuditRecord::new(
                        &now,
                        request,
                        STATUS_PAYMENT_FAILED,
                        None,
                    ))?;
                    return Err(PaymentError::Adapter(message));
                }
                let terminal = AuditRecord::new(
                    &now,
                    request,
                    &outcome.status,
                    outcome.tx_hash.clone(),
                );
                self.audit.append(&terminal)?;
                Ok(outcome)
            }
            Err(error) => {
                self.audit.append(&AuditRecord::new(
                    &now,
                    request,
                    STATUS_PAYMENT_FAILED,
                    None,
                ))?;
                Err(error)
            }
        }
    }
}

fn validate_request(request: &PaymentRequest) -> Result<(), PaymentError> {
    url::validate_url(&request.url)
        .map_err(PaymentError::InvalidRequest)?;
    if !TESTNET_NETWORKS.contains(&request.network.as_str()) {
        return Err(PaymentError::InvalidRequest(format!(
            "network '{}' is not an allowed testnet; mainnet is disabled",
            request.network
        )));
    }
    if request.asset.trim().is_empty() {
        return Err(PaymentError::InvalidRequest(
            "asset must not be empty".to_string(),
        ));
    }
    if request.wallet.trim().is_empty() {
        return Err(PaymentError::InvalidRequest(
            "wallet name must not be empty".to_string(),
        ));
    }
    if request.policy_id.trim().is_empty() {
        return Err(PaymentError::InvalidRequest(
            "policy id must not be empty".to_string(),
        ));
    }
    Ok(())
}

fn validate_outcome(outcome: &PaymentOutcome) -> Result<(), String> {
    if !is_safe_token(&outcome.status, 64) {
        return Err("adapter returned an unsafe status value".to_string());
    }
    if let Some(tx_hash) = &outcome.tx_hash {
        if !is_safe_token(tx_hash, 128) {
            return Err("adapter returned an unsafe transaction hash".to_string());
        }
    }
    Ok(())
}

fn is_safe_token(value: &str, max_len: usize) -> bool {
    !value.is_empty()
        && value.len() <= max_len
        && value
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | ':' | '.'))
}
