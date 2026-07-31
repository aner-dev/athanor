# 🚀 Future Roadmap: AI & GPU Acceleration

When integrating local LLMs or hardware-accelerated pipelines into the CI engine:

1. **Scheduling Constraints:** We must implement Forgejo's compound label filtering matching syntax (`runs-on: [docker, gpu]`) to guarantee high-performance model evaluations are pinned exclusively to GPU-capable nodes.
2. **Cluster Runtime Configuration:** To allow the runner pod to safely access the host's hardware acceleration layers, we will need to swap the standard low-level container runtime (`runc`) configuration to support the **NVIDIA Container Toolkit OCI runtime runtime wrapper** (`nvidia-container-runtime`) inside K3s.
# flux-schema (flux cli plugin)
#TODO: 
- schema validations on forgejo actions CI pipelines == `flux schema`
- [ ] install & integrate it
