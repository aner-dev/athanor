use agent_x402::config::{request_from_env, AgentConfig};
use agent_x402::{DryRunAdapter, PaymentClient};
use std::error::Error;
use std::process::ExitCode;

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("agent-x402: {error}");
            ExitCode::FAILURE
        }
    }
}

fn run() -> Result<(), Box<dyn Error>> {
    let config = AgentConfig::from_env()?;
    if !config.vault_path.is_dir() {
        return Err(format!(
            "OWS vault path is not a directory: {}",
            config.vault_path.display()
        )
        .into());
    }

    let request = request_from_env(&config)?;
    let adapter = DryRunAdapter::from_vault(config.vault_path.clone(), config.wallet.clone());
    let client = PaymentClient::new(adapter, config.policy, &config.audit_path)?;
    let outcome = client.pay(&request)?;

    let tx_hash = outcome.tx_hash.unwrap_or_else(|| "-".to_string());
    println!("status={} tx_hash={}", outcome.status, tx_hash);
    Ok(())
}
