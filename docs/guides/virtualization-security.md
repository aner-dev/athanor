# Virtualization + Security Guide (this cluster)

**Status:** living guide, created 2026-11-04. Answers A–D from the microVM
research session with verdicts, not vibes. Companion docs (not duplicated
here): `future-improvements/kata-containers-isolation.md` (CI-runner verdict:
**deferred**, stands), `hardware-inventory.md` (node facts + BIOS window),
`odd/tasks/gateway-envoy-deep-fix.md` T5 (KVM lane gates).

**Scope:** single-node homelab (`athanor-node-01`: Ryzen 5 5600GT 6c/12t,
27 GiB usable of 32 GB, Artix, kernel 7.1.9-artix1-2, k3s, rootless Podman
engine, kvm_amd + `/dev/kvm` present, qemu NOT installed).

## A. Can FOSS match Docker Sandboxes? (verdict: on Linux, yes on the boundary)

What `sbx` (2026) actually is: one microVM per agent session, own kernel, own
private Docker Engine, credential proxying, Kits (YAML env), `sbx move`
local↔cloud. Docker wrote a **new closed VMM** (not Firecracker) because
Firecracker "has no native support for macOS or Windows, full stop" — the new
VMM runs on Hypervisor.framework / WHP / **KVM**. On Linux the hypervisor
underneath is the same KVM you already have (Docker engineer comment,
news.ycombinator.com/item?id=49239751; docs.docker.com/ai/sandboxes/architecture).

| Layer | Docker sbx | Pure-FOSS equivalent on your node |
|---|---|---|
| Hardware boundary (own kernel) | Closed VMM on KVM | QEMU/KVM, Firecracker (Apache-2.0), Cloud Hypervisor (Apache-2.0) — **same boundary class** |
| Per-sandbox engine | Private Docker Engine per VM | containerd (CNCF) + nerdctl, or plain Docker engine (moby, Apache-2.0) *inside* a FOSS VM |
| Policy/kits/credential proxy | Kits YAML, deny-by-default, creds outside VM | Hand-rolled (libvirt hooks, cloud-init, network policy) — exists, less polished |
| Local↔cloud move | `sbx move`, metered cloud ($0.07–1.12/h) | None equivalent self-hosted; nearest is snapshot + redeploy (manual) |
| Auditability | Closed VMM, born 2026, unauditable | Firecracker: <10 CVEs lifetime, ~50k lines Rust. QEMU: ~2M lines C, mature, CVE'd but audited to death |

So: **no objectively-superior isolation technology** — the new VMM buys
*portability* (mac/Windows), not a stronger boundary than Firecracker/QEMU on
Linux. Docker's edge is product wrapper (one CLI, Kits, cloud burst,
governance upsell), and that wrapper costs an account tie-in (`sbx login`) on
a box whose philosophy is self-hosted and open. For a headless Artix homelab
the wrapper buys ~nothing; the boundary is fully replicable in FOSS. What has
**no** FOSS clone is `sbx move` + metered cloud — which you don't need.

Honest counterweight (Rye, 2026): sandboxes have an **eBPF visibility gap** —
your Hubble/monitor tooling doesn't see inside the guest. A repro VM for the
gateway stall would need its own observability (guest-side tcpdump/bpftool),
or you debug blind. Budget for that in T5 design.

## B. Resources: what fits today, what the BIOS window buys (verdict: measure, then size)

Host snapshot (2026-11-04): 27 Gi total, ~17 used (~60%+, incl. gentle-shell
sessions + k3s + desktop), ~9 avail, 4 GiB swap. **Nothing below is sizable
until re-measured at build time** — close idle gentle-shell sessions first;
each holds model/client state in RAM.

Per-tool steady-state cost (sources: kata doc §§4–5, sbx pricing page):

| Tool / flow | Cost per unit | × our concurrency | Fits today? |
|---|---|---|---|
| QEMU repro guest (4c/8G, 7.1.9 family) | ~8 GiB + host QEMU (~200–400 MB) | ×1 | **Barely** (9 avail — no margin; close shells first) |
| Kata job sandbox | 2 GiB guest + ~0.3 overhead | ×2 (runner capacity) ≈ 4.6 GiB | Yes, thin margin |
| gVisor `runsc` job | ~14–18 MB | ×2 | Trivially |
| Firecracker microVM (lean guest 512M–1G) | guest + ~100–180 MB VMM | ×2 ≈ 1.5–2.5 GiB | Yes |
| sbx local (ref: micro 1vCPU/2GB … XL 16/32) | 2–32 GiB (their sizes) | ×1 micro | Yes, but irrelevant (wrong tool + account-tied, §A) |

BIOS-window refinement (Engram-confirmed, `hardware-inventory.md:89-95`):
your "4G" is **~3 GiB net**, not 4 — VRAM carveout measured at **4 GiB**, plan
keeps **1 GiB** (headless minimum), reclaims ~3. One physical window does four
jobs: A-XMP 2667→3200 (also feeds the iGPU + memory-bandwidth-bound local LLM
inference), UMA 4G→1G (+~3 GiB), BIOS 2.I0→v2P2, crypttab `allow-discards` +
initramfs rebuild. **Security note for §D: v2P2 carries LogoFAIL, Sinkclose
and AGESA 1.2.0.F fixes — the BIOS update is a security patch, not just RAM
housekeeping.** After the window: ~12 avail → the QEMU guest fits with margin.

Sizing rule (binding): no VM/flavor decision without a fresh `free` +
`capacity-analyst` run at design time. Estimates above are planning inputs,
not approvals.

## C. Hype or future? (verdict: real trend, commercial push riding it)

Not smoke: the threat (autonomous agents with shell + secrets on the box) is
real, and containers share the host kernel — escapes arrive via a steady
trickle (user namespaces, overlayfs, cgroup handlers, eBPF, io_uring;
textbookoflinux container-boundary chapter). AWS Lambda/Fly.io already run
production on Firecracker; ECB guidance covers microVMs-vs-containers for
agents; 2026 buyer guides treat the three-way (Kata/Firecracker/gVisor) as a
standard build decision. MicroVM-per-untrusted-job is becoming the sane
default — that part is future, not fashion.

Not magic either: 2026 saw **two guest-to-host escapes** in the Rust VMMs
upstream recommends (Dragonball virtio-blk GHSA-fgm4-mv68-h344;
Dragonball virtio OOB in 4.3.0 notes), KVM itself has 41 guest-triggerable
CVEs since 2009 (KVM hardening talk) incl. a Project Zero AMD escape
(CVE-2021-29657). Docker's *packaging* (free local + metered cloud +
governance upsell) is a commercial push riding the real trend — adopt the
boundary on its merits, not the keynote. And a boundary is one layer:
supply chain, secrets handling, and policy still decide most outcomes.

## D. Standardize QEMU/KVM? (verdict: YES, as the lab primitive — with a hardening checklist)

**DECIDED 2026-11-04:** KVM (via QEMU) is this lab's standard isolation and
repro primitive. Rationale: operating since 2007, hardware boundary (guest
kernel bug ≠ host compromise — the exact property containers lack), every VM
a host process (cgroups/limits apply), sVirt/MCS confinement model, fully
FOSS, zero account, `/dev/kvm` already on the node, and — decisive for the
gateway stall — the guest kernel is **our choice** (7.1.9 family first, then
latest-kernel guests for the forbidden-on-host retest). Your instinct ("mucho
más difícil de hackear") is directionally right with the precise mechanism:
the attacker must beat hardware-assisted isolation + sVirt + a minimal device
model, versus one shared kernel syscall table in the container case. "Harder"
is documented (41 KVM CVEs in 15+ years vs a continuous container-escape
trickle), not absolute — VENOM (2015) was contained *by* sVirt, which is why
the checklist below is part of the decision, not an appendix.

Hardening checklist (verify each in T5 design; Artix/OpenRC has no SELinux by
default, so sVirt-or-equivalent is an open item, not an assumption):

1. MAC layer: libvirt + sVirt/SELinux if available on Artix; else AppArmor /
   strict seccomp + dedicated uid per guest — recorded explicitly, never
   assumed.
2. Minimal device model for job VMs (virtio only; no PCI/USB/passthrough);
   full q35 only for the repro guest that needs chipset fidelity.
3. No host mounts into untrusted guests (no virtiofs to sensitive paths);
   no `hostNetwork`-equivalent bridging into the host netns; dedicated
   isolated bridge/NAT for guest traffic.
4. Microcode + BIOS current (v2P2 per §B) before trusting the boundary
   against Sinkclose-class flaws.
5. Guest images pinned by digest, rebuilt from declarative config (never a
   pet VM); merge-back contract holds (only GitOps config returns).
6. Observability inside the guest (tcpdump/bpftool in the image) per the §A
   eBPF-gap note.

Revisit triggers: second node (placement changes everything); untrusted CI
contributors (reopens the kata gates, which stay deferred); Kata ≥4.4 with
the virtio-escape class closed + a shim-v2 speaker in our engine.

## Learning backlog (theoretical + hands-on, pending — your notes, kept)

- QEMU/KVM bare: guest build (7.1.9 family), cloud-init/declarative images,
  bridge networking, snapshot discipline.
- containerd + nerdctl evaluation (Kata-capable, Docker-Inc-free) — only if
  a Kata-class boundary is ever needed; NOT for the repro lane.
- gVisor `runsc` + Podman runtime registration (cheapest experiment, fits
  today's engine) — theory + hands-on.
- Firecracker via containerd shim (`firecracker-shim`) — theory + hands-on,
  workload isolation only (never host repro).
- sVirt-on-Artix feasibility check (part of T5 design, checklist item 1).

## Sources

- Docker: architecture (docs.docker.com/ai/sandboxes/architecture), isolation
  model (…/security/isolation), product/pricing (docker.com/products/docker-sandboxes),
  why-microVMs (docker.com/blog/…-sandboxes), HN engineer comment on the new
  VMM (news.ycombinator.com/item?id=49239751); Rye eBPF-gap note.
- FOSS matrix: Kata Limitations (Podman unsupported, #722), Kata hypervisors
  matrix, pipeopshq firecracker-shim, buyer guides (safeguard.sh, northflank,
  opencomputer.dev QEMU-vs-rest incl. ~2M-line figure, fly.io, msbiro ECB).
- Security: RHEL sVirt guide, KVM hardening talk (41 CVEs), NVD CVE-2021-3631
  (sVirt bypass), Project Zero CVE-2021-29657, 2026 Kata advisories
  (GHSA-fgm4-mv68-h344), textbookoflinux container boundary.
- This repo: `future-improvements/kata-containers-isolation.md` (§§3–5, 7–8),
  `hardware-inventory.md` (:54, :58, :69–71, :89–95), Engram 314/318/320
  (node hw, audit, XMP+UMA+BIOS plan), `odd/tasks/gateway-envoy-deep-fix.md` T5.
