# Kata Containers isolation criterion (workload-agnostic, DEFERRED)

Status: **deferred, not rejected**. Adopt iff ALL three adoption gates pass (§4). Revisit triggers in §5.

## 1. Threat model decides, not technology

- Tenants are you (own code, own images, no untrusted PRs) → **runc**. No adversary, no boundary to buy.
- Tenants are your users but you control the runtime (CI executing PR code you didn't write) → VM boundary earns its keep: a compromised dependency PR becomes a dead throwaway VM, not a cluster-level event.
- Kata stops **kernel escapes** (guest kernel per sandbox). gVisor stops container escapes only — its sentry IS the kernel surface. Different guarantees, different prices (§3).

## 2. What Kata is (and the integration-path correction)

One pod sandbox = one lightweight microVM. KVM under every supported hypervisor (QEMU mature, Cloud Hypervisor + Dragonball low-overhead, Firecracker partial CRI). OCI/shimv2 compatible; needs `/dev/kvm` on every host (present here: bare metal, `crw-rw-rw- root kvm`).

Two integration paths — pick by how jobs spawn, they are NOT interchangeable:
- **Jobs are K8s pods** (k8s-native runners): `RuntimeClass` per pod (`kata-qemu`, `kata-clh`, `kata-dragonball`), mixable **by trust level** (VM-isolated + plain runners side by side).
- **Jobs spawn via engine API** (our Forgejo act runner today: daemon + sibling containers through a socket translating to containerd ops, podman/docker-socket model): Kata = **engine runtime config** (`--add-runtime kata`), NOT a RuntimeClass — RuntimeClass never touches engine-spawned containers. Upstream ships NO native K8s backend for the runner (re-check before relying — last known position favors a future plugin architecture, unimplemented), so the honest paths are engine-runtime workaround, experimental third-party executors, or wait. Switching architectures (engine jobs → k8s pods) is a migration, not a flag.

Fail-closed is mandatory: if the shim or `/dev/kvm` is missing the runner must REFUSE to start. Silently falling back to runc while config claims VM isolation is the worst outcome.

## 3. Measured costs (sources below — sustained costs, not just boot)

| Signal | runc | kata (QEMU) | Note |
|---|---|---|---|
| Job create end-to-end | ~200 ms | ~2.5 s (12×) | one-time guest boot |
| File create 3k / read 3k | 645 / 79 ms | 5.2 s / 2.9 s (**8–37×, sustained**) | lands on exactly what CI does most: checkouts, installs, builds |
| Idle RSS per job | ~14 MB | ~313 MB (**23×**) | ~1.2 GiB extra headroom per 4 concurrent jobs |
| Rust compile | 7.5 s | 10.2 s (1.35×) | amortizes over long builds; sub-minute jobs feel all of it |
| Pod Overhead declared | — | 320Mi + 250m (qemu) / 130Mi (clh) | scheduler-visible via RuntimeClass |
| Default VM memory | — | 2048 MiB (+ hotplug) | `/dev/shm` must be sized to match or VMs SIGBUS while the scheduler still sees free RAM |

gVisor for reference: ~14–18 MB, ~50 ms cold start, worse than Kata on compile-heavy loads, zero kernel-escape protection, partial syscall compat (emulated kernel — check workload syscalls). academia idle-mem: gVisor 14 MB vs Kata 143 MB. Second-source ranges (sandbox-pod benchmarks, unsourced methodology — same order of magnitude, wider spread): idle ~85 MiB → ~205–245 MiB (2.4–2.9×), idle CPU ~5m → ~45–85m (9–17×), density on 32 GiB ≈ 300 → ~100 pods.

Node math for this fleet (27 GB total, ~16 avail, 12 CPU, single node): feasibility PROVEN (`/dev/kvm` present), economics FAIL on threat model, not hardware. Per-job overhead × concurrency must fit free headroom AFTER kube/system reservations — re-run this math if concurrency grows.

## 4. Adoption gates (ALL must pass)

1. **Adversary exists**: untrusted code executes here (public PRs, multi-tenant jobs, compliance mandate). Today: NO.
2. **Headroom math passes**: §3 numbers × planned concurrency ≤ free headroom. Recompute, never assume.
3. **Fail-closed wired**: missing shim/KVM refuses start, alert fires. Silent runc fallback is a defect, not a degradation.

## 5. Revisit triggers

First untrusted CI contributor · public-repo PRs · compliance VM-boundary requirement · runner gains native K8s support (re-check upstream — none as of writing) · second node (headroom changes the math). gVisor BEFORE Kata if the threat is container-escape-only. Lighter check first: PSS `baseline` honesty + seccomp `RuntimeDefault` everywhere (cheap, already the house direction).

## Sources

- Architecture: https://katacontainers.io/ · https://github.com/kata-containers/kata-containers/blob/main/docs/design/architecture/README.md · virtualization: https://kata-containers.github.io/kata-containers/design/virtualization/ · install (kata-deploy Helm, /dev/kvm, RuntimeClass): https://kata-containers.github.io/kata-containers/installation/
- Pod Overhead + `/dev/shm` trap: https://kata-containers.github.io/kata-containers/how-to/how-to-use-virtio-fs-with-kata/
- CI measurements (runc-vs-kata table, fail-closed rule): https://github.com/ephpm/ephemerd/pull/155
- Forgejo Actions + Kata on k8s, threat-model-first + cost honesty: https://podesta.ai/blog/microvm-isolation-for-ci-runners/ (2026-05)
- Firecracker/Kata CI pattern, mix-by-trust, 10–20 h/mo ops: https://www.systemshardening.com/articles/cicd/firecracker-kata-ci-runners/ (2026-04)
- Runtime security/perf study (Kata most layers, 143 MB idle, gVisor 14 MB): https://cristian.kleinlabs.eu/publications/mascots2020_container_runtime_security.pdf
