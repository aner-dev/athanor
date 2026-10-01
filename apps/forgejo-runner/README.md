# 🚀 Future Roadmap: AI & GPU Acceleration

When integrating local LLMs or hardware-accelerated pipelines into the CI engine:

1. **Scheduling Constraints:** We must implement Forgejo's compound label filtering matching syntax (`runs-on: [docker, gpu]`) to guarantee high-performance model evaluations are pinned exclusively to GPU-capable nodes.
2. **Cluster Runtime Configuration:** To allow the runner pod to safely access the host's hardware acceleration layers, we will need to swap the standard low-level container runtime (`runc`) configuration to support the **NVIDIA Container Toolkit OCI runtime runtime wrapper** (`nvidia-container-runtime`) inside K3s.
# flux-schema (flux cli plugin)
#TODO: 
- schema validations on forgejo actions CI pipelines == `flux schema`
- [ ] install & integrate it
# Digest Reference

|Label|Digest|
|---|---|
|`ubuntu-latest` / `ubuntu-noble`|`sha256:008173c23f95b170204355c12626cb5a965d779a7e1283b09e9cffbb1bf33ca3`|
|`alpine-latest`|`sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6`|
|`debian-slim`|`sha256:3783cc01769c7b2b1b83a5c5ad96c815348e28ed7da68e2e3687004faa906251`|
|`wolfi-base`|`sha256:1d95114038f76513a9ace6fca107d5582b08c65981f81f61cb56bf7fd2ef216d`|

