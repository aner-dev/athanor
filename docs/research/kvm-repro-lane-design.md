# KVM Repro Lane — Design (T3/S3, design-only)

Status: DESIGN ONLY — no VM built, no image downloaded, no k3d, no kubectl,
no push, no merge. Builds only on second authorization after all three
gates pass in order (per `odd/tasks/datapath-debug-harness.md` T3):
(1) KVM present — GREEN (`ls /dev/kvm` exists, human 2026-11-06);
(2) capacity PASS — GREEN (4c/8G vs headroom, snapshot in sync);
(3) recurring need — GREEN (3 episodes: 11-02 L7 outage, 11-04 proxy-return, 11-06 relapse).

## (a) Base image choice

Target: same kernel 7.1.9 family as the node — `7.1.9-artix1-2`
(`docs/guides/future-improvements/kata-containers-isolation.md:129`).
Rationale: datapath repros are kernel-sensitive (TPROXY marks, BPF
generations, conntrack flags); a different kernel invalidates the repro.
Pick an Artix/OpenRC-based guest image in the 7.1.x series so init
(OpenRC, no systemd units) and module layout match the node
(`docs/guides/hardware-inventory.md:3-24` notes Artix + OpenRC context).
Pin the exact image digest at build time; record `uname -r` of guest vs
node in the build log and FAIL the lane if families diverge.
TO-VERIFY on the node (human, live): `uname -r` — confirms the checked-in
`7.1.9-artix1-2` string is still current before any image is pulled.

## (b) Fixture portability from the k3d harness

The k3d-local-dev loop already produces portable fixtures
(`.agents/skills/k3d-local-dev/SKILL.md`, Execution Steps 3-5):

- Carries over VERBATIM: `cilium-dbg preflight validate-cnp` gate results
  and method (Decision Gates table); `flux diff` before `flux reconcile`
  discipline (Steps 3-4); SOPS age-key via env/tmpfs only, never a repo
  file (Step 5); dedicated kubeconfig per lane, never default context
  (Step 1); `kube-proxy-free` Cilium values shape when relevant.
- Must be REBUILT for KVM: the k3d `rancher/k3s:v1.34.5-k3s1` create line
  (Step 1) becomes a QEMU/KVM guest definition (qcow2 + cloud-init/OpenRC
  equivalent); `cilium install --version 1.20.3` flags must drop the
  k3d-only workarounds (explicit `k8sServiceHost=127.0.0.1` loopback,
  truncated cluster-name) and use the guest's real API endpoint; the
  N=3 instant-cluster ceiling (Decision Gates) does not transfer — one
  4c/8G guest at a time fits the headroom below, two does not.
- Capacity anchor (deltas cite file:line): workload budget 8000m/28Gi and
  absolute caps 7000m/24Gi (`docs/conventions/hardware-limits.md:44-68`);
  VM-plane snapshot requests 1100m/2.00Gi, headroom 6900m/26.00Gi
  (`docs/guides/capacity-vm-plane.md:17-27`). A 4c/8G guest consumes
  ~58% of CPU headroom and ~31% of memory headroom — fits once, not twice
  concurrently; host-level job pressure (podman on the node) is outside
  pod accounting per the capacity-analyst caveat
  (`.agents/skills/capacity-analyst/SKILL.md:28-34`).

## (c) Merge-back contract

ONLY GitOps config merges back: Helm values, CNPs, Kustomize overlays —
through the normal branch → PR → Flux reconcile path, validated by the
k3d lane first. Live state NEVER merges: BPF pins, conntrack entries,
processes, iptables runtime counters stay in the guest. Their only output
is triage runbooks: each validated finding becomes a step in
`gateway-upstream-triage` (first consumer — EDS → per-curl delta →
fresh-sport CT watch → filtered monitor → ss owner → iptables counters →
`ip route get ... iif` → bpftool generations), or a TIL under
`docs/til/`. A guest-tested `sysctl`/module/iptables tweak merges back
ONLY as a declarative manifest (or a follow-up decision per §(e)), never
as a dumped state blob.

## (d) Explicit non-design: kata containers

Kata containers are the wrong tool here. Kata isolates workloads inside
per-pod microVMs with their own guest kernel; this lane needs the
opposite — to REPLICATE the host (same kernel family, same TPROXY/BPF/
conntrack behavior) so host-class datapath faults reproduce. Kata hides
the host; the repro lane must be the host. No further analysis
(see `docs/guides/future-improvements/kata-containers-isolation.md` for
the deferred Kata-on-CI verdict, a separate decision).

## (e) Audit appendix: hand-managed vs GitOps-managed node config

| Item | Managed? | Evidence / follow-up |
|------|----------|----------------------|
| sysctl files (`/etc/sysctl.d/*`) | UNMANAGED (hand-set) | No sysctl manifest in repo (grep `sysctl` hits only runbook reads). DECISION-1: manage via GitOps or accept drift explicitly. |
| Kernel modules (`kvm_amd`, `r8169`, `vhost_net/vsock`, `usbhid` via load list per TIL `2026-06-24`) | UNMANAGED | Node facts measured live, not declared (`kata-containers-isolation.md:129-141`; `hardware-inventory.md:67`). DECISION-2: declare module set or accept. |
| Persistent iptables / `/etc/local.d/*.start` rules (incl. the 11-04 proxy-return rule) | UNMANAGED | Only `/etc/local.d/mount-shared.start` precedent in repo (TIL `2026-02-26-longhorn-mount-propagation-rshared.md:32`); proxy-return rule has no manifest. DECISION-3: codify or document as accepted drift. |
| Cilium Helm values, CNPs, Kustomize overlays | GITOPS-MANAGED | Reconciled by Flux; the only legal merge-back target (§c). |

Rule: each UNMANAGED row gets its own follow-up decision (manage it or
accept drift explicitly) — never silently absorb host state into GitOps.
