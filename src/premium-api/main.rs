//! Runs the testnet-only x402 demo API against a local facilitator.
//!
//! No wallet, seed, credential or mainnet configuration is read here.

use anyhow::{anyhow, Result};
use premium_api::{
    app, DEFAULT_FACILITATOR_URL, FACILITATOR_URL_ENV, SETTLE_MODE_ENV,
};
use std::sync::Arc;
use tokio::net::TcpListener;
use x402_axum::facilitator_client::FacilitatorClient;

#[tokio::main]
async fn main() -> Result<()> {
    let facilitator_url = std::env::var(FACILITATOR_URL_ENV)
        .unwrap_or_else(|_| DEFAULT_FACILITATOR_URL.to_string());
    let settle_mode = std::env::var(SETTLE_MODE_ENV).unwrap_or_else(|_| "after".to_string());
    let settle_mode = settle_mode
        .parse()
        .map_err(|e: String| anyhow!("invalid {SETTLE_MODE_ENV}: {e}"))?;

    let client = FacilitatorClient::try_from(facilitator_url.as_str())
        .map_err(|e| anyhow!("invalid {FACILITATOR_URL_ENV}: {e}"))?;

    let listener = TcpListener::bind("0.0.0.0:3000").await?;
    println!(
        "premium-api listening on http://0.0.0.0:3000 (facilitator {facilitator_url}, settle mode {settle_mode:?})"
    );

    axum::serve(listener, app(Arc::new(client), settle_mode)).await?;
    Ok(())
}
