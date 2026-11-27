//! OWS-style spending limits, enforced before any adapter call.

use crate::audit::{AuditLog, AuditError};
use std::cell::Cell;
use std::fmt;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SpendingPolicy {
    /// Maximum amount, in the token's smallest unit, for one payment.
    pub max_value_per_tx: u128,
    /// Maximum accepted amount, in the token's smallest unit, for one UTC day.
    pub daily_spending_limit: u128,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PolicyError {
    ZeroAmount,
    MaxValueExceeded { amount: u128, limit: u128 },
    DailyLimitExceeded { amount: u128, spent: u128, limit: u128 },
    DailySpendOverflow,
}

impl fmt::Display for PolicyError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::ZeroAmount => f.write_str("payment amount must be greater than zero"),
            Self::MaxValueExceeded { amount, limit } => {
                write!(f, "amount {amount} exceeds max_value_per_tx {limit}")
            }
            Self::DailyLimitExceeded {
                amount,
                spent,
                limit,
            } => write!(
                f,
                "amount {amount} would exceed daily_spending_limit {limit} (already spent {spent})"
            ),
            Self::DailySpendOverflow => f.write_str("daily spending total overflowed u128"),
        }
    }
}

impl std::error::Error for PolicyError {}

impl SpendingPolicy {
    pub fn check(&self, amount: u128, spent_today: u128) -> Result<(), PolicyError> {
        if amount == 0 {
            return Err(PolicyError::ZeroAmount);
        }
        if amount > self.max_value_per_tx {
            return Err(PolicyError::MaxValueExceeded {
                amount,
                limit: self.max_value_per_tx,
            });
        }
        if spent_today > self.daily_spending_limit
            || amount > self.daily_spending_limit - spent_today
        {
            return Err(PolicyError::DailyLimitExceeded {
                amount,
                spent: spent_today,
                limit: self.daily_spending_limit,
            });
        }
        Ok(())
    }
}

/// Daily total reconstructed from accepted audit records, plus in-process
/// reservations made before each adapter call.
#[derive(Debug)]
pub struct SpendingLedger {
    day: String,
    spent: Cell<u128>,
}

impl SpendingLedger {
    pub fn load(audit: &AuditLog, now: &str) -> Result<Self, AuditError> {
        let day = now.get(..10).unwrap_or(now).to_string();
        let mut spent = 0u128;
        for record in audit.read()? {
            if record.timestamp.starts_with(&day) && counts_toward_limit(&record.status) {
                spent = spent
                    .checked_add(record.amount)
                    .ok_or_else(|| AuditError::InvalidField("daily total overflowed".to_string()))?;
            }
        }
        Ok(Self {
            day,
            spent: Cell::new(spent),
        })
    }

    pub fn day(&self) -> &str {
        &self.day
    }

    pub fn spent_today(&self) -> u128 {
        self.spent.get()
    }

    pub fn reserve(&self, amount: u128) -> Result<(), PolicyError> {
        let updated = self
            .spent
            .get()
            .checked_add(amount)
            .ok_or(PolicyError::DailySpendOverflow)?;
        self.spent.set(updated);
        Ok(())
    }
}

fn counts_toward_limit(status: &str) -> bool {
    matches!(
        status,
        "pending" | "settled" | "dry_run" | "payment_failed"
    )
}
