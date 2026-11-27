# Kata Containers isolation criterion (workload-agnostic, DEFERRED)

**Status:** deferred, not rejected. Adopt iff ALL gates in §7 pass. Revisit triggers in §9.

**Last reassessed:** 2026-10-21 (upstream 4.2.0/4.3.0 + this repo's runner re-grounded
against the live host). Previous version: 2026-10-06. What changed and why: §12.

**Why this file exists:** it is the SSOT for "should CI jobs run inside a VM". It answers
for *this* cluster, not in general. The decision it currently records is **defer** — with the
specific, re-checkable reasons in §3 and §7, and the cheaper hardening that is reachable
today in §8.

---

## 1. Threat model decides, not technology

- Tenants are you (own code, own images, no untrusted PRs) → **runc**. No adversary, no boundary to buy.
- Tenants are your users but you control the runtime (CI executing PR code you didn't write) → VM boundary earns its keep: a compromised dependency PR becomes a dead throwaway VM, not a cluster-level event.
- Kata stops **kernel escapes** (guest kernel per sandbox). gVisor stops container escapes only — its sentry IS the kernel surface. Different guarantees, different prices (§5).

## 2. What Kata is (upstream state, 2026)

One pod sandbox = one lightweight microVM with its own guest kernel. KVM under every
supported hypervisor (QEMU mature, Cloud Hypervisor + Dragonball low-overhead, Firecracker
partial CRI). Needs `/dev/kvm` on every host.

| Fact (2026) | Value | Source |
|---|---|---|
| Latest release | **4.3.0** (2026-10-20); 4.2.0 was 2026-09-15; monthly snapshots since 4.0.0 | [releases](https://github.com/kata-containers/kata-containers/releases), [4.2.0 notes](https://kata-containers.github.io/kata-containers/releases/4.2.0/) |
| Guest userspace | Ubuntu 26.04 across every image/initrd/arch (4.2.0) | [4.2.0 notes](https://kata-containers.github.io/kata-containers/releases/4.2.0/) |
| Shims | `runtime-rs` (Rust, containerd shim v2) is default/recommended since 4.0.0; the Go `src/runtime` is shipped but **deprecated, no new features** | [installation](https://kata-containers.github.io/kata-containers/installation/) |
| Hypervisor support | QEMU: all arches + GPU + TDX + SEV-SNP. Cloud Hypervisor / Firecracker / Dragonball / StratoVirt: `x86_64,aarch64` only, no GPU, no TEE | [hypervisors](https://kata-containers.github.io/kata-containers/hypervisors/) |
| K8s path | `kata-deploy` Helm chart; RuntimeClasses `kata-qemu-runtime-rs` (default), `kata-clh-runtime-rs`, `kata-dragonball`, plus opt-in `kata-qemu-snp/tdx/se-*` (TEE) and `kata-fc` | [kata-deploy runtimeclasses](https://kata-containers.github.io/kata-containers/kata-deploy-runtimeclasses/) |
| Node requirements | `/dev/kvm` (or `/dev/mshv`), `vhost_vsock` + `vhost_net`, K8s ≥1.22, containerd ≥2.1 recommended, Kata ≥3.12 for the Helm chart | [installation](https://kata-containers.github.io/kata-containers/installation/) |
| Engine path | containerd / `nerdctl` (recommended), **Docker ≥22.06** (`docker run --runtime io.containerd.kata.v2`), CRI-O. **Podman: not supported** | [Limitations](https://github.com/kata-containers/kata-containers/blob/main/docs/Limitations.md) |
| Rootless | Rootless VMM landed 2026-08 (runtime-rs #11678; QEMU rootless with `shared_fs=none` #13429). The shim and `virtiofsd` still run as root on the host | [rootless VMM](https://kata-containers.github.io/kata-containers/how-to/how-to-run-rootless-vmm/) |

## 3. The integration-path correction (2026-10-21) — read this before anything else

The 2026-10-06 version of this file said the two paths are "RuntimeClass for k8s-pod jobs"
vs. "engine runtime config for engine-spawned jobs, so `--add-runtime kata`". That was
directionally right and operationally wrong in two ways that matter:

**(a) Upstream does not support Podman at all.** Verbatim, from
[docs/Limitations.md](https://github.com/kata-containers/kata-containers/blob/main/docs/Limitations.md):
*"Currently Kata Containers does not support Podman."* The tracking issue
([#722](https://github.com/kata-containers/kata-containers/issues/722)) has been open since
2020; the underlying cause is that Podman never implemented the containerd **shim v2**
protocol that modern Kata requires ([podman#17070](https://github.com/containers/podman/issues/17070),
locked as stale; [podman#24587](https://github.com/containers/podman/issues/24587) closed as
stale). Kata 1.x had a plain OCI runtime binary that Podman could call; that line is
EOL and upstream calls its use "unsupported and highly discouraged". **Kata ≥2.x is
shim-v2-only, so the Podman path is closed upstream, not merely awkward.**

**(b) Our runner's engine IS Podman** (§4). So the cheap path does not exist; the two
surviving paths are both migrations.

| Path | Mechanism | Requirement | Our state (2026-10-21) | Verdict |
|---|---|---|---|---|
| **A. Engine, keep the runner** | Host engine gains a Kata runtime; `act_runner` passes it per job | Engine must speak shim v2: **Docker ≥22.06** or containerd+nerdctl. Podman is excluded upstream | Engine is **rootless Podman 6.1.4** | **Blocked** — requires replacing the host engine (rootful Docker on the node, or containerd+nerdctl), plus rootless-VMM caveats (§4, §6) |
| **B. K8s-native runner** | Jobs become pods; kubelet picks `runtimeClassName: kata-*` | A runner that creates pods instead of engine containers | `act_runner` has no k8s backend; Gitea/Gitea's request for an ARC-like backend is still an open feature request ([gitea#29567](https://github.com/go-gitea/gitea/issues/29567)) | **Blocked** — means replacing the runner, not configuring it |
| **C. Containerd on k3s, pods stay pods** | `kata-deploy` + containerd runtime config on the node | containerd ≥2.1, `/dev/kvm`, vhost modules | containerd 2.1.5 ✓, `/dev/kvm` ✓, vhost ✓, no kata binaries, no RuntimeClass in repo | **Possible in principle** — but it only isolates *pods*, and our CI jobs are not pods (§4). It buys nothing for CI as-is |

**No upstream commitment exists for Kata with any CI runner.** The only CI statement
upstream makes is a use-case, not an integration: IBM Cloud deploys Kata to secure its
Cloud Shell and CI/CD SaaS offerings
([katacontainers.io](https://katacontainers.io/use-cases/), [blog](https://katacontainers.io/blog/kata-containers-ibm-cloud-updates/)).
Kata's own CI is GitHub Actions running Kata's tests — Kata is *tested by* GHA, not
*isolating* GHA jobs. Treat "Kata + CI runner" as an integration **we would have to
build**, not one we would configure.

**Conclusion: for this repo, Kata-on-CI is not a flag, it is a runner+engine
re-architecture.** That is why the criterion stays deferred and why the reachable
hardening in §8 comes first.

## 4. What our CI runner actually is (repo-grounded, 2026-10-21)

This is the part that decides everything above, so it is stated with sources.

- **The runner pod is a client, not the sandbox.** `apps/forgejo-runner/base/helm-release.yaml:37-38` sets
  `DOCKER_HOST=unix:///run/user/1000/podman/podman.sock`, and `:145-150` mounts the
  **host** path `/run/user/1000/podman` (`hostPathType: Directory`) into the pod. The
  comment at `:63-68` says it outright: *"Jobs run outside the pod via podman socket … pod
  limits never give jobs more RAM"*.
- **Therefore CI job containers are siblings of the pod**, created by the node's own
  **rootless Podman** (measured on the node: `podman info` → `rootless=true`, runtime
  `runc`, overlay storage, `podman-api.pid` in `/run/user/1000/podman`). They are not in
  the pod's network namespace, not under the pod's securityContext, and not in the
  pod's cgroup.
- **The pod's isolation does not cover the jobs.** The pod has
  `runAsNonRoot, runAsUser 1000, seccompProfile: RuntimeDefault`, `allowPrivilegeEscalation: false`,
  `capabilities.drop: [ALL]` (`:18-23`, `:43-46`) — all of it applies to the *runner
  process*, not to the containers it spawns elsewhere.
- **The namespace is `pod-security.kubernetes.io/enforce: privileged`**
  (`apps/forgejo-runner/base/namespace.yaml:5-16`): PSS baseline and restricted both
  reject the `hostPath` volume type, so the runner pod is admitted outside the baseline.
  Job containers inherit that same host trust boundary, and they are not even subject to
  the pod's PSS label.
- **Cilium does not govern job traffic.** The runner's CNP
  (`apps/forgejo-runner/base/networking/cnp.yaml:13-48`) egresses the *pod* to
  `forgejo:3000` plus a `toFQDNs` allowlist. The comment at `:29-33` records that job-time
  `mise install --locked` *"runs on the HOST via the podman socket … never traverses this
  policy"*.
- **The runner's own knobs do not include a runtime.** `act_runner` 13.2.0's config
  surface under `container:` is `network`, `enable_ipv6`, `privileged`, `options`,
  `workdir_parent`, `valid_volumes`, `docker_host`, `force_pull`, `force_rebuild`
  ([config.example.yaml](https://code.forgejo.org/forgejo/runner/raw/branch/main/internal/pkg/config/config.example.yaml)).
  There is **no `runtime` key**. The only injection point is `container.options`
  ("other options to be used when the container is started"), which for a Docker engine
  could carry `--runtime io.containerd.kata.v2`; for Podman it could only select a plain
  OCI runtime binary (runc/crun/gVisor's `runsc`) — not a shim-v2 runtime.
- **The CI surface is checkout + bash gates.** `.forgejo/workflows/pr-gate.yaml` has 7 jobs,
  all `runs-on: debian-slim`; the only `uses:` step repo-wide is
  `actions/checkout@11d5960a…`; everything else is `run:` bash through
  `mise` + `scripts/*.sh` (`docs/conventions/ci-workflow-standard.md:33-48`). No service
  containers, no DinD, no matrix.
- **Capacity and shape:** `runner.capacity: 2`; the pod asks for 300m/384Mi and is limited
  to 1000m/768Mi, but those limits explicitly do not apply to the jobs.
- **Images:** job images are pulled by the **host** podman from
  `forgejo.athanor.local:9443/athanor/ci/*`, digests pinned in `runner.labels`
  (`helm-release.yaml:96-104`; SSOT: `docs/guides/ci-runner-images.md`). A Kata guest has
  its own rootfs and its own pull story — none of the current pinning, cache or
  `/tmp/actcache` behaviour transfers unchanged.

**Node facts (measured on `athanor-node-01`, the same host that runs the runner):**

| Fact | Value |
|---|---|
| Node | `Artix Linux`, kernel 7.1.9-artix1-2, k3s `v1.34.5+k3s1`, containerd `2.1.5-k3s1`, cgroup v2 |
| CPU / RAM | 12 threads (Ryzen 5 5600GT); 27 GiB total, ~12 GiB available at measurement time, 4 GiB swap |
| KVM | `/dev/kvm` present (`crw-rw-rw- 10,232`), `kvm_amd` loaded, `svm` CPU flag — **feasibility is proven, not assumed** |
| vhost | `/dev/vhost-net` and `/dev/vhost-vsock` present (`crw-rw-rw-`), so the vsock/net data path needs no extra kernel work |
| Kata installed? | **No.** No `kata-qemu`/`kata-clh`/`containerd-shim-kata-v2` binary, no `/opt/kata`, no `/etc/containers/runtimes.toml` (Podman has only `runc`) |
| Repo manifests | **No `RuntimeClass` object exists in the repo**; no Kata/gVisor DaemonSet, no `kata-deploy` |
| Taints / dedicated node | None. The runner shares the single untainted node with k3s and every workload |

**Headroom arithmetic for a hypothetical adoption (estimate, not a measurement):**
Kata's default VM memory is 2048 MiB; the qemu Pod Overhead is 320Mi + 250m; the shim and
`virtiofsd` add host processes per sandbox. Two concurrent Kata jobs (our `capacity: 2`)
⇒ roughly **2 × (2 GiB guest + ~0.3 GiB overhead) ≈ 4.6 GiB**, plus guest kernel and image
copies, against **~12 GiB available on the node that also runs the whole cluster**. That
fits, barely, and leaves nothing for the case where the node is already under pressure.
The `capacity: 2` figure is also a throughput cliff: each Kata job pays a guest boot plus
a sustained file-I/O penalty (§5) on exactly the checkout/install-heavy steps our
workflows are made of.

## 5. Measured costs (sources below — sustained costs, not just boot)

| Signal | runc | kata (QEMU) | Note |
|---|---|---|---|
| Job create end-to-end | ~200 ms | ~2.5 s (12×) | one-time guest boot |
| File create 3k / read 3k | 645 / 79 ms | 5.2 s / 2.9 s (**8–37×, sustained**) | lands on exactly what CI does most: checkouts, installs, builds |
| Idle RSS per job | ~14 MB | ~313 MB (**23×**) | ~1.2 GiB extra headroom per 4 concurrent jobs |
| Rust compile | 7.5 s | 10.2 s (1.35×) | amortizes over long builds; sub-minute jobs feel all of it |
| Pod Overhead declared | — | 320Mi + 250m (qemu) / 130Mi (clh) | scheduler-visible via RuntimeClass |
| Default VM memory | — | 2048 MiB (+ hotplug) | `/dev/shm` must be sized to match or VMs SIGBUS while the scheduler still sees free RAM |

Source of the table: a single measured comparison from the ephemeralerd CI project
([PR #155](https://github.com/ephpm/ephemerd/pull/155)) — one methodology, one fleet, and
the only idle/working split we could source. Vendor numbers for 2026 differ wildly
(Kata boot "100–500 ms" QEMU / "~200–350 ms" Kata with agent overhead, ~100–180 MB/pod
[securemachinery](https://securemachinery.com/2026/07/04/kata-containers-vs-gvisor-security-architecture-performance-full/);
Firecracker ~110–140 ms / Cloud Hypervisor ~180–240 ms
[safeguard.sh](https://safeguard.sh/resources/blog/firecracker-vs-cloud-hypervisor-vs-kata-buyer-guide-2026)).
Those are vendor claims with undisclosed harnesses — use the table above for arithmetic,
not the blog numbers.

gVisor for reference: ~14–18 MB, ~50 ms cold start, worse than Kata on compile-heavy
loads, zero kernel-escape protection, partial syscall compat (emulated kernel — check
workload syscalls). academia idle-mem: gVisor 14 MB vs Kata 143 MB. Second-source ranges
(sandbox-pod benchmarks, unsourced methodology — same order of magnitude, wider spread):
idle ~85 MiB → ~205–245 MiB (2.4–2.9×), idle CPU ~5m → ~45–85m (9–17×), density on
32 GiB ≈ 300 → ~100 pods.

Node math for this fleet (27 GiB total, ~12 GiB available, 12 threads, single untainted
node): feasibility **PROVEN** (`/dev/kvm` + vhost present), economics **FAIL on threat
model**, not hardware. Per-job overhead × concurrency must fit free headroom AFTER
kube/system reservations — re-run this math if concurrency grows.

## 6. What Kata does and does not protect against (2026 security record)

Kata is a real boundary, but it is a **recently-patched** one, and its own history is the
argument for caution:

| Advisory | Impact | Fixed in |
|---|---|---|
| [GHSA-fgm4-mv68-h344](https://github.com/kata-containers/kata-containers/security/advisories/GHSA-fgm4-mv68-h344) (2026-07-21) | Dragonball `virtio-blk` missing bounds check → **guest-to-host escape**; affected ≥3.0.0 | 4.0.0 |
| [CVE-2026-24834](https://github.com/advisories/GHSA-wwj6-vghv-5p64) (2026-02-20) | Cloud Hypervisor `virtio-pmem` + DAX read-only bypass → guest root RCE | upstream CLH |
| 4.3.0 release notes (2026-10-20) | Permissive annotation allowlist (CVSS 7.9, "requires review of existing installations") + Dragonball guest-to-host escape via OOB memory access in several virtio drivers (CVSS 6.4) | 4.3.0 |

**Two guest-to-host escapes in 2026, both in the Rust VMMs (Dragonball, Cloud Hypervisor),
both of which upstream recommends for low overhead.** If a VM boundary is ever bought here,
the choice is **QEMU** (mature, GPU/TEE-capable, not implicated in these escapes), and the
minimum acceptable version is **≥4.3.0**. That is a stronger argument than the generic
"Kata stops kernel escapes" line this file used to lead with.

Kata does **not** protect against: VMM escape in general (see above), host-kernel reach via
the VMM/virtio path, side channels, supply chain, a mis-set RuntimeClass, or a workload
that gets host devices passed in. `securityContext.privileged=true` in Kata means
"elevated caps *inside the guest*" — host devices are not passed through by default
([Limitations](https://github.com/kata-containers/kata-containers/blob/main/docs/Limitations.md)).
Confidential computing (CoCo: nydus guest-pull + Trustee attestation, TEE via
`kata-qemu-snp/tdx/se-*`) is a different, much larger project — and it only applies to the
QEMU classes.

K8s-specific limitations that would bite a future migration, quoted from upstream
[Limitations](https://github.com/kata-containers/kata-containers/blob/main/docs/Limitations.md):
`hostNetwork` unsupported (and may break host networking); network-namespace sharing
(`--net=container:`) unsupported; `volumeMount.subPath` unsupported; block-backed `emptyDir`
ignores `sizeLimit` (sizes to the host FS — ~0.08% ext4 metadata overhead, ~2.5 GB on a
2.9 TB FS, so kubelet can evict on a nearly-empty volume, upstream
[#2438](https://github.com/kata-containers/kata-containers/issues/2438)); `proc`/`sysfs`
bind mounts restricted (CVE-2019-16884/19921).

## 7. Adoption gates (ALL must pass)

1. **Adversary exists**: untrusted code executes here (public PRs, multi-tenant jobs, compliance mandate). Today: **NO** — single operator, own repository, no external contributors.
2. **Headroom math passes**: §4/§5 numbers × planned concurrency ≤ free headroom, recomputed against the live node — and against the fact that the runner shares the node with the whole cluster. Today: fits at `capacity: 2`, with no margin.
3. **Fail-closed wired**: missing shim/KVM refuses start, alert fires. Silent runc fallback is a defect, not a degradation. Today: **NOT WIRED** — there is no Kata deployment to fail closed, and the runner's `container.options`/engine path has no runtime assertion.
4. **A supported path exists** (added 2026-10-21): the engine or runner can actually speak Kata — Podman cannot (§3), and the pod-job path requires a runner that creates pods. Today: **NO** — this is the blocking gate, and it is a *migration* gate, not a configuration gate.
5. **Version and VMM floor** (added 2026-10-21): ≥4.3.0 (fixes the 2026-10-20 annotation-allowlist CVSS 7.9 and the Dragonball virtio OOB escape) and **QEMU**, not Dragonball/CLH, given the 2026 escape record in §6.

Gates 4 and 5 are the reason this file says "deferred" rather than "rejected": the
obstacles are removable, but they are removable only by replacing the engine or the runner.

## 8. What is reachable today (do this before spending anything on Kata)

Ordered by cost per unit of risk removed:

1. **gVisor (`runsc`) as the Podman OCI runtime.** `runsc` is a plain OCI runtime binary, so
   it fits the engine model we already have: register it in Podman's runtime config
   (`/etc/containers/runtimes.toml` or `containers.conf`) and select it per job through
   `act_runner`'s `container.options` (`--runtime runsc`). No shim v2, no engine swap, no
   runner swap. gVisor's own docs cover the rootless story
   ([gvisor.dev rootless](https://gvisor.dev/docs/user_guide/rootless/)); Podman runtime
   registration is a documented pattern
   ([gvisor#3053](https://github.com/google/gvisor/issues/3053)). It does **not** stop kernel
   escapes (its Sentry is the kernel surface), it costs I/O tax on syscall-heavy work
   (vendor: 5–15% syscall-heavy, 10–30% I/O), and its syscall coverage is partial (~240/400)
   — so validate against `mise install --locked` and `actions/checkout` before believing it.
   This is the right first experiment precisely because it is cheap to abandon.
2. **Re-establish the network boundary for job containers.** Job traffic never traverses
   the runner's CNP (§4). If job containers are ever untrusted, that is the first hole to
   close, and it is cheaper than any VM.
3. **PSS/seccomp honesty for the job plane.** The runner namespace is `privileged` and the
   jobs are outside the pod's `securityContext` entirely. Cheapest improvements: the
   runner's own container already lacks `readOnlyRootFilesystem` (known finding), and the
   job plane is currently ungoverned by any Pod Security Standard.
4. **Only then:** revisit §3 (path A: replace the host engine with Docker ≥22.06 or
   containerd+nerdctl, then pass `--runtime io.containerd.kata.v2` through
   `container.options`) versus §3 (path B: replace the runner with a pod-creating one and
   use `RuntimeClass`).

## 9. Revisit triggers

First untrusted CI contributor · public-repo PRs · compliance VM-boundary requirement ·
the runner's engine changes away from Podman (path A unblocks) · the runner gains a native
K8s/pod backend (path B unblocks) · a second node appears (headroom math changes) · Kata
≥4.4 with a documented fix for the 2026 Dragonball/CLH escape class. gVisor BEFORE Kata if
the threat is container-escape-only. Lighter check first: PSS `baseline` honesty + seccomp
`RuntimeDefault` everywhere (cheap, already the house direction — see
`docs/guides/security-baseline.md`).

## 10. If it is ever adopted: the concrete first steps (sketch, non-normative)

1. Decide the path (§3): engine swap (A) or runner replacement (B). Nothing else works.
2. Install Kata on the node: binaries + `containerd-shim-kata-v2` (or the `runtime-rs`
   shim) and a `configuration-qemu.toml`; upstream install path is the tarball/Helm chart
   ([installation](https://kata-containers.github.io/kata-containers/installation/)).
   Arch/Artix has no packaged Kata (the host's package manager offers none) — expect a
   manual tarball install, not a distro package.
3. Node prerequisites are already met and must stay asserted: `/dev/kvm`,
   `/dev/vhost-net`, `/dev/vhost-vsock` present; `kvm_amd` loaded. Add a startup check
   that **refuses to start** when they are missing (gate 3).
4. K8s path only: `kata-deploy` (it can extend the k3s/rke2 containerd base template
   rather than replacing it, upstream
   [PR #12488](https://github.com/kata-containers/kata-containers/pull/12488)), plus a
   `RuntimeClass` and node taints/labels so Kata jobs land on a dedicated node — the
   current single untainted node has no room for a second isolation tier.
5. Re-measure the CI cost on **our** workload: guest boot per job, the `actions/checkout`
   step, and `mise install --locked` — the two steps our workflows actually run. Use the
   same before/after method as the §5 table, on our own numbers, not vendor blogs.
6. Size `/dev/shm` for the guest or the VM dies with SIGBUS while the scheduler still sees
   free RAM ([virtio-fs guide](https://kata-containers.github.io/kata-containers/how-to/how-to-use-virtio-fs-with-kata/)).

## 11. Sources

**Upstream**
- Releases: https://github.com/kata-containers/kata-containers/releases · 4.2.0: https://kata-containers.github.io/kata-containers/releases/4.2.0/ · 4.3.0: https://kata-containers.github.io/kata-containers/releases/4.3.0/
- Installation (shims, node reqs, Docker path): https://kata-containers.github.io/kata-containers/installation/
- Limitations (Podman unsupported, hostNetwork, subPath, emptyDir sizeLimit, privileged): https://github.com/kata-containers/kata-containers/blob/main/docs/Limitations.md
- Hypervisors: https://kata-containers.github.io/kata-containers/hypervisors/ · https://github.com/kata-containers/kata-containers/blob/main/docs/hypervisors.md
- kata-deploy RuntimeClasses: https://kata-containers.github.io/kata-containers/kata-deploy-runtimeclasses/
- Rootless VMM: https://kata-containers.github.io/kata-containers/how-to/how-to-run-rootless-vmm/ · PR https://github.com/kata-containers/kata-containers/pull/13429
- Security advisories: https://github.com/kata-containers/kata-containers/security/advisories · GHSA-fgm4-mv68-h344 · https://github.com/advisories/GHSA-wwj6-vghv-5p64
- Podman gap: https://github.com/kata-containers/kata-containers/issues/722 · https://github.com/containers/podman/issues/17070 · https://github.com/containers/podman/issues/24587
- CI/backend gap: https://github.com/go-gitea/gitea/issues/29567 · https://gitea.com/endeavor/act_runner/src/branch/main/examples/kubernetes
- Use case (not integration): https://katacontainers.io/use-cases/ · https://katacontainers.io/blog/kata-containers-ibm-cloud-updates/
- Virtualization / virtio-fs / `/dev/shm`: https://kata-containers.github.io/kata-containers/design/virtualization/ · https://kata-containers.github.io/kata-containers/how-to/how-to-use-virtio-fs-with-kata/
- CI measurements (runc-vs-kata table, fail-closed rule): https://github.com/ephpm/ephemerd/pull/155
- Runtime security/perf study (Kata most layers, 143 MB idle, gVisor 14 MB): https://cristian.kleinlabs.eu/publications/mascots2020_container_runtime_security.pdf

**Alternatives**
- gVisor security model: https://gvisor.dev/docs/architecture_guide/security/ · rootless: https://gvisor.dev/docs/user_guide/rootless/ · Podman runtime registration: https://github.com/google/gvisor/issues/3053
- Firecracker vs Cloud Hypervisor vs Kata (vendor): https://opencomputer.dev/guides/firecracker-vs-cloud-hypervisor-vs-kata/ · https://edera.dev/stories/kata-vs-firecracker-vs-gvisor-isolation-compared
- KubeVirt (full-VM API, not a pod sandbox): https://kubevirt.io/user-guide/release_notes/
- PSS baseline/restricted (cheapest tier): https://kubernetes.io/docs/concepts/security/pod-security-standards/

**This repo**
- Runner manifest: `apps/forgejo-runner/base/helm-release.yaml`, `apps/forgejo-runner/base/namespace.yaml`, `apps/forgejo-runner/base/networking/cnp.yaml`
- Runner images SSOT: `docs/guides/ci-runner-images.md`; workflow doctrine: `docs/conventions/ci-workflow-standard.md`; security baseline: `docs/guides/security-baseline.md`
- Node inventory: `docs/guides/hardware-inventory.md`; capacity doctrine: `docs/conventions/hardware-limits.md`

## 12. Change log (what changed in the 2026-10-21 reassessment, and why)

| Change | Reason |
|---|---|
| §3 rewritten: the engine path is **closed upstream for Podman**, not merely awkward | Upstream `Limitations.md` + issue #722 + the podman shim-v2 gap; our engine is Podman |
| §3 gained path **C** (Kata for *pods* on k3s) | It is the only path the k3s node could actually host — and it isolates nothing in our CI, which is not pod-based. Stating it prevents a future session from "just enabling kata-deploy" and thinking CI got isolated |
| §4 added (repo-grounded runner model, with `path:line`) | The 2026-10-06 file asserted the engine model; this version measures it (host rootless Podman, jobs outside the pod, PSS privileged, CNP bypass, no `runtime` knob in `act_runner`) |
| §4 added the node table and the headroom estimate | The old file claimed KVM presence from an old observation; it is now measured on the live node, together with the "no Kata binaries, no RuntimeClass, no taints" facts |
| §6 added (2026 security record) and gate 5 | Two guest-to-host escapes in 2026 in the VMMs upstream recommends; "Kata stops kernel escapes" is not a sufficient security claim on its own |
| Gate 4 added (a supported path must exist) | A criterion that cannot say *how* is not a criterion; this gate makes the migration cost explicit |
| §8 added (what is reachable today, gVisor first) | The old file's "gVisor before Kata" was a preference; now it is a costed, engine-compatible first step that needs no migration |
| §10 added (first steps if ever adopted) | The old file had no path from decision to action; the 2026-10-06 session lost that context |
| §2/§5/§11 refreshed to 2026 upstream | 4.2.0/4.3.0, `runtime-rs` default, hypervisor matrix, and the vendor-vs-measured distinction in the cost table |
| **Unchanged** | The verdict (**deferred, not rejected**), the threat-model-first rule, the measured cost table, the three original adoption gates, and the fail-closed requirement |
