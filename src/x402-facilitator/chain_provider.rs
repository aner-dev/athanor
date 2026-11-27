//! Chain provider wrapper for the facilitator.
//!
//! This module provides a unified chain provider type that can be used with
//! the x402 scheme registry, similar to the main x402-rs facilitator crate.

use std::sync::Arc;
use x402_chain_eip155::chain::Eip155ChainProvider;
use x402_types::chain::{ChainId, ChainProviderOps};

/// A blockchain provider for EIP-155 (EVM) chains.
///
/// This wraps the EIP-155 chain provider in an Arc for sharing across handlers.
#[derive(Debug, Clone)]
pub struct ChainProvider {
    /// EVM chain provider for EIP-155 compatible networks.
    pub eip155: Arc<Eip155ChainProvider>,
}

impl ChainProvider {
    pub fn new(eip155: Eip155ChainProvider) -> Self {
        Self {
            eip155: Arc::new(eip155),
        }
    }
}

impl ChainProviderOps for ChainProvider {
    fn signer_addresses(&self) -> Vec<String> {
        self.eip155.signer_addresses()
    }

    fn chain_id(&self) -> ChainId {
        self.eip155.chain_id()
    }
}