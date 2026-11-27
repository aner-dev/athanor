//! Scheme builder implementations for the x402 facilitator.
//!
//! This module provides [`X402SchemeFacilitatorBuilder`] implementations for the
//! V2 EIP-155 exact scheme that work with our `ChainProvider` wrapper.

use std::sync::Arc;
use x402_chain_eip155::V2Eip155Exact;
use x402_types::scheme::{X402SchemeFacilitator, X402SchemeFacilitatorBuilder};

use crate::chain_provider::ChainProvider;

impl X402SchemeFacilitatorBuilder<&ChainProvider> for V2Eip155Exact {
    fn build(
        &self,
        provider: &ChainProvider,
        config: Option<serde_json::Value>,
    ) -> Result<Box<dyn X402SchemeFacilitator>, Box<dyn std::error::Error>> {
        let eip155_provider = Arc::clone(&provider.eip155);
        self.build(eip155_provider, config)
    }
}