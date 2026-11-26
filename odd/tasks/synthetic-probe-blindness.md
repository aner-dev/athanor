# Synthetic probe blindness — 45 of 54 probes read 0

> CLOSED 2026-11-26: 45 blind -> 3 (auth-vip intentional + personal-site x2
> target-down truthful), 54 -> 47 total series. Every other series repaired
> (lane opened, target corrected) or retired with reason, each proven in both
> directions. Commits: obs/probe-blindness lane, one per namespace.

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

- [x] T1 Census the blind set with its namespace and port, and classify each as (a) missing
      egress lane, (b) missing ingress label, (c) wrong target shape, or (d) target genuinely
      gone — a probe of a deleted Service must be removed, not "fixed". Commit: f
      → census below (## Census T1, 2026-11-26 17:56Z), committed as T1.
- [x] T2 Repair class (c) first: `module: tcp_connect` with `role: service` must become a
      `staticConfig` `host:port`. Four probes still carry it: cert-manager, external-secrets,
      trust-manager (×2 targets), stakater-reloader. Commit: f
      → done: + blocky dns_udp + cnpg webhook (tcp) + flux controllers (tcp) +
      rustfs (tcp); cnpg flipped 0->1 on shape alone (member lane existed).
- [x] T3 Open the egress/ingress lanes for the rest, one commit per namespace, each proven by
      `probe_success` flipping 0 → 1 from the blackbox netns before and after. Commit: f
      → done, 12 commits. Mechanism: pod athanor.io/scrape-target (blackbox egress
      key); (b) personal-site/portfolio-site ns labels; flux ns label owned by the
      FluxInstance patch (instance reverts live labels); cilium-operator needed
      toEntities:host + /metrics path.
- [x] T4 For every probe retired instead of repaired, delete both the VMProbe and its inventory
      row in `tests/observability/expected-targets.yaml` — a row for a probe that no longer
      exists is a second contract breach. Commit: f
      → done: qbit label (replicas:0), blocky :4000, openbao :8201, vmetrics :9443,
      ntfy http :8443 (replaced by ntfy-tls job), flux dead-svc instances; inverse
      breach closed (rows+rules for vlogs/vtraces/flux-operator/ntfy-tls).
- [x] T5 Raise the promotion condition for `SyntheticProbeBecameBlind`: once the debt is zero,
      the blindness count itself deserves an alert threshold. Commit: f
      → done: SyntheticProbeBlindDebt (blind count > 3 for 30m; 3 = auth-vip +
      2 personal-site truthful). Transition alert kept.

## Census T1 (2026-11-26 17:56Z, live VMSingle `vmsingle-athanor-metrics-db:8428`)

```
count(probe_success) = 54          count(probe_success == 0) = 45
```

Same totals as the program's opening measurement. The 9 healthy series are unchanged
(forgejo, ntfy:8080 ×3 jobs, simplex smp/xftp, ente-api). Durations are NOT all
microseconds any more — three fingerprints, each probed from the blackbox netns
(`port-forward svc/blackbox-exporter 19115:9115`, `GET /probe?target=&module=`):

| Fingerprint | Meaning (proven) |
|---|---|
| ~65 µs, `probe_success 0` | target the prober cannot parse (`role: service` builds `http://svc:port/` for `tcp_connect`/`dns_udp`) — shape defect (c). Measured on the 4 T2 probes' live shape. |
| ~1–4 ms, `status_code 0` | DNS resolves, TCP fails fast (nothing listening / no endpoints). Sub-case: `status_code 400` = reached, wrong scheme (`http_2xx` against a TLS port). |
| 5.0 s timeout | packet leaves blackbox, no answer: policy drop (egress/ingress), not a dead endpoint — every one of these targets has a Running pod behind a live Service. |

Per-series classification (`a` = missing egress lane = destination pod lacks
`athanor.io/scrape-target`, the only label the blackbox `toEndpoints` egress lane
matches on; live check 2026-11-26: ONLY forgejo/ntfy/ente/simplex pods carry it):

| # | job / instance | ns:port | fp | live state | class | fix |
|---|---|---|---|---|---|---|
| 1 | blackbox-auth-vip / `https://192.168.100.241/` | VIP:443 | 1.7 ms, **403** | VIP answers (retirement watcher, own rule) | intentional red | T5: exclude from debt count, keep watcher |
| 2–3 | blackbox-blocky / `blocky:4000`, `:53` | blocky | ~0.2 ms | `dns_udp` + `role: service` → unparseable URL shape | (c)+(a) | T2-shape: staticConfig `blocky.blocky.svc:53` only (`:4000` is HTTP API, not DNS — drop); T3-lane: label blocky pods |
| 4 | blackbox-cert-manager / `cert-manager:9402` | cert-manager | 65 µs live / 5 s correct-shape | pods Running, svc live | (c)+(a) | T2 staticConfig + T3 label |
| 5 | blackbox-cilium-operator / `cilium-operator:9963` | kube-system (headless) | 1.1 ms, status 0 | svc live, pod Running | (a) | T3 label; stage-2 risk: `GET /` on operator metrics may 404 → then (c) path |
| 6 | blackbox-cnpg-controller-manager / `cnpg-webhook-service:443` | cnpg-system | 1.5 ms, **status 400** | REACHED via http on TLS port; member lane `:9443` matches nothing probed | (c) | speak TLS or retarget `:9443`/metrics; lane as needed |
| 7 | blackbox-external-secrets / `...-metrics:8080` | external-secrets | 65 µs live / 5 s correct-shape | pods Running (webhook 641 restarts — see EXTRA) | (c)+(a) | T2 staticConfig + T3 label |
| 8–9 | blackbox-flux / `notification-controller:80`, `webhook-receiver:80` | flux-system | 5 s timeout | pods Running, endpoints live | (a) | T3 label flux pods |
| 10–11 | blackbox-flux-operator / `flux-operator:8080,:9080` | flux-system | 1.1 ms, status 0 | **Service has NO endpoints** (120d, superseded) | **(d) partial** | narrow selector to live `flux-system-flux-operator` svc; drop dead instances |
| 12–13 | blackbox-flux-operator / `flux-system-flux-operator:8080,:9080` | flux-system | 5 s timeout | live svc + pod Running | (a) | T3 label (same commit as d-fix) |
| 14–20 | blackbox-global-http-2xx ×7 | qbittorrent, ntfy:8443, personal-site, portfolio-site, x402, vlogs, vtraces | mixed | discovery twins of rows below | (see twins) | fix twin root cause; no separate edit |
| 21–22 | blackbox-hubble-relay / `:80`, `-metrics:9966` | kube-system | 5 s / 0.8 ms | pod Running 1/1, **65 restarts lastState Completed/0** (EXTRA, report only) | (a) | T3 label (shape already staticConfig) |
| 23 | blackbox-hubble-ui / `:80` | kube-system | 5 s timeout | svc+pod live | (a) | T3 label |
| 24 | blackbox-longhorn-ui / `longhorn-frontend:80` | longhorn-system | 5 s timeout | svc+pod live | (a) | T3 label |
| 25–26 | blackbox-ntfy / `:8080`=1, `:8443`=0 | ntfy | 400 on :8443 | REACHED, http-on-TLS | (c) | restrict probe to `:8080` (fixes global+standard `:8443` twins too) |
| 27–28 | blackbox-openbao / `:8200`, `:8201` | openbao | 5 s timeout | active svc live | (a) | T3 label; stage-2 risk on `:8201` semantics |
| 29–35 | blackbox-probe-standard ×7 | (same 7 as global) | mixed | discovery twins | (see twins) | fix twin root cause |
| 36 | blackbox-reloader / `:9090` | kube-system | 65 µs live / 5 s correct-shape | svc live | (c)+(a) | T2 staticConfig + T3 label |
| 37–40 | blackbox-rustfs / `:9000` ×2 svcs, `:9001` ×2 | rustfs | 5 s timeout | pods Running | (a) | T3 label; stage-2 risk: S3 `GET /` → 403 needs expectation fix |
| 41–42 | blackbox-trust-manager / `:443`, `-metrics:9402` | cert-manager | 65 µs live / 5 s correct-shape | pods Running | (c)+(a) | T2 staticConfig + T3 label |
| 43 | blackbox-victorialogs / `vlogs-server:9428` | victorialogs (headless) | 0.9 ms, status 0 | pod Running, **not inventoried, no down rule** | (a)+inverse-breach | T3 label + add inventory row + rule |
| 44–45 | blackbox-victoriametrics / `:8080`, `:9443` | victoriametrics | 5 s timeout | svc live | (a) | T3 label; stage-2 risk on `:9443` scheme |
| 46 | blackbox-victoriatraces / `:10428` | victoriatraces (headless) | 1.2 ms, status 0 | pod Running, **not inventoried, no down rule** | (a)+inverse-breach | T3 label + add inventory row + rule |
| — | global+standard / `qbittorrent:8080` ×2 | media | 1 ms, status 0 | **deploy `replicas: 0` in repo (frozen pre-VPN), svc no endpoints** | **(d)** | remove `athanor.io/probe: blackbox` from qbit Service until it returns; probe is truthful, label is the lie |
| — | global+standard / `personal-site:8080`, `portfolio-site:8080` | personal-site, portfolio-site | 1–5 s | ns **lacks `metrics-scrape` label (repo AND live)** | **(b)**+(a) | add ns label + pod labels |
| — | global+standard / `x402-facilitator-testnet:8080` | finance-hub | 4.5 s | ns labelled, pods unlabelled | (a) | T3 label |

Class (b) at namespace granularity: ONLY personal-site + portfolio-site (repo
`namespace.yaml` files carry no `athanor.io/metrics-scrape`; every other target ns
has it). All other blinds are (a) pod-label egress, (c) shape/expectation, or (d).

EXTRA (report only, no fix without decision): `hubble-relay-5c5f7b5979-95kj4`
`restarts=65 lastState=Completed:0`; `external-secrets-webhook` 641 restarts. Both
invisible while their probes lied.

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
- **L2.** T1 census committed 2026-11-26 (lane obs/probe-blindness): 54/45 re-measured
  live, three fingerprints (65us shape-reject / 1-4ms fast-refuse+400s / 5s policy drop),
  per-series class table above. Corrections found while executing: flux-operator dead
  Service (d-partial, narrowed), qbittorrent replicas:0 (d, label retired), flux-system
  + personal-site + portfolio-site ns labels (b, the only three), ntfy :8443 TLS-only
  (c, new ntfy-tls job), blocky dns query_name NXDOMAIN by design (module fix).
- **L3.** Closed 2026-11-26: blind 45 -> 3, total 54 -> 47. Remaining: blackbox-auth-vip
  (intentional retirement watcher) + personal-site x2 (target ImagePullBackOff 7h+,
  probe truthful — registry lane). One commit per namespace + plane commits (T4
  inventory/rules, T5 BlindDebt alert > 3 for 30m, §7 number). Flux layers 02/03/05
  suspended + FluxInstance reconcile paused during verification; resume + merge order
  recorded in the PR. EXTRA (human lane, not fixed): hubble-relay 65 restarts
  Completed/0, external-secrets-webhook 64x restarts, personal-site image pull failure,
  unknown manager "app" reverting the cnpg VMProbe live at 19:16Z.
