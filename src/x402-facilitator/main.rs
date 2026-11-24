use anyhow::Result;
use axum::{routing::get, Router};
use prometheus_client::encoding::text::encode;
use std::collections::HashMap;
use std::sync::Arc;
use tokio::net::TcpListener;
use tracing::{info, Level};
use tracing_subscriber::EnvFilter;

use x402_facilitator_local::{FacilitatorLocal, handlers};
use x402_types::chain::{ChainRegistry, FromConfig};
use x402_types::scheme::{SchemeBlueprints, SchemeRegistry};
use x402_chain_eip155::chain::Eip155ChainProvider;
use x402_chain_eip155::V2Eip155Exact;

mod chain_provider;
mod config;
mod metrics;
mod schemes;
mod shutdown;

use chain_provider::ChainProvider;
use config::FacilitatorConfig;
use metrics::Metrics;
use shutdown::shutdown_signal;

#[tokio::main]
async fn main() -> Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(EnvFilter::from_default_env())
        .with_max_level(Level::INFO)
        .init();

    let config_path = std::env::var("FACILITATOR_CONFIG_PATH")
        .unwrap_or_else(|_| "/etc/facilitator/config.toml".to_string());

    info!("Loading facilitator config from: {}", config_path);
    let facilitator_config = FacilitatorConfig::load(&config_path)?;

    info!("Building chain registry...");
    let chain_configs = facilitator_config.to_x402_chain_configs()?;
    let mut providers = HashMap::new();
    for (chain_id, chain_config) in chain_configs {
        let provider = Eip155ChainProvider::from_config(&chain_config)
            .await
            .map_err(|e| anyhow::anyhow!("Failed to create provider: {}", e))?;
        providers.insert(chain_id, ChainProvider::new(provider));
    }
    let chain_registry = ChainRegistry::new(providers);

    // Use ChainProvider as the provider type for SchemeBlueprints
    let scheme_blueprints = SchemeBlueprints::<ChainProvider>::new()
        .and_register(V2Eip155Exact);

    info!("Building scheme registry...");
    let scheme_configs = facilitator_config.to_x402_scheme_configs()?;
    let scheme_registry = SchemeRegistry::build(chain_registry, scheme_blueprints, &scheme_configs);

    let facilitator = FacilitatorLocal::new(scheme_registry);
    let state = Arc::new(facilitator);

    let metrics = Arc::new(Metrics::default());

    let app = build_app(state, metrics);

    let listener = TcpListener::bind("0.0.0.0:8080").await?;
    info!("x402 facilitator listening on http://0.0.0.0:8080");

    axum::serve(listener, app)
        .with_graceful_shutdown(shutdown_signal())
        .await?;

    Ok(())
}

fn build_app(
    state: Arc<FacilitatorLocal<SchemeRegistry>>,
    metrics: Arc<Metrics>,
) -> Router {
    // handlers::routes() already serves /health; add only our custom route.
    handlers::routes()
        .with_state::<Arc<Metrics>>(state)
        .route("/metrics", get(metrics_handler))
        .with_state(metrics)
}

async fn metrics_handler(
    axum::extract::State(metrics): axum::extract::State<Arc<Metrics>>,
) -> String {
    let mut buf = String::new();
    encode(&mut buf, &metrics.registry).unwrap();
    buf
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum_test::TestServer;

    fn test_server() -> TestServer {
        let state = Arc::new(FacilitatorLocal::new(SchemeRegistry::default()));
        let app = build_app(state, Arc::new(Metrics::default()));
        TestServer::new(app)
    }

    #[tokio::test]
    async fn test_application_health_route_is_registered_once() {
        let server = test_server();

        let health = server.get("/health").await;
        let supported = server.get("/supported").await;
        assert_eq!(health.status_code(), 200);
        assert_eq!(supported.status_code(), 200);
        assert_eq!(health.text(), supported.text());
    }

    #[tokio::test]
    async fn test_metrics_route_still_works() {
        let server = test_server();

        let response = server.get("/metrics").await;
        assert_eq!(response.status_code(), 200);
        assert!(response.text().contains("x402_payments_total"));
    }
}