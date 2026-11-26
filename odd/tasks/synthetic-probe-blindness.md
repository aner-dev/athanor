# Synthetic probe blindness — 45 of 54 probes read 0

The synthetic plane is 83 % blind and has been for as long as nobody measured it. This is the
program that closes it. Discovered while proving the simplex relay's alerts
(`odd/tasks/simplex-observability.md`); recorded here because it does not belong in that lane.

## Specs

- **S1.** A probe that reads `0` against a healthy target is a **defect**, not a signal. Each
  one is either repaired (its lane opened, its target corrected) or retired with a recorded
  reason. No third state.
- **S2.** The repair is proven by effect, both directions, per
  `docs/conventions/scrape-contract.md` section 7. A probe flipped to `1` by editing a manifest
  and never re-queried does not count.
- **S3.** The census is measured, not estimated: every statement about how many probes are blind
  cites the query and the timestamp.

## The measurement (2026-11-26, live, VMSingle)

```
count(probe_success) = 54          count(probe_success == 0) = 45
```

Every blind series carried `probe_duration_seconds` in the **tens of microseconds** (measured
examples: 0.000060733, 0.000083547, 0.000089839, 0.000081303). That fingerprint is a **local
reject**, not a slow endpoint. `1.1.1.1:53` answers `0` in the same ~70 µs, so blackbox egress
is default-deny.

The nine healthy series, for contrast: `blackbox-forgejo`, `blackbox-global-http-2xx` on forgejo
and `ntfy:8080`, `blackbox-ntfy` on 8080, `blackbox-probe-standard` on the same two,
`blackbox-simplex-{smp,xftp}`, and `ente-api`. Every one has an explicit lane.

## Tasks

- [ ] T1 Census the blind set with its namespace and port, and classify each as (a) missing
      egress lane, (b) missing ingress label, (c) wrong target shape, or (d) target genuinely
      gone — a probe of a deleted Service must be removed, not "fixed". Commit: f
- [ ] T2 Repair class (c) first: `module: tcp_connect` with `role: service` must become a
      `staticConfig` `host:port`. Four probes still carry it: cert-manager, external-secrets,
      trust-manager (×2 targets), stakater-reloader. Commit: f
- [ ] T3 Open the egress/ingress lanes for the rest, one commit per namespace, each proven by
      `probe_success` flipping 0 → 1 from the blackbox netns before and after. Commit: f
- [ ] T4 For every probe retired instead of repaired, delete both the VMProbe and its inventory
      row in `tests/observability/expected-targets.yaml` — a row for a probe that no longer
      exists is a second contract breach. Commit: f
- [ ] T5 Raise the promotion condition for `SyntheticProbeBecameBlind`: once the debt is zero,
      the blindness count itself deserves an alert threshold. Commit: f

## Why it was invisible

Every synthetic down rule in the repo keys on `up{job="..."}`, which asks *is the probe running*,
not *is the probe answering truthfully*. A probe that runs and lies passes both. The two
coverage rules added in `odd/tasks/simplex-observability.md` T9 close the alerting half
(`SyntheticProbeBecameBlind` on the transition, plus a recorded census); closing the actual
blindness is this program.

## Log

- **L1.** Born from `odd/tasks/simplex-observability.md` T9/T10. The census, the duration
  fingerprint and the four probe-path layers live in
  `docs/conventions/scrape-contract.md` section 7; the operator's brief for the parent lane was
  "observability de Simplex chat server tiene que ser óptima documentada e integrada a todo el
  observability stack del cluster".
