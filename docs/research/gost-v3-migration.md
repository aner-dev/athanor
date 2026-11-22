# gost v3 migration — branch-only image/digest change (2026-11-22)

**Verdict: branch-only image/digest migration; the proxy interface is unchanged.** The v2 → v3 move in this branch changes exactly three values in `apps/media/gost/base/helm-release.yaml:39-41` — repository, tag and digest. Listener args, Service ports, probes, resources, `securityContext`, name overrides/labels, CNP and every consumer URL stay identical. Nothing is applied to a cluster: this is a design + manifest slice, and the rollout remains a separate human-gated step after independent verification.

## 1. Why the earlier "config break" claim was wrong

The stale claim said v3 is not a drop-in because CLI `-L`/`-F` was replaced by YAML/service config. Upstream v3 docs show the same command form as v2:

```text
gost -L http://:8080 -L socks5://:1080
```

YAML service config is **optional**, not mandatory. Our workload uses only `-L http://:8888 -L socks5://:1080` — no routes, chains, `-F` upstreams, or other advanced v2 constructs — so no YAML/ConfigMap rewrite is needed for this slice. Advanced v2 features such as `Routes`/`ServeNodes` would need conversion before a migration that used them; that conversion is not part of this design. The corrected dates:
- `ginuerzh/gost` v2 is maintenance-mode; its README points to the successor.
- `go-gost/gost` v3 is the active project; it is not deprecated.

## 2. Exact image pins

| Role | Pin |
|---|---|
| Current v2 (before this branch) | `docker.io/ginuerzh/gost:2.12.0@sha256:d4506de12cdd4c5977ee77ddcd4b9a50af32588da3c64f3207c047523a07fcc4` |
| Target v3 (this branch, branch-only) | `docker.io/gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67` |

`3.3.3` is the stable tag and `sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67` is the OCI **index** digest reported by the Docker Hub API. Pinning the exact digest is deliberate: upstream issue #919 (https://github.com/go-gost/gost/issues/919) records a bad CA bundle in images published 2026-10-21, so a mutable tag alone is not an acceptable supply-chain contract. The pinned digest is the vetted artifact; no image layers were pulled or inspected in this local slice.

## 3. What stays identical (the S5 interface)

- **Args:** `-L http://:8888 -L socks5://:1080` (`apps/media/gost/base/helm-release.yaml`), unchanged. The `8080` in the upstream example is documentation, not our port.
- **Service:** ClusterIP `gost`, ports `8888/TCP` (HTTP CONNECT) and `1080/TCP` (SOCKS5).
- **DNS/consumers:** `HTTP_PROXY=http://gost.media.svc.cluster.local:8888` used by Chaptarr (`apps/media/chaptarr/base/helm-release.yaml`), Radarr (`apps/media/radarr/base/helm-release.yaml`), Lidarr (`apps/media/lidarr/base/helm-release.yaml`), Beets (`apps/media/beets/base/cronjob.yaml`) and Transcribe (`apps/media/transcribe/base/cronjob.yaml`). No consumer file is edited.
- **Probes:** existing TCP sockets only — liveness on `8888`, readiness on `1080`. No HTTP health endpoint was found in v3, so there is no reason to swap probe type.
- **Resources:** Nano class, requests `50m`/`64Mi`, limits `100m`/`128Mi`; no cache, queue or resident index.
- **Security:** `runAsNonRoot: true`, `runAsUser`/`runAsGroup` `568`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `RuntimeDefault` seccomp, `automountServiceAccountToken: false`. The v3 image has no `USER` directive, so uid 568 must be supplied by the manifest — dropping it would silently change the runtime identity.
- **Labels/identity:** `fullnameOverride`/`nameOverride: gost`, so `app.kubernetes.io/name=gost` remains the CNP endpoint selector (`apps/media/gost/base/networking/cnp.yaml`).
- **Network policy:** media-family ingress only on `8888`/`1080`, egress `world:80/443` on the proxy only. No port, label or DNS drift is permitted.
- **Optional surfaces stay off:** v3 `-metrics :9000`, `-api :18080` and auth flags are opt-in and are **not** added; no new Service port, RBAC or secret appears in this slice.

## 4. Rollout and rollback gates (all future, none executed here)

1. Finish this branch's static slice: kustomize render, scoped kubeconform, scoped doc-links and `check-odd-plan` must all exit 0.
2. T5 independent verification with `Risk: item 3` against `odd/tasks/gost-v3-migration.md` Specs; no rollout authorization is implied by that verification.
3. Human reviews the image delta and authorizes a rollout slice. Only then can the branch be merged/reconciled by Flux; do not `kubectl apply` from this slice.
4. Rollout observation: HelmRelease `Ready`, single pod `Running` with both TCP probes green, then one consumer's proxied metadata request, then Chaptarr/Radarr/Lidarr/Beets/Transcribe. Watch for non-2xx CONNECT failures and DNS-resolution changes before widening.
5. Rollback: revert the three image fields to the v2 pin above in the same manifest; interface, CNP, Service and consumers are untouched, so no client change is needed. If a consumer had cached a bad proxy response, recycle only that consumer after the revert.

## 5. Runtime items still unverified under v3

These are **unknown**, not proven by YAML or by this document:

- v3 actually accepting the unchanged `-L http://:8888 -L socks5://:1080` argument sequence in the deployed image, and forwarding HTTP CONNECT plus SOCKS5 the way v2 did.
- Container start as uid/gid 568 with a read-only root filesystem and all capabilities dropped (no `USER` directive in the image).
- TCP probes being satisfied on both listeners; no HTTP health endpoint exists to strengthen them.
- DNS resolution path and Cilium behavior (`world:80/443` on the proxy, clients only to `media/gost:8888`) under the v3 binary.
- The pinned digest not carrying the issue #919 bad CA bundle: the digest was selected from registry metadata, but image contents were not pulled or tested here.
- No metrics, Web API or auth surface is exposed; this is an omission by design, not a measured runtime property.

## 6. Risk notes

- **Shared dependency (item 3):** one image pin sits in front of five consumers. A listener, port, label or DNS drift breaks all of them simultaneously; this is why T5 independent verification is mandatory before any rollout and why the interface is kept byte-for-byte identical.
- **Pinned dependency (item 5):** this bump moves the binary for every consumer at once. The exact digest mitigates tag drift; the unverified runtime list above is the residual exposure, and the rollback is the v2 pin revert.
- **No live claim:** nothing in this document authorizes `kubectl apply`, k3d, a VPS/host change, consumer edits or secret access. Machine evidence for this slice is offline validation only, recorded in `odd/gost-v3-migration/handoff/plan.md` and the Log of `odd/tasks/gost-v3-migration.md`.
