use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use agent_x402::{
    now_rfc3339, AuditLog, AuditRecord, DryRunAdapter, PaymentAdapter, PaymentClient,
    PaymentError, PaymentOutcome, PaymentRequest, PolicyError, SpendingPolicy,
};

static NEXT_TEMP_DIR: AtomicUsize = AtomicUsize::new(0);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new() -> Self {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("system clock before epoch")
            .subsec_nanos();
        let suffix = NEXT_TEMP_DIR.fetch_add(1, Ordering::SeqCst);
        let path = env::temp_dir().join(format!("agent-x402-test-{nanos}-{suffix}"));
        fs::create_dir_all(&path).expect("create test temp dir");
        Self { path }
    }

    fn file(&self, name: &str) -> PathBuf {
        self.path.join(name)
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.path);
    }
}

#[derive(Default)]
struct RecordingAdapter {
    calls: AtomicUsize,
}

impl PaymentAdapter for RecordingAdapter {
    fn pay(&self, _request: &PaymentRequest) -> Result<PaymentOutcome, PaymentError> {
        self.calls.fetch_add(1, Ordering::SeqCst);
        Ok(PaymentOutcome {
            status: "settled".to_string(),
            tx_hash: Some("0xabc123".to_string()),
        })
    }
}

fn request(url: &str, network: &str, amount: u128) -> PaymentRequest {
    PaymentRequest {
        url: url.to_string(),
        amount,
        asset: "USDC".to_string(),
        network: network.to_string(),
        wallet: "test-wallet".to_string(),
        policy_id: "test-policy".to_string(),
    }
}

fn policy(max_value_per_tx: u128, daily_spending_limit: u128) -> SpendingPolicy {
    SpendingPolicy {
        max_value_per_tx,
        daily_spending_limit,
    }
}

#[test]
fn rejects_amount_above_max_value_per_tx_before_payment_call() {
    let temp = TempDir::new();
    let audit_path = temp.file("audit.jsonl");
    let client = PaymentClient::new(RecordingAdapter::default(), policy(1_000, 5_000), &audit_path)
        .expect("construct client");

    let error = client
        .pay(&request("https://api.example.test/data", "eip155:84532", 1_001))
        .expect_err("amount above per-tx limit must be rejected");

    assert!(matches!(
        error,
        PaymentError::Policy(PolicyError::MaxValueExceeded { .. })
    ));
    assert_eq!(client.adapter().calls.load(Ordering::SeqCst), 0);
    let records = AuditLog::read_from(&audit_path).expect("read audit log");
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].status, "rejected_policy");
}

#[test]
fn rejects_amount_that_would_exceed_daily_spending_limit_before_payment_call() {
    let temp = TempDir::new();
    let audit_path = temp.file("audit.jsonl");
    let prior = AuditRecord::new(
        &now_rfc3339(),
        &request("https://api.example.test/prior", "eip155:84532", 700),
        "settled",
        Some("0xprior".to_string()),
    );
    fs::write(&audit_path, format!("{}\n", prior.to_json_line().unwrap())).expect("seed audit");

    let client = PaymentClient::new(RecordingAdapter::default(), policy(1_000, 1_000), &audit_path)
        .expect("construct client");

    let error = client
        .pay(&request("https://api.example.test/data", "eip155:84532", 401))
        .expect_err("amount above daily limit must be rejected");

    assert!(matches!(
        error,
        PaymentError::Policy(PolicyError::DailyLimitExceeded { .. })
    ));
    assert_eq!(client.adapter().calls.load(Ordering::SeqCst), 0);
    assert_eq!(client.spent_today(), 700);
    let records = AuditLog::read_from(&audit_path).expect("read audit log");
    assert_eq!(records.len(), 2);
    assert_eq!(records[1].status, "rejected_policy");
}

#[test]
fn dry_run_flow_records_pending_and_terminal_audit_without_secret_values() {
    let temp = TempDir::new();
    let audit_path = temp.file("audit.jsonl");
    let client = PaymentClient::new(DryRunAdapter::default(), policy(1_000, 1_000), &audit_path)
        .expect("construct client");

    let outcome = client
        .pay(&request(
            "https://api.example.test/data?api_key=TOPSECRET&page=1",
            "eip155:84532",
            250,
        ))
        .expect("dry-run payment succeeds");

    assert_eq!(outcome.status, "dry_run");
    assert!(outcome.tx_hash.as_deref().unwrap().starts_with("dry-run:"));

    let contents = fs::read_to_string(&audit_path).expect("read audit file");
    assert!(!contents.contains("TOPSECRET"));
    assert!(contents.contains("api_key=redacted"));
    assert!(contents.contains("\"status\":\"dry_run\""));
    assert!(contents.contains("\"amount\":250"));
    assert!(contents.contains("\"network\":\"eip155:84532\""));

    let records = AuditLog::read_from(&audit_path).expect("read audit log");
    assert_eq!(records.len(), 2);
    assert_eq!(records[0].status, "pending");
    assert_eq!(records[0].tx_hash, None);
    assert_eq!(records[1].status, "dry_run");
    assert!(records[1].tx_hash.is_some());
    assert_eq!(client.spent_today(), 250);
}

#[test]
fn rejects_mainnet_network_before_payment_call() {
    let temp = TempDir::new();
    let audit_path = temp.file("audit.jsonl");
    let client = PaymentClient::new(RecordingAdapter::default(), policy(1_000, 5_000), &audit_path)
        .expect("construct client");

    let error = client
        .pay(&request("https://api.example.test/data", "eip155:8453", 1))
        .expect_err("mainnet must be rejected");

    assert!(matches!(error, PaymentError::InvalidRequest(_)));
    assert_eq!(client.adapter().calls.load(Ordering::SeqCst), 0);
}

#[test]
fn preserves_dry_run_limit_boundary_behavior() {
    let temp = TempDir::new();
    let audit_path = temp.file("audit.jsonl");
    let client = PaymentClient::new(DryRunAdapter::default(), policy(1_000, 1_000), &audit_path)
        .expect("construct client");

    client
        .pay(&request("https://api.example.test/data", "eip155:84532", 1_000))
        .expect("amount equal to both limits is allowed");
    assert_eq!(client.spent_today(), 1_000);

    let error = client
        .pay(&request("https://api.example.test/data", "eip155:84532", 1))
        .expect_err("next amount exceeds daily limit");
    assert!(matches!(
        error,
        PaymentError::Policy(PolicyError::DailyLimitExceeded { .. })
    ));
}

#[allow(dead_code)]
fn assert_path(path: &Path) {
    assert!(path.exists());
}
