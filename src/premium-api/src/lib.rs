//! Testnet-only x402-protected demo API.
//!
//! Pricing is decided per request from `x-user-tier`; settlement timing is an
//! explicit [`SettlementMode`]. The verifier/settler stays behind the
//! `x402_types::facilitator::Facilitator` trait so tests can supply an
//! in-memory implementation. No wallet seed, credential or real funds exist
//! in this crate.

use axum::{
    extract::Extension,
    http::HeaderMap,
    routing::get,
    Json, Router,
};
use serde_json::{json, Value};
use std::{str::FromStr, sync::Arc};
use url::Url;
use x402_axum::X402Middleware;
use x402_chain_eip155::{
    chain::ChecksummedAddress, KnownNetworkEip155, V2Eip155Exact,
};
use x402_types::{
    facilitator::Facilitator,
    networks::USDC,
    proto::SettleResponse,
};

/// Unspendable demo receiver: no wallet, no seed, no funds.
pub const DEMO_RECEIVER: &str = "0x0000000000000000000000000000000000000000";
/// Header read by the dynamic pricing callback.
pub const TIER_HEADER: &str = "x-user-tier";
/// Human-readable price for the premium tier (USDC on Base Sepolia).
pub const PREMIUM_PRICE: &str = "0.02";
/// Human-readable price for the standard tier (USDC on Base Sepolia).
pub const STANDARD_PRICE: &str = "0.01";
/// Environment variable selecting the facilitator URL in the binary.
pub const FACILITATOR_URL_ENV: &str = "PREMIUM_API_FACILITATOR_URL";
/// Environment variable selecting [`SettlementMode`] in the binary.
pub const SETTLE_MODE_ENV: &str = "PREMIUM_API_SETTLE_MODE";
/// Loopback-only default; never a hosted or mainnet facilitator.
pub const DEFAULT_FACILITATOR_URL: &str = "http://127.0.0.1:8080";

/// Explicit choice of when the facilitator settles a valid payment.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SettlementMode {
    Before,
    After,
}

impl FromStr for SettlementMode {
    type Err = String;

    fn from_str(value: &str) -> Result<Self, Self::Err> {
        match value.trim().to_ascii_lowercase().as_str() {
            "before" => Ok(Self::Before),
            "after" => Ok(Self::After),
            other => Err(format!(
                "unknown settlement mode `{other}`; expected `before` or `after`"
            )),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Tier {
    Premium,
    Standard,
}

impl Tier {
    fn from_headers(headers: &HeaderMap) -> Self {
        let is_premium = headers
            .get(TIER_HEADER)
            .and_then(|value| value.to_str().ok())
            .is_some_and(|value| value.eq_ignore_ascii_case("premium"));
        if is_premium {
            Self::Premium
        } else {
            Self::Standard
        }
    }

    fn as_str(self) -> &'static str {
        match self {
            Self::Premium => "premium",
            Self::Standard => "standard",
        }
    }

    fn price(self) -> &'static str {
        match self {
            Self::Premium => PREMIUM_PRICE,
            Self::Standard => STANDARD_PRICE,
        }
    }
}

/// Builds the protected router around any x402 facilitator implementation.
pub fn app<F>(facilitator: F, mode: SettlementMode) -> Router
where
    F: Facilitator + Clone + Send + Sync + 'static,
{
    let receiver: ChecksummedAddress = DEMO_RECEIVER
        .parse()
        .expect("demo receiver must be a valid EVM address");
    let base_url = Url::parse("http://localhost:3000/").expect("static base URL");

    let middleware = X402Middleware::from_facilitator(Arc::new(facilitator))
        .with_base_url(base_url);
    let middleware = match mode {
        SettlementMode::Before => middleware.settle_before_execution(),
        SettlementMode::After => middleware.settle_after_execution(),
    };

    Router::new().route(
        "/premium",
        get(premium_handler).layer(
            middleware
                .with_dynamic_price(move |headers, _uri, _base_url| {
                    let price = Tier::from_headers(headers).price();
                    let receiver = receiver;
                    async move {
                        vec![V2Eip155Exact::price_tag(
                            receiver,
                            USDC::base_sepolia()
                                .parse(price)
                                .expect("static testnet price"),
                        )]
                    }
                })
                .with_description("Testnet-only premium demo content".to_string())
                .with_mime_type("application/json".to_string()),
        ),
    )
}

async fn premium_handler(
    Extension(settlement): Extension<Option<SettleResponse>>,
    headers: HeaderMap,
) -> Json<Value> {
    let tier = Tier::from_headers(&headers);
    Json(json!({
        "resource": "/premium",
        "tier": tier.as_str(),
        "settlement_known_before_handler": settlement.is_some(),
        "settlement": settlement.map(|response| response.0),
    }))
}
