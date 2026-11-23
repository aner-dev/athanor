//! Behaviour-level tests for the 402 -> pay -> 200 flow and settlement timing.
//!
//! The facilitator used here is an in-memory implementation of the real
//! `x402_types::facilitator::Facilitator` trait. It records calls and returns
//! deterministic fake responses; it holds no wallet, seed, signature or funds.

use axum_test::{TestResponse, TestServer};
use premium_api::{
    app, SettlementMode, DEMO_RECEIVER, PREMIUM_PRICE, STANDARD_PRICE, TIER_HEADER,
};
use serde_json::{json, Value};
use std::fmt;
use std::sync::{Arc, Mutex};
use x402_types::{
    facilitator::Facilitator,
    proto::{self, v1, v2},
    util::Base64Bytes,
};

/// 0.01 USDC (6 decimals), the standard tier price.
const STANDARD_UNITS: &str = "10000";
/// 0.02 USDC (6 decimals), the premium tier price.
const PREMIUM_UNITS: &str = "20000";
const TEST_PAYER: &str = "0x0000000000000000000000000000000000000001";
const PAYMENT_HEADER: &str = "Payment-Signature";

#[derive(Debug)]
struct MemoryFacilitatorError(String);

impl fmt::Display for MemoryFacilitatorError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for MemoryFacilitatorError {}

#[derive(Clone, Default)]
struct MemoryFacilitator {
    events: Arc<Mutex<Vec<String>>>,
}

impl MemoryFacilitator {
    fn record(&self, operation: &str, request: &proto::VerifyRequest) -> Result<String, MemoryFacilitatorError> {
        let parsed: v2::VerifyRequest<
            v2::PaymentPayload<v2::PaymentRequirements, Value>,
            v2::PaymentRequirements,
        > = serde_json::from_str(request.as_str())
            .map_err(|e| MemoryFacilitatorError(format!("bad verify request: {e}")))?;
        let amount = parsed.payment_payload.accepted.amount;
        self.events
            .lock()
            .unwrap()
            .push(format!("{operation}:{amount}"));
        Ok(amount)
    }
}

impl Facilitator for MemoryFacilitator {
    type Error = MemoryFacilitatorError;

    async fn verify(&self, request: &proto::VerifyRequest) -> Result<proto::VerifyResponse, Self::Error> {
        self.record("verify", request)?;
        Ok(v1::VerifyResponse::valid(TEST_PAYER.to_string()).into())
    }

    async fn settle(&self, request: &proto::SettleRequest) -> Result<proto::SettleResponse, Self::Error> {
        let amount = self.record("settle", request)?;
        Ok(proto::SettleResponse(json!({
            "success": true,
            "transaction": format!("demo-settlement-{amount}"),
            "payer": TEST_PAYER,
            "network": "eip155:84532"
        })))
    }

    async fn supported(&self) -> Result<proto::SupportedResponse, Self::Error> {
        Ok(proto::SupportedResponse::default())
    }
}

fn accepted_requirements(response: &TestResponse) -> v2::PaymentRequirements {
    let encoded = response.header("Payment-Required");
    let encoded = encoded.to_str().expect("base64 Payment-Required header");
    let decoded = Base64Bytes::from(encoded.as_bytes())
        .decode()
        .expect("decoded Payment-Required header");
    let required: v2::PaymentRequired =
        serde_json::from_slice(&decoded).expect("PaymentRequired JSON");
    assert_eq!(required.x402_version, 2);
    assert_eq!(required.accepts.len(), 1);
    let accepted = required.accepts.into_iter().next().unwrap();
    assert_eq!(accepted.pay_to, DEMO_RECEIVER.to_ascii_lowercase());
    assert_eq!(
        accepted.network.to_string(),
        "eip155:84532",
        "demo must stay on Base Sepolia"
    );
    accepted
}

fn payment_header(accepted: v2::PaymentRequirements) -> String {
    let payload = v2::PaymentPayload {
        accepted,
        payload: json!({ "demo": "in-memory-test-only" }),
        resource: None,
        x402_version: v2::X402Version2,
        extensions: v2::ExtensionsJson::default(),
    };
    Base64Bytes::encode(serde_json::to_vec(&payload).unwrap()).to_string()
}

async fn requirements_for(server: &TestServer, tier: Option<&str>) -> v2::PaymentRequirements {
    let mut request = server.get("/premium");
    if let Some(tier) = tier {
        request = request.add_header(TIER_HEADER, tier);
    }
    let response = request.await;
    assert_eq!(response.status_code(), 402);
    accepted_requirements(&response)
}

async fn get_paid(
    server: &TestServer,
    accepted: v2::PaymentRequirements,
    tier: Option<&str>,
) -> TestResponse {
    let mut request = server
        .get("/premium")
        .add_header(PAYMENT_HEADER, payment_header(accepted));
    if let Some(tier) = tier {
        request = request.add_header(TIER_HEADER, tier);
    }
    request.await
}

#[tokio::test]
async fn unpaid_request_returns_402_and_never_touches_the_facilitator() {
    let facilitator = MemoryFacilitator::default();
    let events = facilitator.events.clone();
    let server = TestServer::new(app(facilitator, SettlementMode::After));

    let accepted = requirements_for(&server, None).await;

    assert_eq!(accepted.amount, STANDARD_UNITS);
    assert!(events.lock().unwrap().is_empty());
}

#[tokio::test]
async fn paid_standard_request_returns_200_and_settles_after_execution() {
    let facilitator = MemoryFacilitator::default();
    let events = facilitator.events.clone();
    let server = TestServer::new(app(facilitator, SettlementMode::After));

    let accepted = requirements_for(&server, Some("standard")).await;
    assert_eq!(accepted.amount, STANDARD_UNITS);

    let response = get_paid(&server, accepted, Some("standard")).await;

    assert_eq!(response.status_code(), 200);
    assert!(!response.header("Payment-Response").is_empty());
    let body: Value = response.json();
    assert_eq!(body["tier"], "standard");
    assert_eq!(body["settlement_known_before_handler"], false);
    assert_eq!(*events.lock().unwrap(), vec!["verify:10000", "settle:10000"]);
}

#[tokio::test]
async fn premium_tier_uses_the_dynamic_price() {
    let facilitator = MemoryFacilitator::default();
    let events = facilitator.events.clone();
    let server = TestServer::new(app(facilitator, SettlementMode::After));

    let accepted = requirements_for(&server, Some("premium")).await;
    assert_eq!(accepted.amount, PREMIUM_UNITS);
    assert_ne!(PREMIUM_PRICE, STANDARD_PRICE);

    let response = get_paid(&server, accepted, Some("premium")).await;

    assert_eq!(response.status_code(), 200);
    let body: Value = response.json();
    assert_eq!(body["tier"], "premium");
    assert_eq!(*events.lock().unwrap(), vec!["verify:20000", "settle:20000"]);
}

#[tokio::test]
async fn settle_before_execution_settles_before_the_handler() {
    let facilitator = MemoryFacilitator::default();
    let events = facilitator.events.clone();
    let server = TestServer::new(app(facilitator, SettlementMode::Before));

    let accepted = requirements_for(&server, None).await;
    let response = get_paid(&server, accepted, None).await;

    assert_eq!(response.status_code(), 200);
    let body: Value = response.json();
    assert_eq!(body["settlement_known_before_handler"], true);
    assert!(!response.header("Payment-Response").is_empty());
    assert_eq!(*events.lock().unwrap(), vec!["settle:10000"]);
}

#[tokio::test]
async fn invalid_payment_header_returns_402_without_settlement() {
    let facilitator = MemoryFacilitator::default();
    let events = facilitator.events.clone();
    let server = TestServer::new(app(facilitator, SettlementMode::Before));

    let response = server
        .get("/premium")
        .add_header(PAYMENT_HEADER, "not-base64")
        .await;

    assert_eq!(response.status_code(), 402);
    assert!(events.lock().unwrap().is_empty());
}

#[test]
fn settlement_mode_is_explicit() {
    assert_eq!("before".parse::<SettlementMode>().unwrap(), SettlementMode::Before);
    assert_eq!("after".parse::<SettlementMode>().unwrap(), SettlementMode::After);
    assert!("sideways".parse::<SettlementMode>().is_err());
}
