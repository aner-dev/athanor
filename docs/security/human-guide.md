# Athanor cybersecurity — human guide

Learn the whole setup end to end, then explain it to anyone — including a hirer looking at the homelab. Read in order; every claim links to the file that proves it.

## The 30-second pitch (quote this in interviews)

> "Athanor is a single-node GitOps Kubernetes homelab with a trigger-based security harness. Every PR gets static lint as a non-blocking signal; heavier scans run on the events that justify them, never on a timer that would cry wolf. Known risks are accepted in writing — with owner and reason — instead of hiding in a green dashboard. The one red item, a host-kernel CVE, is tracked as PENDING with a documented path to close it, because rebooting a single node is a full outage and that decision belongs to the operator, not to CI."

## Part 1 — The shape of the system

1. **One node, GitOps-driven.** Flux reconciles `main` only. What is not in git does not run; what is in `src/` never reaches the cluster (Flux paths never include it — ADR-074).
2. **Two exposure classes, no middle lane** (`docs/conventions/website-exposure.md`). Public = static read-only sites behind Cloudflare Tunnel + external-gateway. Private = everything with a session (media apps, consoles) on the tailnet only. A private app never gets a public route, "temporarily" is how credentials leak.
3. **Identity comes in layers.** Workloads get a dedicated ServiceAccount, `automountServiceAccountToken: false` unless needed, PSS `restricted` namespaces, Cilium default-deny with ingress only from the gateway Envoy. Secrets live in OpenBao, reach the cluster through ESO, and the contract file comes first (`contracts/contract.yaml` before any manifest).

## Part 2 — The order of operations (why tools never lead)

The repo runs SRE/DevSecOps in this order, and tools serve it — never the reverse:

| Step | What it means here | Concrete proof |
|------|-------------------|----------------|
| threat-model | OWASP Kubernetes Top 10 2025 mapped K01–K10, gaps named (K04 no engine — decision; K08/K09 deferred) | `docs/testing/security-cadence.md` mapping table |
| baseline-as-code | PSS, CNPs, digest pins, ESO contract — the secure shape is committed, not clicked | `apps/portfolio-site/base/` (namespace, CNP, route) |
| supply-chain | exact pins + digests; `trivy image` clean on minimal runtimes; cosign deferred with a recorded reason | `mise.toml` aqua pin, `fix-ci-trivy-helpers` history |
| shift-left | lint manifests before they reconcile: kube-linter every PR, kernel-range + trivy-config as path-gated SIGNALs | `.forgejo/workflows/pr-gate.yaml` |
| admin-run | heavy scans by a human on the events that justify them, recipes recorded | prowler recipe, pre-exposure trivy+kubescape pair |
| SLO | alerts on absence (`up == 0` never without `absent()` arm), heartbeat watcher | `check-vmrules.sh`, scrape contract |

## Part 3 — The cadence (what runs, when, why)

| When | What | Blocking? | Why this way |
|------|------|-----------|--------------|
| Every PR | kube-linter SIGNAL | No | zero extra cost, catches workload misconfig at the cheapest point |
| PR touching `apps/**` or the checker | `trivy-config-signal` (HIGH+CRITICAL, 183 targets) | No | findings depend on content; a new misconfig must light the signal (in review: `ci/trivy-config-signal`) |
| PR touching the kernel checker | `kernel-range-signal` | No | in CI it measures the runner, not the node — a proxy by construction |
| Nightly schedule | both SIGNALs always run | No | keeps probes from rotting on a quiet tree |
| Pre-exposure change (new public site, CNP/route/tunnel edit) | human runs `trivy config` + `kubescape scan framework nsa` on the slice | N/A (human) | minutes each, local-only; clean baselines on record |
| RBAC incident or workload with its own RBAC | prowler (`uv tool install --python 3.13`) | N/A (human) | 625 findings, most accepted-by-design; too noisy for automation |
| Only when a revisit trigger fires | re-evaluate gates/operators | Decision | 2nd public site · 3+ dynamic workloads · 2 admitted-bad-deploys · agents bypassing CI |

## Part 4 — Red by design (how to explain this without sounding negligent)

Three findings are open on purpose. The pattern is always the same: **risk named, reason written, owner clear, close-path documented.**

1. **Host kernel `7.1.9-artix1-2` vs CVE-2026-98432** (`docs/research/cybersecurity-host-operations.md`, PENDING). The fix exists (≥7.2.10/7.3) but needs a reboot = total outage, plus sysctl mitigations and a guest-KVM retest first. Tracked, not ignored.
2. **Two `trivy config` HIGHs** (`tests/security/trivy-config-accepted.yaml`). Executor image runs as root *on purpose* (CI needs to write into `/opt/mise`); the runner's `pods/exec` is namespace-scoped to its own job pods. Baseline entries, not suppressions — a third finding fails the signal, a fixed one goes STALE and gets pruned.
3. **Prowler FAILs.** Cluster RBAC wildcards and cloudflared probes accepted by design; kubelet checks unreachable. On-trigger only, because automating it would mail noise.

Hirer line: *"We don't chase zero findings; we chase zero unnamed risks."*

## Part 5 — Live demo script (5 read-only commands)

```bash
mise exec -- bash scripts/check-kernel-range.sh --kernel 7.1.9-artix1-2   # NEW: the PENDING kernel, on demand
mise exec -- bash scripts/check-trivy-config.sh                            # CLEAN: 2 findings, all accepted
bash tests/scripts/test-check-trivy-config.sh                             # 9/9 fixtures (RED probe included)
rg -l "external-gateway" apps/ | head                                     # public surface census
cat apps/portfolio-site/base/namespace.yaml                              # PSS restricted, zone labels
```

## Part 6 — Tough questions, short answers

- **Why no Kyverno/Gatekeeper?** Single operator, single node: PSS + CI lint cover the workload class; an engine is cost without a second developer to protect against. Recorded decision, revisit triggers attached.
- **Why no trivy-operator/Tetragon?** Measured cost: operator stacks approach ~2GB and concurrent scan jobs spike I/O on one disk — there is a public precedent of both operators taking a single-node cluster down at first sync. Deferred to Phase-4 behind triggers.
- **Single node = single point of failure?** Yes, and honestly: backups (Barman/Velero/Longhorn) and the 4-bucket taxonomy are the answer, not pretending otherwise.
- **What happens on a real incident?** November 2026 gateway datapath incidents built the triage muscle: symptom fingerprints, an 8-rung evidence ladder, and the rule that an empty `monitor --type drop` is not health. Diagnosis is a skill file; authoring stays in policy files.
- **Who can merge a security change?** The human. Agents do scoped slices; review is a fresh session; merge is a voice/chat token, never a UI click.

## Checklist — can you…

- [ ] Whiteboard the exposure split and defend the "no temporary public route" rule?
- [ ] Recite the cadence table and why each row is SIGNAL, human, or trigger?
- [ ] Explain all three red-by-design findings with reason + close-path?
- [ ] Run the 5 demo commands and narrate each output?
- [ ] Name the 4 revisit triggers that reopen the operator question?

## Next step

Sources behind every claim: `docs/security/index.md`. Agent briefing (commands, prohibitions, lesson order): `docs/security/agentic-guide.md`.
