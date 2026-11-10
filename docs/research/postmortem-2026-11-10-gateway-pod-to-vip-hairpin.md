# Postmortem — pod→Gateway L7 hairpin (2026-11-07 → 2026-11-10): the loopback backend that pods can never reach

**Status:** mechanism proven, falsifications recorded, genuine fix pending (upstream-paced). Workaround `#360` (`wait:false`) is temporal with a recorded revert condition.
**Severity:** all pod-originated traffic to Gateway L7 listeners (`:443`/`:80`) times out; north-south (host/browser → Gateway → pod) stayed green throughout. Visible victim: Forgejo runner `ls-remote` per job (~133 s timeout each) and `ImageRepository` scans (`dial 192.168.100.241:443 i/o timeout` since 11-02), which wedged `layer-05-apps` health checks and froze all app reconciliations.
**Canonical trackers:** `odd/tasks/gateway-envoy-repair.md` L31–L47 (this lane), `docs/research/cilium-gateway-l7-upstream-issue.draft.md` (upstream package, **human posts it — agent posting prohibited**), upstream `cilium/cilium#49784` (ours, open) + same-class `#39531`/`#44187`/`#47400`.
**What this doc is NOT:** a retelling of the Envoy→pod stall. That direction has three syntheses already (`gateway-envoy-postmortem.md`, `postmortem-2026-11-04-gateway-proxy-return.md`, `postmortem-2026-11-06-gateway-mark-clobber.md`) plus the `cilium-envoy-human-guide.md` drills. This doc covers the **opposite direction** (pod→Gateway), a different mechanism with a deceptively similar no-trace signature. Do not merge the two arcs.

## 1. The one paragraph to memorize

For every Gateway L7 frontend, Cilium programs the backend as `127.0.0.1:<proxy-port>` (the decoded Envoy proxy port — upstream PRs `#31503`/`#47164`; delivery is redirect/TPROXY, not routable DNAT). For host-network clients that redirect fires and the request arrives; for pod-network clients it never does — the SYN points at the pod's *own* loopback where nothing listens, dies with zero hubble/monitor trace and zero Envoy attempts (`upstream_cx_total 0`). Same timeout symptom as the Envoy→pod stall, opposite leg, opposite cause. If pod→VIP fails while host→same-VIP answers, check the backend column of `cilium-dbg service list` before anything else: `127.0.0.1:* (active)` on an L7LB entry is the fingerprint.

## 2. How we got here (pointers, not copies)

- **L31 (11-07):** post-power-cycle re-verify. S1 green 6/6 in 3–4 ms with datapath proof (`connect_fail 0`, `rq_success` restored). The L28 "es CÓDIGO" verdict is refuted in writing — it was a single sample taken inside the rollout window. Lesson recorded there: a code verdict never stands on one sample from an unsettled datapath.
- **L32 (11-07):** CI root cause isolated to the client side, same leg: runner daemon `ls-remote` against `ROOT_URL` times out after ~133 s per job; host and host-bridge containers answer in ms; pod→VIP/ClusterIP/node-IP all fail with no hubble trace. Runner registration proven clean (single entry), so the duplicate-runner hypothesis dies here. Hygiene (stale `FORGEJO-ACTIONS-*` containers, orphan `WORKFLOW-*` nets, runner restart) restored job execution but every job still fails at the same point.
- **L33 (11-07):** H1 (`bpf.hostLegacyRouting:true`, PR #290) discarded, not merely unproven: it was already measured live with zero effect alongside `bpf.tproxy:false` and `bandwidthManager.bbrHostNamespaceOnly:true` (all reverted), and it risks silently degrading pod congestion control (`EDT with BPF [BBR]` needs eBPF host routing). Rule: do NOT re-propose H1.
- **L34–L35 (11-07):** discrimination `(a)` vs `(b)` resolves to (b) — pods structurally cannot reach Gateway L7, not a policy artifact (open `toEntities: world` on 443/80/9444 still times out; the SYN never hits the datapath). L34's "no frontend" claim is **wrong and corrected in L35**: the `rg` matched no service names because `cilium-dbg service list` prints no names — the frontends exist and are active (`103 192.168.100.241:443 → 127.0.0.1:<proxy> (active)`). The surviving mechanism is the loopback backend (§1). Open second layer noted in L35: pod→`:9444` (real pod backend, no L7) also fails, a separate defect, not to be conflated.
- **L36 (11-07):** `clone_url` is not runner-configurable — it arrives in the task payload from `setting.AppURL` (`[server] ROOT_URL`); `[server] LOCAL_ROOT_URL` feeds only Forgejo-internal workers. No clean workaround exists while pod→Gateway L7 is broken (hostNetwork, /etc/hosts, ROOT_URL change all discarded with reasons).
- **L37–L40 (11-07, k3d `fix-gateway-envoy-repair` cluster):** clean-room bisect. Version axis 1.20.1/1.20.2/1.20.3 (same manifests, same probe `pod → Gateway ClusterIP:80`): **all FAIL**, plain-ClusterIP control OK — combined with prod reaching these listeners on 1.20.2/1.20.3 on 10-17, this is NOT a version regression. Config axis (one at a time, backend confirmed `(active)` before each probe): `bpf-lb-sock:true`+`hostns-only:false` still fails; `alpn/app-protocol:true` still fails; `masquerade:true`+`devices=eth0` still fails; `bpf-tproxy:true` inconclusive (L7 backend lost programming in-window, reverted rather than measured dirty). Lab bonus: host-vs-pod asymmetry replicates in k3d (normal pod timeout without trace; `hostNetwork` pod immediate refused), with the stated fidelity caveat (k3d programs no VIP; the transferable signature is the normal-pod timeout).
- **L43–L44 (11-07):** LANE-C green — CI runs end-to-end via literal ClusterIP knobs (`DEFAULT_ACTIONS_URL` + runner `--url` → `http://10.43.122.247:3000`, ClusterIP frozen via `service.http.clusterIP`, watcher `scripts/check-ci-fetch-route.sh`, east-west doctrine TIL `2026-11-07-east-west-clusterip-gateway-is-north-south-only.md`).
- **L45 (11-07):** registry lane **falsified live** and reverted (`git revert`, no rewrite): second `auths` entry syncs (`SecretSynced`) but the reflector still detours to the ROOT_URL-derived Bearer realm and times out. Forgejo demands the Bearer flow against the realm even with Basic creds — no client-side arrangement avoids the gateway. S3 genuinely waits on the gateway fix.
- **L46 (11-10):** downstream stall: `ImageRepository/portfolio-site` scan-failed since 11-02 wedges `layer-05-apps` (`wait:true`, 5 m timeout, `DependencyNotReady` storm) and blocks everything incl. post-merge `feat/qbittorrent-server`. Diagnosis: gateway L35, NOT portfolio-site. Human decision: no per-app exclusion (would delete live objects; wrong layer). Workaround merged: PR #360 (`wait:false` temporal with revert note) — **revert together with the genuine fix**.
- **L47 (11-10):** agent restart executed by the human (`rollout restart ds/cilium`), verified read-only: ~60 s EDS window (503/5 s, `connect_fail 2`) then S1 green stable 6/6; S3 red identical. Agent state is NOT the hairpin cause — TC/xDS rebuild leaves the L35 signature intact.

## 3. Discriminators (for the next occurrence)

| Observation | Meaning |
|---|---|
| `service list` L7 backend = `127.0.0.1:<port> (active)` + pod timeout, host OK | This hairpin. Stop; do not re-bisect versions. |
| `monitor -t drop` silent + Envoy `upstream_cx_total 0` for the flow | Attempt never reaches Envoy; not policy, not EDS. |
| Deterministic 5.0 s `503 upstream connect timeout` on **north-south** | The *other* arc (Envoy→pod) — see the 11-04/11-06 postmortems, not this doc. |
| `connect_fail` 0 + `rq_completed` growing on the north-south cluster | That leg is healthy; the break is elsewhere. |
| EDS flap counters (`none_healthy`, `membership_change`, `init_fetch_timeout`) during a restart window | Settling artifact, not evidence — re-measure after it settles (L28/L47 lesson). |

## 4. Do-not-retry list (measured, with pointer)

- Cilium downgrade; `bpf.tproxy` / `hostLegacyRouting` / `bandwidthManager` knobs (all zero-effect live, reverted) — L33.
- `git url.insteadOf` client-side (userinfo mismatch + scoped-auth 401) — L43.
- Registry second-`auths`-entry or any client-side scan fix (Bearer realm detour) — L45.
- Excluding an app from `layer-05` path (deletes live objects under `prune:true`) — L46.
- Envoy recreate / agent restart / upgrade as hairpin fixes (all leave the signature intact) — L8/L15/L16/L26/L47.

## 5. Open items (owner: human)

1. Post `docs/research/cilium-gateway-l7-upstream-issue.draft.md` to upstream (prohibited to agents; record the issue number in L41 and the Engram mirror on posting).
2. Revert PR #360 (`wait:false` → `wait:true`) together with the genuine gateway fix, not before.
3. If upstream asks for more matrices: the k3d recipe in the draft reproduces on defaults in minutes; `bpf-lb-sock`, version, and alpn/masquerade axes are already spent — do not re-run them, run what maintainers name.
