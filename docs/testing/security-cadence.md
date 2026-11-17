# Security cadence

Oracle line: **testing = "does it work?" — security = "is it safe when it
works?"** (S7). Testing and security are adjacent but different practices;
this file covers the security side. Decided cadence also recorded in
[website-exposure.md ## Cadence](../conventions/website-exposure.md).

## Order of operations (SRE/DevSecOps, S8)

threat-model → baseline-as-code → supply-chain → shift-left → admin-run → SLO.
Tools serve the order; the order does not serve the tools (prowler-first
would have been inverted).

Baseline-as-code means: PSS restricted, CNP default-deny with `fromEntities`
ingress, dedicated ServiceAccount per workload, digest pins, ESO contract
for secret payloads.

## Evidence: website-security-foundation L9–L12

- **L9 — trivy `aqua:aquasecurity/trivy@0.76.1`.** `trivy config` on
  `apps/portfolio-site/base/` → CLEAN, 0 HIGH/CRITICAL misconfigs.
  `trivy image` on the portfolio-site image → 0 results (minimal
  static-web-server runtime, no tracked layers; secret scan clean).
  Verdict: tool proven, **NO gate wired**.
- **L10 — kubescape `aqua:kubescape/kubescape@4.0.16`.** Manifests:
  `scan framework nsa` → 100% compliance, 0 failed controls. Live
  (`--keep-local`, read-only): 66.24% — all findings outside
  portfolio-site (by-design platform privileges, bare-metal N/A controls,
  operator-only controls). Verdict: **ADMIN-RUN, NOT a gate** (red-on-main
  without an exception baseline).
- **L11 — prowler via `uv tool install --python 3.13`.** 625 findings =
  556 PASS + 59 FAIL + 10 MANUAL; FAILs are accepted design (cluster RBAC
  wildcards, T2-accepted cloudflared probes), MANUALs are unreachable
  kubelet/cluster-admin checks. Heaviest of the three; **NO pin** (uv-managed
  tool, no `mise install --locked` CI feed); recipe recorded, **on trigger
  only** (workload with its own RBAC, or an RBAC incident).
- **L12 + T6 — cadence.** Every PR: kube-linter SIGNAL (zero extra cost).
  Pre-exposure change (new public site, CNP/route/tunnel edit): admin-run
  `trivy config` + `kubescape scan framework nsa` on the slice. Prowler: on
  trigger only. Four revisit triggers: 2nd public site, 3+ dynamic
  workloads, 2 admitted-bad-deploys, agents bypassing CI.

## OWASP Kubernetes Top 10 2025 mapping

Source: <https://kubernetes-top10.owasp.org/> — 2025 is the current edition (2022 reshuffled; e.g. 2022-K02 was supply-chain, now dispersed across 2025 controls — cite the edition). Per-K pages:

- K01: <https://kubernetes-top10.owasp.org/2025/en/src/K01-Insecure-Workload-Configurations>
- K02: <https://kubernetes-top10.owasp.org/2025/en/src/K02-Overly-Permissive-Authorization-Configurations>
- K03: <https://kubernetes-top10.owasp.org/2025/en/src/K03-Secrets-Management-Failures>
- K04: <https://kubernetes-top10.owasp.org/2025/en/src/K04-Lack-Of-Cluster-Level-Policy-Enforcement>
- K05: <https://kubernetes-top10.owasp.org/2025/en/src/K05-Missing-Network-Segmentation-Controls>
- K06: <https://kubernetes-top10.owasp.org/2025/en/src/K06-Overly-Exposed-Kubernetes-Components>
- K07: <https://kubernetes-top10.owasp.org/2025/en/src/K07-Misconfigured-And-Vulnerable-Cluster-Components>
- K08: <https://kubernetes-top10.owasp.org/2025/en/src/K08-Cluster-To-Cloud-Lateral-Movement>
- K09: <https://kubernetes-top10.owasp.org/2025/en/src/K09-Broken-Authentication-Mechanisms>
- K10: <https://kubernetes-top10.owasp.org/2025/en/src/K10-Inadequate-Logging-And-Monitoring>

| K | Title (2025) | Coverage |
|---|---|---|---|
| K01 | Insecure Workload Configurations | Covered (PSS restricted, dedicated SA, kube-linter SIGNAL, trivy config CLEAN) |
| K02 | Overly Permissive Authorization Configurations | Partial (dedicated SA + `automountServiceAccountToken: false` per L8; cluster RBAC accepted-by-design per L11 — prowler on trigger) |
| K03 | Secrets Management Failures | Covered on mechanism (ESO + OpenBao contract, `secrets/contract.yaml` first) — no dedicated audit pass |
| K04 | Lack Of Cluster Level Policy Enforcement | Gap — no Kyverno/Gatekeeper; explicit non-goal (PSS + CI lint instead, engine decision recorded) |
| K05 | Missing Network Segmentation Controls | Covered (CNP default-deny, zero-trust smoke matrix) |
| K06 | Overly Exposed Kubernetes Components | Partial (public/private split + tunnel + external-gateway rule; no component-exposure scan in cadence) |
| K07 | Misconfigured And Vulnerable Cluster Components | Partial (kube-linter SIGNAL + admin-run trivy/kubescape; no wired gate) |
| K08 | Cluster To Cloud Lateral Movement | Gap (no cloud-IAM mapping in baseline) |
| K09 | Broken Authentication Mechanisms | Gap — deferred (OIDC-day; static public sites expose no auth surface) |
| K10 | Inadequate Logging And Monitoring | Partial (heartbeat watcher live; L6 rows + rules row planned, smoke fail-open gap open) |

Supply-chain slice (dispersed across 2025 controls; ex-2022-K02): digest pins + trivy image clean; missing:
cosign signing, runtime `trivy-operator`/Tetragon — Phase-4 deferred behind
the same revisit triggers.

## Wire: no gate, install: no operator

This slice wires no gate and installs no operator. No trivy-operator, no
Tetragon/Falco, no Kyverno/Gatekeeper — engine additions stay deferred until
a revisit trigger fires. Do not re-litigate without one.

## Wire (cybersecurity-agentic-harness): kernel-range SIGNAL (proxy)

`kernel-range-signal` (checker `scripts/check-kernel-range.sh`, baseline
`tests/security/kernel-range.yaml`) reports whether the measured kernel
falls in a known-vulnerable range (pilot: CVE-2026-98432, `6.19 <= v < 7.2.10`).
It is a SIGNAL (`continue-on-error: true`), never a gate: in CI it measures
the runner kernel, not the node, so it is a proxy by construction.
Promotion to GATE requires a node-kernel measurement path (hostPath,
node-exporter, or admin-run) plus its own baseline file — a separate change.
Schema for URL-to-report triage: `docs/research/cve-2026-98432-audit.md` §6.
Índice curado de fuentes y prácticas (estándares, por qué cada decisión, mapa del repo): `docs/security/index.md`.

## Wire (trivy-config-signal): IaC misconfigs over `apps/**` as SIGNAL

`trivy-config-signal` (checker `scripts/check-trivy-config.sh`, baseline
`tests/security/trivy-config-accepted.yaml`) runs `trivy config
--severity HIGH,CRITICAL` over `apps/` and reports findings not covered by
the baseline. Trial 2026-11-17 (trivy 0.76.1): 183 targets, 0 CRITICAL, 2
HIGH — both accepted by design (`DS-0002` executor-image root, `KSV-0053`
runner `pods/exec`; reasons in the baseline file). It is a SIGNAL
(`continue-on-error: true`), never a gate: NEW = fix or accept with reason,
STALE = prune the entry. Promotion to GATE is a separate slice with its own
trial — never an edit to the flag below in passing.
