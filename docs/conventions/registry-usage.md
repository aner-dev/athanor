# Container Image Registry Usage Strategy

## Principle
All container images used in the cluster must come exclusively from the private Forgejo container registry (`tu-registro.forgejo.local`). No workload may pull images directly from public registries (Docker Hub, Quay.io, etc.) without explicit approval and traceability.

## SSOT Strategy (Option B: containerd mirroring without public fallback)

### Workflow
1. **Explicit Approval**  
   Before using any container image, it must be manually pushed to the private Forgejo registry as an act of deliberate approval:
   ```bash
   # Pull image for review (in isolated environment)
   podman pull <public-image>
   
   # Tag for private registry
   podman tag <public-image> tu-registro.forgejo.local/<path>:<tag>
   
   # Push to private registry (approval act)
   podman push tu-registro.forgejo.local/<path>:<tag>
   ```

2. **Usage in Manifests**  
   HelmRelease/Kustomization files **may use public references** (e.g., `docker.io/alpine:latest`) because containerd redirects them to the private registry. Alternatively, direct private references (e.g., `tu-registro.forgejo.local/alpine:latest`) may be used.
   
   - **Manifests express intent**: "I need the `alpine` image"  
   - **Infrastructure defines implementation**: "Get it from our private SSOT registry"

3. **Containerd Configuration (on each node)**  
   ```toml
   [plugins."io.containerd.grpc.v1.cri".registry.mirrors]
     [plugins."io.containerd.grpc.v1.cri".registry.mirrors."docker.io"]
       endpoint = ["https://tu-registro.forgejo.local"]
     [plugins."io.containerd.grpc.v1.cri".registry.mirrors."quay.io"]
       endpoint = ["https://tu-registro.forgejo.local"]
     [plugins."io.containerd.grpc.v1.cri".registry.mirrors."ghcr.io"]
       endpoint = ["https://tu-registro.forgejo.local"]
     # Add other approved public registries as needed
   
   # CRITICAL: No public fallbacks configured
   # If an image is not in the private registry, pull fails immediately (zero external egress)
   
   [plugins."io.containerd.grpc.v1.cri".registry.configs]
     [plugins."io.containerd.grpc.v1.cri".registry.configs."tu-registro.forgejo.local".tls]
       # Configure TLS as needed (self-signed/internal CA)
       insecure_skip_verify = true  # Example for self-signed; adjust per your setup
   ```

### Benefits Aligned with Project Constraints
- **Air-Gapped by Design**: Once critical images are pushed to the private registry, **no workload requires external internet access** for image pulls (all traffic stays within the cluster via the private registry).
- **Aligns with SOPS/Teller**: Nothing is implicit; every image requires explicit approval (manual push) before use—exactly like secret management.
- **Traceable History**: `git log` shows when images were approved/pushed (via commit of push documentation or manifest updates).
- **Reduced Git Noise**: Registry configuration changes require updating only `/etc/containerd/config.toml` (one file), not dozens of manifests.

### Relationship to Other Strategies
- **Networking**: The private registry is an approved egress destination in workload Cilium Network Policies (e.g., Forgejo Runner's CNP).
- **Security**: Ensures only vetted images run in the cluster; prevents exposure to unvetted public registry vulnerabilities.
- **Observability**: Successful/failed pulls can be monitored via containerd logs (if configured).

> 💡 **Air-Gapped Note**: This strategy enables indefinite cluster operation without external internet access, provided the private registry remains updated with approved images.