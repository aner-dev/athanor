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

- [x] T1 Register the two probe jobs in `tests/observability/expected-targets.yaml`
      (synthetic tier) — `grep simplex` returned 0 before this lane. Commit: ad3c2a1a8
- [x] T2 Metrics verdict: N/A proven, not assumed — `/proc/net/tcp6` in both pods shows `smp`
      on **5223 only** and `xftp` on **8443 only**. Commit: 54cd7d923
- [x] T3 Logs: the pillar was dead cluster-wide (exporter host did not exist; VictoriaLogs
      held 0 rows for 7 days while answering `200`). Host corrected against the live Service,
      which had also been renamed. Commit: 2ca4fd55d — proof by effect is post-merge.
- [x] T4 Traces: verdict N/A with reason (zero OTLP emitters cluster-wide) and reversal
      condition. Commit: 54cd7d923
- [x] T5 Alerts: group renamed to the `<app>.alerts` shape; `check-vmrules.sh` C5 then demanded
      an `up`-based down rule per inventory job, and the two now live with the synthetic plane.
      Commit: 961ff9a6a
- [x] T6 Dashboard `simplex-relay`: eight panels, every metric family queried live before being
      drawn. Commits: bf0c4f7b4, 4fa96529a
- [x] T7 Stale claim removed (`metrics-scrape` is the ingress half, not a dead key).
      Commit: 961ff9a6a
- [x] T8 `docs/guides/simplex-relay.md` section 8: the per-pillar table with a measured proof
      per row. Commit: 54cd7d923
- [x] T9 **S3, revised after measurement.** The rule proposed at spec time — FAIL
      `module: tcp_connect` + `role: service` — was **rejected**: four probes carry that shape
      and none of them flip when the shape is corrected, because their real blocker is
      Cilium egress (`10.42.128.58:9402` answers `0` in 60 µs from the blackbox netns). A gate
      demanding edits that fix nothing is worse than no gate. What landed instead is the
      contract section plus the coverage rules that make blindness visible.
      Commit: 4fa96529a
- [x] T10 **Dropped, moved to its own program.** "Open the lane and prove hubble flips to 1"
      was sized on the assumption that hubble was an isolated case; the census showed 45 of 54
      probes blind across ~9 namespaces. That is `odd/tasks/synthetic-probe-blindness.md`, with
      the measurement and the classification. Keeping it here would have hidden a fleet-wide
      defect inside a workload lane.

## Log


- **L1.** "1: ok perfecto, etnonces te sirve ese probe fallido para mejorar testing standard y/o
  agentic skills netshoot y mas? or rather does it DEMAND such improvement?"
  "2: abramos el lane de scrape obsevbaility. observability de Simplex chat server tiene que ser
  óptima documentada e integrada a todo el observability stack del cluster y la observability es
  bastante grande hay traces hay logs metrics etc así que tiene que ser un odd y lane bastante
  abarcativo y criterioso."
  "3: compacté, asi que no deberias tener problemas de seguir aca vos, no tenes garbage context
  jugandote en contra. Ejecutá todo."

- **L2.** The log pipeline defect was **already documented and parked**:
  `odd/tasks/otel-collector-exporter-paths.md:13` (2026-11-09) says the repo host "does not
  exist" and defers the fix because "turning them on changes how much telemetry the cluster
  stores". Two changes stacked on top of that note: the VictoriaLogs Service was renamed to
  `vlogs-server` (22 h old when this lane ran), which invalidated the very host the note
  proposed, and nobody re-measured. S1 takes the parked decision.
- **L3.** The stale comment in `apps/simplex/base/smp/helm-release.yaml` calling
  `athanor.io/metrics-scrape` "dead" was the same false claim the namespace-contract skill made
  and that #991 corrected. Two in-repo claims disagreeing, one of them load-bearing.
- **L4.** `scripts/check-vmrules.sh` C5 is why the two synthetic `up` rules exist: an inventory
  job needs a rule referencing `up{job="..."}`, which is a different question from
  `probe_success`. The gate was right and my first registration was incomplete.
- **L5.** **The census.** 45 of 54 probe series read 0 on 2026-11-26. Every one in the tens of
  microseconds (0.000060733 … 0.000089839), i.e. a local reject. `1.1.1.1:53` answers 0 in the
  same ~70 µs, so blackbox egress is default-deny and each probe needs its own lane. The nine
  that answer 1 all have one.
- **L6.** Proof that the layer model is real and not a story: the same target answers `1` as
  `smp.simplex.svc:5223` and `0` in ~70 µs as `http://smp.simplex.svc:5223/`, which is exactly
  what `role: service` builds for a `tcp_connect` module. That one measurement is
  `docs/conventions/scrape-contract.md` section 7.
- **L7.** A gate was proposed and then **withdrawn on evidence** (T9): a static FAIL for
  `tcp_connect` + `role: service` would have demanded four manifest edits that change no
  reading, because those four probes are egress-denied rather than mis-shaped. Recorded so the
  next session does not re-propose it.
- **L8.** The logs pillar had **three** defects, each hidden by the one before: (1) the exporter
  host did not exist (#995); (2) with the host fixed the endpoint still carried the full path that
  `otlphttp` appends `/v1/logs` to, so VictoriaLogs saw **zero** insert requests (#998); (3) with
  the path fixed the collector still produced nothing, because it runs as `uid/gid 65532` and
  `/var/log/pods` is `drwxr-x--- root root`.
- **L9.** The blocking line was an **explicit repo decision with a false premise**: the
  `podSecurityContext` comment read "PSS restricted (namespaces enforce) ... filelog only needs
  world-read bits on `/var/log/pods`". Measured: the namespace enforces **privileged**, and there
  are no world bits. Two in-repo claims, both wrong, one load-bearing.
- **L10.** Decision taken by the operator: keep `runAsNonRoot` and add
  `supplementalGroups: [0]`, recorded as **ADR-096 Amendment 2026-11-26** with the rejected
  alternatives (run as root; accept no logs). Proven before touching the DaemonSet with two
  throwaway pods on the same hostPath: without the group `TRAVERSE: denied`; with it, a real
  authelia log line. The pods were deleted after the measurement.
