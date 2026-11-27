//! Append-only JSONL audit records. No secret values are serialized.

use crate::adapter::PaymentRequest;
use crate::json::{self, JsonValue};
use std::collections::BTreeMap;
use std::fmt;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};

pub const STATUS_PENDING: &str = "pending";
pub const STATUS_REJECTED: &str = "rejected_policy";
pub const STATUS_PAYMENT_FAILED: &str = "payment_failed";

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuditRecord {
    pub timestamp: String,
    pub url: String,
    pub amount: u128,
    pub asset: String,
    pub network: String,
    pub wallet: String,
    pub policy_id: String,
    pub status: String,
    pub tx_hash: Option<String>,
}

impl AuditRecord {
    pub fn new(
        timestamp: &str,
        request: &PaymentRequest,
        status: &str,
        tx_hash: Option<String>,
    ) -> Self {
        Self {
            timestamp: timestamp.to_string(),
            url: crate::url::redact(&request.url),
            amount: request.amount,
            asset: request.asset.clone(),
            network: request.network.clone(),
            wallet: request.wallet.clone(),
            policy_id: request.policy_id.clone(),
            status: status.to_string(),
            tx_hash,
        }
    }

    pub fn to_json_line(&self) -> Result<String, AuditError> {
        let tx_hash = match &self.tx_hash {
            Some(value) => json::escape_string(value),
            None => "null".to_string(),
        };
        Ok(format!(
            concat!(
                "{{\"timestamp\":{},\"url\":{},\"amount\":{},\"asset\":{},",
                "\"network\":{},\"wallet\":{},\"policy_id\":{},",
                "\"status\":{},\"tx_hash\":{}}}"
            ),
            json::escape_string(&self.timestamp),
            json::escape_string(&self.url),
            self.amount,
            json::escape_string(&self.asset),
            json::escape_string(&self.network),
            json::escape_string(&self.wallet),
            json::escape_string(&self.policy_id),
            json::escape_string(&self.status),
            tx_hash
        ))
    }

    fn from_map(map: &BTreeMap<String, JsonValue>) -> Result<Self, AuditError> {
        Ok(Self {
            timestamp: required_string(map, "timestamp")?,
            url: required_string(map, "url")?,
            amount: required_u128(map, "amount")?,
            asset: required_string(map, "asset")?,
            network: required_string(map, "network")?,
            wallet: required_string(map, "wallet")?,
            policy_id: required_string(map, "policy_id")?,
            status: required_string(map, "status")?,
            tx_hash: optional_string(map, "tx_hash")?,
        })
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AuditError {
    Io(String),
    Json(String),
    InvalidField(String),
}

impl fmt::Display for AuditError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Io(message) => write!(f, "audit I/O error: {message}"),
            Self::Json(message) => write!(f, "audit JSON error: {message}"),
            Self::InvalidField(message) => write!(f, "invalid audit field: {message}"),
        }
    }
}

impl std::error::Error for AuditError {}

#[derive(Debug, Clone)]
pub struct AuditLog {
    path: PathBuf,
}

impl AuditLog {
    pub fn new(path: impl AsRef<Path>) -> Self {
        Self {
            path: path.as_ref().to_path_buf(),
        }
    }

    pub fn path(&self) -> &Path {
        &self.path
    }

    pub fn read(&self) -> Result<Vec<AuditRecord>, AuditError> {
        read_from_path(&self.path)
    }

    pub fn read_from(path: impl AsRef<Path>) -> Result<Vec<AuditRecord>, AuditError> {
        read_from_path(path.as_ref())
    }

    pub fn append(&self, record: &AuditRecord) -> Result<(), AuditError> {
        if let Some(parent) = self.path.parent() {
            if !parent.as_os_str().is_empty() && !parent.exists() {
                fs::create_dir_all(parent).map_err(io_error)?;
            }
        }
        let line = record.to_json_line()?;
        let mut file = OpenOptions::new()
            .create(true)
            .append(true)
            .open(&self.path)
            .map_err(io_error)?;
        file.write_all(line.as_bytes())
            .and_then(|()| file.write_all(b"\n"))
            .map_err(io_error)
    }
}

fn read_from_path(path: &Path) -> Result<Vec<AuditRecord>, AuditError> {
    if !path.exists() {
        return Ok(Vec::new());
    }
    let contents = fs::read_to_string(path).map_err(io_error)?;
    let mut records = Vec::new();
    for (index, line) in contents.lines().enumerate() {
        if line.trim().is_empty() {
            continue;
        }
        let map = json::parse_object(line)
            .map_err(|error| AuditError::Json(format!("line {}: {error}", index + 1)))?;
        records.push(AuditRecord::from_map(&map)?);
    }
    Ok(records)
}

fn required_string(
    map: &BTreeMap<String, JsonValue>,
    key: &str,
) -> Result<String, AuditError> {
    json::required_string(map, key).map_err(field_error)
}

fn optional_string(
    map: &BTreeMap<String, JsonValue>,
    key: &str,
) -> Result<Option<String>, AuditError> {
    json::optional_string(map, key).map_err(field_error)
}

fn required_u128(map: &BTreeMap<String, JsonValue>, key: &str) -> Result<u128, AuditError> {
    json::required_u128(map, key).map_err(field_error)
}

fn field_error(error: json::JsonError) -> AuditError {
    AuditError::InvalidField(error.to_string())
}

fn io_error(error: std::io::Error) -> AuditError {
    AuditError::Io(error.to_string())
}
