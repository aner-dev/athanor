use x402_facilitator_local::util::SigDown;

pub async fn shutdown_signal() {
    let sig_down = SigDown::try_new().expect("Failed to create signal handler");
    sig_down.cancellation_token().cancelled().await;
}