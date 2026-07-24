# networking 
## forward proxy 
> [!NOTE]
> **Egress Proxying & Anonymization Architecture**
> - **Current Implementation:** Outbound HTTP/HTTPS requests (repository mirrors, external webhooks) are routed through an egress forward proxy (`PROXY_URL`) to mask host origin telemetry and IP addresses when syncing with public platforms (e.g., Codeberg, GitHub).
> - **SSH Protocol Caveat:** Forgejo's `[proxy]` configuration applies strictly to HTTP/HTTPS traffic. Any mirror sync using SSH (`git@...`) bypasses `PROXY_URL` and executes directly on Port 22.
> - **Cilium eBPF Requirement:** Local proxy pod endpoints must be explicitly permitted in `CiliumNetworkPolicy` (`egress.toEndpoints`), otherwise eBPF kernel filters will drop connection packets prior to proxy encapsulation.
> - **Testing Plan:** Latency impacts on background mirror syncs and SSH transport behaviors are slated for benchmarking post-deployment.

# storage 
## backup
- [ ] implement a simple `CronJob` or use Forgejo’s built-in `forgejo dump` utility to periodically back up the `/data/git` repositories folder directly to an external or offsite location.

# ssh `loadbalancer`
- I don't need to expose the ssh service through a `type: loadBalancer` service due to headscale & HTTPS over SSH. 
- exposing an `ssh port` is a high security risk 
- it actually is the most widely attacked port of the internet
# Storage
- `kind: Pooler`: `PgBouncer` should wait until experiencing a connection timeout after deploying forgejo.
- isn't necessary nor is it suitable to deploy now.

