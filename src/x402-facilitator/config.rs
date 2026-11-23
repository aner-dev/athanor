use anyhow::Result;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::str::FromStr;
use url::Url;
use x402_chain_eip155::chain::config::{Eip155ChainConfig, Eip155ChainConfigInner, EvmPrivateKey, RpcConfig};
use x402_types::config::LiteralOrEnv;
use x402_types::chain::{ChainId, ChainIdPattern};

/// Our custom config schema for TOML files (loaded from SOPS)
#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(rename_all = "kebab-case")]
pub struct FacilitatorConfig {
    pub chains: HashMap<String, ChainConfig>,
    pub schemes: HashMap<String, SchemeConfig>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct ChainConfig {
    pub rpc_url: String,
    #[serde(default = "default_confirmations")]
    pub confirmations: u64,
}

fn default_confirmations() -> u64 {
    1
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct SchemeConfig {
    pub exact: ExactSchemeConfig,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct ExactSchemeConfig {
    pub usdc_address: String,
    pub receiver: String,
}

impl FacilitatorConfig {
    pub fn load(path: &str) -> Result<Self> {
        let content = std::fs::read_to_string(path)?;
        let config: Self = toml::from_str(&content)?;
        Ok(config)
    }

    /// Convert to x402-types ChainRegistry config format
    pub fn to_x402_chain_configs(&self) -> Result<HashMap<ChainId, Eip155ChainConfig>> {
        let mut result = HashMap::new();

        for (chain_id_str, chain_config) in &self.chains {
            let chain_id = ChainId::from_str(chain_id_str)?;
            let chain_ref = chain_id_str.strip_prefix("eip155:")
                .ok_or_else(|| anyhow::anyhow!("Invalid chain ID format: {}", chain_id_str))?
                .parse::<u64>()?;

            let rpc_url = Url::parse(&chain_config.rpc_url)?;

            // Signer must come from SOPS/ESO secret via FACILITATOR_SIGNER_KEY env var
            let signer_key = std::env::var("FACILITATOR_SIGNER_KEY")
                .map_err(|_| anyhow::anyhow!("FACILITATOR_SIGNER_KEY environment variable not set"))?;
            let signers = vec![LiteralOrEnv::from_literal(
                signer_key
                    .parse::<EvmPrivateKey>()
                    .map_err(|e| anyhow::anyhow!("Invalid signer: {}", e))?
            )];

            let inner = Eip155ChainConfigInner {
                eip1559: true,
                flashblocks: false,
                signers,
                rpc: vec![RpcConfig {
                    http: LiteralOrEnv::from_literal(rpc_url),
                    rate_limit: Some(50),
                }],
                receipt_timeout_secs: 120,
            };

            result.insert(
                chain_id,
                Eip155ChainConfig {
                    chain_reference: x402_chain_eip155::chain::types::Eip155ChainReference::new(chain_ref),
                    inner,
                },
            );
        }

        Ok(result)
    }

    /// Convert to x402-types SchemeConfig vector
    pub fn to_x402_scheme_configs(&self) -> Result<Vec<x402_types::scheme::SchemeConfig>> {
        let mut result = Vec::new();

        for (chain_id_str, scheme_config) in &self.schemes {
            let chain_pattern = ChainIdPattern::from_str(chain_id_str)?;

            // Build the scheme-specific config for V2Eip155Exact
            let scheme_specific_config = serde_json::json!({
                "usdc_address": scheme_config.exact.usdc_address,
                "receiver": scheme_config.exact.receiver,
            });

            result.push(x402_types::scheme::SchemeConfig {
                enabled: true,
                id: "v2-eip155-exact".to_string(),
                chains: chain_pattern,
                config: Some(scheme_specific_config),
            });
        }

        Ok(result)
    }
}