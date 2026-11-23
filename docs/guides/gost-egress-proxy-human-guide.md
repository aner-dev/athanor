# GOST egress proxy — operator guide

**Answer first:** the GOST forward proxy is deployed for the `media` family, not for the whole cluster. Its interface (`gost.media.svc.cluster.local:8888` plus label `app.kubernetes.io/name=gost`) is stable, and the v3 image pin is already merged into `forgejo/main` through PR #822. It is a plain HTTP CONNECT/SOCKS5 forwarder: it does **not** provide anonymity, it is **not** a Tor proxy, and it is **not** a general cluster egress gateway.

Continue the work only as a bounded closeout: observe the post-merge rollout and the five consumers, keep this guide current, and fix the two stale research statements. Do not widen the CNP or add a Tor chain without a real consumer and a security/leak-proof gate.

## Quick path

1. **Find the proxy:** `kubectl -n media get svc gost` → ClusterIP with `8888/TCP` (HTTP CONNECT) and `1080/TCP` (SOCKS5).
2. **Point a client at it:** set `HTTP_PROXY` and `HTTPS_PROXY` to `http://gost.media.svc.cluster.local:8888`, keep internal traffic in `NO_PROXY`, and give the client a same-namespace `toEndpoints` lane to `app.kubernetes.io/name=gost:8888`.
3. **Verify by effect:** an authenticated metadata lookup from the client pod returns `200` **and** the gost log shows `[http] <podIP> -> http://:8888 -> <host>:443`. Shape alone is not proof.
4. **Roll back if needed:** revert the three image fields in `apps/media/gost/base/helm-release.yaml` to the v2 pin. No consumer, Service, CNP or data change is needed.

## What exists today

| Component | Status on `forgejo/main` | Scope | Notes |
|---|---|---|---|
| [`apps/media/gost`](../../apps/media/gost/base/helm-release.yaml) | Deployed; v3 image merged in PR #822 (`21332f764`) | `media` namespace only | `gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`; listeners `-L http://:8888 -L socks5://:1080` |
| [`gost-cnp`](../../apps/media/gost/base/networking/cnp.yaml) | Deployed | Ingress from `media` pods only; egress `world:80/443` on the proxy | The one deliberately broad lane; DNS rides the cluster-wide baseline |
| [Miniflux sidecar](../../apps/miniflux/base/helm-release-gost.yaml) | Separate release in `apps/miniflux/` | `miniflux` namespace only | Same v3 pin as the media proxy, HTTP CONNECT only; app uses `http://miniflux-gost:8888`. **Not** the media proxy |
| [Tor HTTP CONNECT sidecar](../research/tor-http-connect-sidecar.md) | Design only | Future Miniflux slice | No Tor daemon, no Service, no leak proof. Anonymity claims are forbidden until E1 gates pass |
| Cluster-wide proxy | Not authorized | — | Needs a real consumer outside `media` and a security ADR; see the [scope decision](../research/gost-egress-scope-decision.md) |

Both older lanes (`feat/gost-v3`, `docs/gost-egress-plan`) are ancestors of `forgejo/main`; their worktrees are stale containers, not unmerged work.

## Why the proxy exists

ADR-122 standardises an in-cluster forward proxy for workloads that must reach external HTTP(S) APIs. The trigger was measured, not aesthetic: Cilium's `toFQDNs` is a cache fed by the L7 DNS proxy, and in this cluster that proxy was mute (`received=0`, empty cache). Policies that looked correct admitted no addresses, and metadata calls died with `EHOSTUNREACH` while DNS still resolved. The proxy resolves names outside that path, so the CNP only has to name one internal peer. Keep the old `toFQDNs` lanes for the day the datapath is fixed; the proxy is a bypass, not a replacement. Details: [the FQDN-mute TIL](../til/2026-11-16-cilium-fqdn-proxy-mute-forward-proxy.md).

## Stable interface (do not break this)

| Contract | Value |
|---|---|
| Service / DNS | `gost.media.svc.cluster.local:8888` (HTTP CONNECT), `:1080` (SOCKS5) |
| Selector | `app.kubernetes.io/name=gost` |
| Client env | `HTTP_PROXY` + `HTTPS_PROXY` → `http://gost.media.svc.cluster.local:8888` |
| `NO_PROXY` | `localhost,127.0.0.1,10.42.0.0/16,10.43.0.0/16,.svc,.local` |
| Client CNP | same-namespace `toEndpoints` to `gost:8888`; no `world` direct |
| Proxy CNP | ingress from `k8s:io.kubernetes.pod.namespace: media` on `8888`/`1080`; egress `world:80/443` |
| Runtime | one pod, `Recreate`, uid/gid 568, read-only rootfs, all capabilities dropped, Nano class (50m/64Mi → 100m/128Mi), no persistence |
| Probes | TCP sockets on `8888` (liveness) and `1080` (readiness); there is no HTTP health endpoint |

Do not couple clients to the image or to advanced v3 features. The useful extensibility is "stable DNS + label, replaceable backend".

### Runtime asymmetry to remember

- .NET apps (Lidarr, Radarr, Chaptarr) read the **uppercase** env trio on Unix.
- Python `requests` (Beets) prefers **lowercase**; that consumer sets both cases.
- Miniflux's Go fetcher needs both `HTTP_PROXY` and `HTTPS_PROXY`: Go chooses by URL scheme. Its OIDC/Authelia calls must be in `NO_PROXY` (`auth.athanor.local` and the pinned issuer IP), otherwise the proxy captures the login flow. At base `0891f0a2a` that fix lives on the `fix/miniflux-authelia-sso` branch, not yet merged.

## Consumers

| Consumer | Path | What it fetches through gost |
|---|---|---|
| Chaptarr | [`apps/media/chaptarr/base/helm-release.yaml`](../../apps/media/chaptarr/base/helm-release.yaml) | `api2.chaptarr.com` metadata |
| Radarr | [`apps/media/radarr/base/helm-release.yaml`](../../apps/media/radarr/base/helm-release.yaml) | `api.radarr.video`, TMDB |
| Lidarr | [`apps/media/lidarr/base/helm-release.yaml`](../../apps/media/lidarr/base/helm-release.yaml) | `api.lidarr.audio`, MusicBrainz |
| Beets | [`apps/media/beets/base/cronjob.yaml`](../../apps/media/beets/base/cronjob.yaml) | MusicBrainz metadata |
| Transcribe | [`apps/media/transcribe/base/cronjob.yaml`](../../apps/media/transcribe/base/cronjob.yaml) | External metadata/API calls |
| Miniflux | [`apps/miniflux/base/helm-release.yaml`](../../apps/miniflux/base/helm-release.yaml) | RSS feeds, via **its own** `miniflux-gost` sidecar |

Adding a new `media` client needs no change to the proxy CNP: the namespace-wide ingress lane already admits it. Add only the client's env trio and its own egress lane to gost.

## Verification

### Offline, safe to run from any checkout

```bash
bash tests/gost-v3-contract.sh
kubectl kustomize apps/media/gost/base
scripts/validate-kustomize.sh apps/media/gost/base
scripts/validate-kubeconform.sh apps/media/gost/base
```

The contract pins the exact manifest against [`tests/fixtures/gost-v3/helm-release.expected.yaml`](../../tests/fixtures/gost-v3/helm-release.expected.yaml) and asserts the CNP and all five consumer URLs. It reads no git history and touches no cluster.

### Live, read-only

```bash
kubectl -n media get deployment gost \
  -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
kubectl -n media get pods -l app.kubernetes.io/name=gost
kubectl -n media logs deploy/gost --tail=50
```

Expect the v3 digest above, one `Running` pod with both TCP probes green, and CONNECT lines for real client traffic. Then run one authenticated lookup inside each client pod and check the matching gost log line. On a k3d lane, target the **echo pod IP**, not a Service ClusterIP: k3d does not translate ClusterIP before the L3 policy check, so a ClusterIP verdict is untrustworthy.

### What has and has not been proven

| Evidence | Verdict |
|---|---|
| [v3 runtime evidence](../../odd/tasks/gost-v3-migration.md) in disposable k3d | PASS: uid 568, read-only rootfs (`rc=1`), `direct=200`, `http_proxy=200`, `socks5=200`, CNP `Validation OK!` |
| Production rollout after PR #822 merged | **Not measured by repo evidence** — run the live checks above |
| World egress, Tor chaining, leak-proof | **Unproven** — no Tor daemon or E1 leak test exists |
| gost metrics/alerts | **Gap** — no metrics or alerting proof; no dashboard |

## Post-merge evidence (2026-11-23)

- **Merge:** PR #838 merged; `forgejo/main` is `e01c4ed58547d05425bab77459444b41bd06580c`; `git merge-base --is-ancestor c89120f9… forgejo/main` = yes; 16/16 PR checks successful before merge.
- **Live read-only (`kubectl` context `athanor`):** gost Deployment image `docker.io/gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`; pod `gost-6f799799b6-rs5vt` 1/1 Running, 0 restarts. Log: TCP-probe EOFs on `:8888`/`:1080` (expected) plus successful CONNECT lines — Lidarr pod `10.42.30.240` → `api.lidarr.audio:443`, HTTP 200 from the pod; Radarr pod `10.42.61.41` → `api.radarr.video:443` (root URL returned 404, CONNECT established); Chaptarr pod `10.42.211.81` → `api2.chaptarr.com:443`, HTTP 200 via env/explicit lowercase proxy. Beets and Transcribe are CronJobs with no live pod; their env/CNP shape stays covered by the offline contract.
- **Miniflux sidecar v3 (2026-11-23):** PR #846 merged at `0c14d910c`; Flux reconciled in 50 s, the Deployment image is the same v3 digest, pod `miniflux-gost-84c544dc7-fmq55` Ready with 0 restarts, and an in-pod HTTP fetch through `miniflux-gost:8888` logged `<-> api.lidarr.audio:80`. The OIDC `NO_PROXY` values are unchanged. The binary warns that it cannot create `/.gost` on the read-only rootfs; forwarding still works.
- **Post-merge checks (no cluster):** `mise run testing:contract` → `probes: 7 | PASS 2 | SKIP 5 | FAIL 0 | verdict INCOMPLETE` (P3/P4/P5/P6/P7 need k3d/live — a real gap, not a regression); `mise run testing:workload` → `PASS 8 | FAIL 0 | INCOMPLETE 0`.
- These observations change neither the continue-only verdict nor the cluster-wide/Tor gates: neither is deployed or proven.

## Rollback

Revert the repository, tag and digest fields in [`apps/media/gost/base/helm-release.yaml`](../../apps/media/gost/base/helm-release.yaml) to:

```yaml
repository: docker.io/ginuerzh/gost
tag: 2.12.0
digest: sha256:d4506de12cdd4c5977ee77ddcd4b9a50af32588da3c64f3207c047523a07fcc4
```

Let Flux reconcile. Listeners, Service, labels, CNP and consumer URLs are identical, so no client edit is needed. If one consumer cached a bad proxy response, recycle only that consumer after the revert.

## Decision: should we continue?

**Yes — but only the closeout, not a new deployment phase.**

- **Do continue:** prove the merged v3 image is actually running, observe the five consumers, keep this guide as the operator entry point, and repair the two stale research lines that still say "v2 maintained" / "branch-only".
- **Do not continue as expansion:** no cluster-wide selector, no Tor daemon behind `gost.media`, no "anonymous proxy" claim, and no conversion of `:1080` into a shared SOCKS service. Each has a separate gate: a real out-of-media consumer plus a security ADR for cluster-wide, and remote-DNS/fail-closed/leak E1 tests for Tor. The [engine map](../research/proxy-engine-map.md) explains why the other candidates are different categories.

## Residual gates

| Gate | State | Owner / next action |
|---|---|---|
| Live v3 rollout + five consumers | Open | Read-only live check, then one authenticated lookup per consumer |
| Stale research statements | Open | Mark historical; this guide is the current operator view |
| Miniflux SSO proxy bypass | Open at base | Merge `fix/miniflux-authelia-sso`, then observe OIDC without proxy capture |
| gost metrics/alerting | Open | Decide whether a Nano proxy deserves a scrape; no proof today |
| Tor HTTP CONNECT sidecar | Design only | Run E1 remote-DNS, fail-closed, `SocksPort` auth and leak tests before manifests |
| Cluster-wide proxy | No trigger | Real consumer outside `media` + security ADR |
| Dangling Forgejo `PROXY_URL` | Separate debt | Repair or retire `socks5://egress-proxy.privacy…:9050` in its own slice |

## References

- [Scope decision: media-only vs cluster-wide](../research/gost-egress-scope-decision.md)
- [gost v3 migration design](../research/gost-v3-migration.md)
- [Proxy engine map](../research/proxy-engine-map.md)
- [Tor HTTP CONNECT sidecar design](../research/tor-http-connect-sidecar.md)
- [ADR-122 — L7 DNS/egress standard](../adr/122-l7-dns-egress-standard.md)
- [arr-forward-proxy tracker](../../odd/tasks/arr-forward-proxy.md) · [gost v3 tracker](../../odd/tasks/gost-v3-migration.md) · [Miniflux tracker](../../odd/tasks/miniflux.md)
