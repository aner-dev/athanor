use prometheus_client::metrics::{counter::Counter, histogram::Histogram};
use prometheus_client::registry::Registry;

pub struct Metrics {
    pub registry: Registry,
}

impl Metrics {
    pub fn new() -> Self {
        let mut registry = Registry::default();

        let payments_total: Counter<u64, std::sync::atomic::AtomicU64> = Counter::default();
        registry.register(
            "x402_payments_total",
            "Total number of x402 payments processed",
            payments_total.clone(),
        );

        let settlement_latency_seconds = Histogram::new(
            prometheus_client::metrics::histogram::exponential_buckets(0.001, 2.0, 20)
                .collect::<Vec<_>>(),
        );
        registry.register(
            "x402_settlement_latency_seconds",
            "Settlement latency in seconds",
            settlement_latency_seconds.clone(),
        );

        let errors_total: Counter<u64, std::sync::atomic::AtomicU64> = Counter::default();
        registry.register(
            "x402_errors_total",
            "Total number of x402 errors",
            errors_total.clone(),
        );

        Self { registry }
    }
}

impl Default for Metrics {
    fn default() -> Self {
        Self::new()
    }
}