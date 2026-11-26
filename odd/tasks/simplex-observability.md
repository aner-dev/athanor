# Simplex observability — full-plane onboarding

Onboard the simplex relay pair (`smp`, `xftp`) into every observability pillar the cluster
owns, with per-pillar proof by effect and an explicit N/A where a signal cannot exist. Also
close the standard gap that let a mis-formed probe read `0` forever without anyone noticing.

## Specs

- **S1.** "observability de Simplex chat server tiene que ser óptima documentada e integrada a
  todo el observability stack del cluster" — every pillar the cluster runs (metrics, logs,
  traces, alerts, dashboards) gets an explicit verdict for `simplex`, and the ones that apply
  are wired and proven, not declared.
- **S2.** "la observability es bastante grande hay traces hay logs metrics etc así que tiene que
  ser un odd y lane bastante abarcativo y criterioso" — the lane covers all pillars, and every
  pillar that ends as N/A carries a reason and a reversal condition, never a silence.
- **S3.** "te sirve ese probe fallido para mejorar testing standard y/o agentic skills netshoot
  y mas? or rather does it DEMAND such improvement?" — a probe that reads `0` against a healthy
  target must become **impossible to pass the local gates**, not just documented as a story:
  the standard gains the probe-path layers, the duration fingerprint, and a static checker rule
  that fails the defect statically.
- **S4.** "abramos el lane de scrape obsevbaility" — the `observability` zone must be able to
  reach every workload it is contracted to probe; `blackbox-exporter` reaching `kube-system`
  today does not, and `probe-hubble-relay` reads `0` because of it.
- **S5.** A merged app is inert until its activation line lands (`apps/kustomization.yaml`);
  proven true here (`apps/kustomization.yaml:40`), so no re-litigation.
- **S6.** The contract that owns the inventory is
  `tests/observability/expected-targets.yaml`: "If a job is not in that file, it is not part of
  the contract. If a job is in that file and does not exist, the contract is broken"
  (`docs/conventions/scrape-contract.md:11-13`). Both directions are checked here.

## Tasks

- [ ] T1 (route: parent) Register the two probe jobs in `tests/observability/expected-targets.yaml`
      (synthetic tier) — `grep simplex` currently returns 0, so the contract is broken today.
      Commit: f
- [ ] T2 (route: parent) Metrics verdict: record N/A with the measured reason (neither daemon
      exposes a metrics endpoint) and prove the reason, not assume it. Commit: f
- [ ] T3 (route: parent) Logs: prove collection by effect against VictoriaLogs for
      `namespace:simplex` (Tier 1 is automatic, so the proof is the query, not a manifest).
      Commit: f
- [ ] T4 (route: parent) Traces: verdict with reason + reversal condition (zero OTLP emitters
      cluster-wide; the daemons have no SDK). Commit: f
- [ ] T5 (route: parent) Alerts: rename the group to the `<app>.alerts` house shape
      (`docs/conventions/vm-crd-standard.md:105`) and pass `check-vmrules.sh`. Commit: f
- [ ] T6 (route: parent) Dashboard `simplex-relay` in the Grafana file-provider map, following
      `docs/guides/grafana-dashboards.md`. Commit: f
- [ ] T7 (route: parent) Remove the stale in-repo claim that `athanor.io/metrics-scrape` is a dead
      key (`apps/simplex/base/smp/helm-release.yaml:22-23`); it is live and gates the ingress.
      Commit: f
- [ ] T8 (route: parent) `docs/guides/simplex-relay.md`: the per-pillar table with proof lines and
      N/A reasoning (the artifact S1 asks for). Commit: f
- [ ] T9 (route: parent) **S3**: `docs/conventions/scrape-contract.md` gains the probe-path
      layers, the duration fingerprint and the two-direction proof rule; `check-scrape-labels.sh`
      gains a static rule that FAILs `module: tcp_connect` with `role: service` (the defect
      class), with a test. Commit: f
- [ ] T10 (route: parent) **S4**: the `observability` egress/ingress lane into `kube-system` for
      `blackbox-exporter`, proven by `probe-hubble-relay` turning from `0` to `1` — or the probe
      is retired with that decision recorded. Commit: f

## Log

- **L1.** "1: ok perfecto, etnonces te sirve ese probe fallido para mejorar testing standard y/o
  agentic skills netshoot y mas? or rather does it DEMAND such improvement?"
  "2: abramos el lane de scrape obsevbaility. observability de Simplex chat server tiene que ser
  óptima documentada e integrada a todo el observability stack del cluster y la observability es
  bastante grande hay traces hay logs metrics etc así que tiene que ser un odd y lane bastante
  abarcativo y criterioso."
  "3: compacté, asi que no deberias tener problemas de seguir aca vos, no tenes garbage context
  jugandote en contra. Ejecutá todo."
