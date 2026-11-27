//! OWS vault/policy inputs. Secrets and wallet files are never read here.

use crate::adapter::PaymentRequest;
use crate::json::{self, JsonError};
use crate::policy::SpendingPolicy;
use std::env;
use std::fmt;
use std::path::PathBuf;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AgentConfig {
    /// Vault root metadata only; dry-run never opens files under this path.
    pub vault_path: PathBuf,
    /// OWS wallet name only; never a mnemonic, private key, or seed.
    pub wallet: String,
    pub policy_id: String,
    pub policy: SpendingPolicy,
    pub audit_path: PathBuf,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConfigError {
    message: String,
}

impl ConfigError {
    fn new(message: impl Into<String>) -> Self {
        Self {
            message: message.into(),
        }
    }
}

impl fmt::Display for ConfigError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.message)
    }
}

impl std::error::Error for ConfigError {}

impl AgentConfig {
    pub fn from_env() -> Result<Self, ConfigError> {
        let vault_path = PathBuf::from(required_env("AGENT_X402_VAULT_PATH")?);
        let wallet = required_env("AGENT_X402_WALLET")?;
        let policy_path = PathBuf::from(required_env("AGENT_X402_POLICY_FILE")?);
        let audit_path = PathBuf::from(required_env("AGENT_X402_AUDIT_PATH")?);
        Self::load(vault_path, wallet, policy_path, audit_path)
    }

    pub fn load(
        vault_path: PathBuf,
        wallet: String,
        policy_path: PathBuf,
        audit_path: PathBuf,
    ) -> Result<Self, ConfigError> {
        let contents = std::fs::read_to_string(&policy_path).map_err(|error| {
            ConfigError::new(format!(
                "cannot read policy file {}: {error}",
                policy_path.display()
            ))
        })?;
        let (policy_id, policy) = parse_policy_document(&contents)?;
        Ok(Self {
            vault_path,
            wallet,
            policy_id,
            policy,
            audit_path,
        })
    }
}

pub fn request_from_env(config: &AgentConfig) -> Result<PaymentRequest, ConfigError> {
    let amount_raw = required_env("AGENT_X402_AMOUNT")?;
    let amount = amount_raw
        .parse::<u128>()
        .map_err(|_| ConfigError::new("AGENT_X402_AMOUNT must be an unsigned integer"))?;
    Ok(PaymentRequest {
        url: required_env("AGENT_X402_URL")?,
        amount,
        asset: env::var("AGENT_X402_ASSET").unwrap_or_else(|_| "USDC".to_string()),
        network: env::var("AGENT_X402_NETWORK")
            .unwrap_or_else(|_| "eip155:84532".to_string()),
        wallet: config.wallet.clone(),
        policy_id: config.policy_id.clone(),
    })
}

fn required_env(name: &str) -> Result<String, ConfigError> {
    env::var(name)
        .map_err(|_| ConfigError::new(format!("missing required environment variable {name}")))
}

pub fn parse_policy_document(contents: &str) -> Result<(String, SpendingPolicy), ConfigError> {
    let map = json::parse_object(contents).map_err(map_json_error)?;
    let policy_id = json::optional_string(&map, "id")
        .map_err(map_json_error)?
        .filter(|value| !value.trim().is_empty())
        .unwrap_or_else(|| "unspecified".to_string());
    let policy = SpendingPolicy {
        max_value_per_tx: json::required_u128(&map, "max_value_per_tx")
            .map_err(map_json_error)?,
        daily_spending_limit: json::required_u128(&map, "daily_spending_limit")
            .map_err(map_json_error)?,
    };
    Ok((policy_id, policy))
}

fn map_json_error(error: JsonError) -> ConfigError {
    ConfigError::new(format!("invalid OWS policy document: {error}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_policy_limits_from_ows_json() {
        let (id, policy) = parse_policy_document(
            r#"{"id":"agent-x402-testnet","rules":[],"max_value_per_tx":1000,"daily_spending_limit":5000}"#,
        )
        .expect("parse policy");
        assert_eq!(id, "agent-x402-testnet");
        assert_eq!(policy.max_value_per_tx, 1_000);
        assert_eq!(policy.daily_spending_limit, 5_000);
    }
}
