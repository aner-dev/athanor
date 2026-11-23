//! Shared error type for the payment client.

use crate::audit::AuditError;
use crate::policy::PolicyError;
use std::fmt;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PaymentError {
    InvalidRequest(String),
    Policy(PolicyError),
    Audit(AuditError),
    Adapter(String),
}

impl fmt::Display for PaymentError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidRequest(message) => write!(f, "invalid payment request: {message}"),
            Self::Policy(error) => write!(f, "policy check failed: {error}"),
            Self::Audit(error) => write!(f, "audit write failed: {error}"),
            Self::Adapter(message) => write!(f, "payment adapter failed: {message}"),
        }
    }
}

impl std::error::Error for PaymentError {}

impl From<PolicyError> for PaymentError {
    fn from(value: PolicyError) -> Self {
        Self::Policy(value)
    }
}

impl From<AuditError> for PaymentError {
    fn from(value: AuditError) -> Self {
        Self::Audit(value)
    }
}
