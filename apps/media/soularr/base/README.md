# soularr — Lidarr↔slskd bridge, CONFIGURED AND IDLE (`media` namespace)

The accepted bridge (S1) between Lidarr and slskd: read Lidarr's **wanted** list,
search **slskd**, let slskd download, then ask Lidarr to import the result
(`DownloadedAlbumsScan`). Upstream is a Python script plus a supervisor shell loop
— no chart, so the chartless app-template vehicle applies
(`helm-release.yaml:15-18`).

**It is configured, not working, and that is the intended state.** Lidarr is L3b
and does not exist in this cluster yet, so each interval reaches nothing and logs a
failed sync (`helm-release.yaml:20-25`). Because upstream's `run.sh` is a
supervisor loop — run `soularr.py`, sleep `SCRIPT_INTERVAL`, repeat
(`:112-115`) — a child that fails to sync is a **log line**, not a `CrashLoop`:
the failure to watch for is silence, or the absence of that line. The envelope, the
shared download view and the contract wiring are what this slice proves; the lane
that owns Lidarr's half switches the loop on.

- ODD: `odd/tasks/soulseek-lane.md` (S1 accepted bridge, S3 idle acceptance).
- Companion: `apps/media/slskd/base/README.md` (the daemon this pod talks to).
- Wired from `apps/media/production/kustomization.yaml:21`.

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via the shared OCI pin (`helm-release.yaml:9-18`) | ADR-113: images only upstream, nothing to vendor; CRD class 3 (verified-absent) |
| Image | `ghcr.io/mrusse/soularr:1.2.3` + digest (`helm-release.yaml:86-94`) | highest tag read at authoring; Docker Hub carries `v`-prefixed tags, ghcr the untagged form — the digest is the pin |
| Strategy | `Recreate` (`helm-release.yaml:35-38`) | `/downloads` is a RWO claim: the attach is exclusive even read-only, so a surge pod would deadlock on the volume instead of helping |
| Identity | `568:568`, `fsGroup: 568` (`OnRootMismatch`) (`helm-release.yaml:182-195`) | the same identity as slskd, deliberately: a shared filesystem view with two uids is how reads start failing on a umask change nobody traced |
| Runtime config | `/data/config.ini`, rendered on every start into an `emptyDir` (`helm-release.yaml:40-82`, `:151-159`) | the file is a pure function of git + the contract, so it needs no volume, no snapshot and no restore drill |
| Downloads view | `/downloads` = `subPath soulseek/complete` of `qbittorrent-data`, **read-only** (`helm-release.yaml:160-169`) | least privilege that satisfies "shared view": soularr inspects what landed, it never writes media |
| Cadence | `SCRIPT_INTERVAL=3600` (`helm-release.yaml:96-101`) | S1 caps the bridge poll at ≤3600 s; the hour also keeps an idle loop from writing the same failed-sync line every 5 minutes into the log pipeline |
| Probes | none, all three disabled (`helm-release.yaml:112-128`) | probe exemption, below |
| Exposure | no Service, no route, no ingress lane (`helm-release.yaml:146-149`, `networking/cnp.yaml:10-16`) | nothing calls soularr; its interface is outbound |
| Egress | slskd API on 5030 only (`networking/cnp.yaml:17-29`) | a lane to a Service that does not exist reads as a working integration and cannot be distinguished from one (`:30-34`) |
| Resources | 50m/128Mi → 500m/512Mi (`helm-release.yaml:135-144`) | two HTTP calls per interval idle; the ceiling is for the JSON/DB work on a large wanted list once the loop is live |

## Config: rendered every start, never stored

`base/config/config.ini.tmpl` is the **reviewable shape** of `/data/config.ini`,
not the runtime file (`config.ini.tmpl:1-13`). An init container runs
`/templates/render-config.py <template> /data/config.ini` before the main container
starts (`helm-release.yaml:40-57`).

- **`__NAME__` tokens come from the environment.** Every `__UPPER_SNAKE__` token is
  replaced by `$NAME`, narrowly matched so nothing else in the template can be
  mangled (`render-config.py:29`, `:32-45`).
- **A token whose variable is unset renders empty and is reported on stderr** —
  `render-config: LIDARR_API_KEY is unset, rendered as empty`
  (`render-config.py:57-58`). Failing there instead would make the pod unstartable
  for a legitimate reason (no Lidarr yet).
- **Non-zero exit only on I/O problems**, so a bad template fails the init container
  rather than starting soularr against a half-written file
  (`render-config.py:16-19`, `:48-51`).
- **Atomic replace, mode 0640** (`render-config.py:60-70`): a reader never sees a
  partial INI, and the file is not group/world-readable.
- The two files are shipped as a `ConfigMap` generated from real files
  (`kustomization.yaml:21-28`, mounted read-only at `/templates`,
  `helm-release.yaml:170-176`) with `disableNameSuffixHash: true` because the
  HelmRelease references the ConfigMap by name (`kustomization.yaml:17-20`). Real
  files, not inline YAML blobs, so the renderer stays syntax-checkable and
  exercisable outside the cluster.

**Why this instead of a ConfigMap or an ExternalSecret holding the file.** A
ConfigMap is not a secret store (`config.ini.tmpl:5-7`); putting the whole file in
an `ExternalSecret` would move the non-secret shape out of git, and an
unreviewable config file is worse than twenty lines of renderer
(`render-config.py:4-8`). `/data` is an `emptyDir`
(`helm-release.yaml:151-159`): nothing to inherit, nothing to drift, no Longhorn
volume, no backup obligation.

Secrets enter only through env: `SLSKD_API_KEY` is projected from the **slskd
payload's** Secret `media/slskd-secrets`, key `API_KEY`
(`helm-release.yaml:59-68`, `config.ini.tmpl:26-29`) — one payload, one rotation, no
second copy of the same credential and therefore no second thing to rotate.
`LIDARR_API_KEY` is deliberately **not** projected (`helm-release.yaml:69-71`); the
Lidarr key arrives with L3b, in whatever payload that workload owns.

## The shared view

`/downloads` is `qbittorrent-data`, `subPath: soulseek/complete`, `readOnly: true`
(`helm-release.yaml:164-169`) — the exact directory slskd writes
(`apps/media/slskd/base/helm-release.yaml:183-185`), same claim, same `568:568`
identity. Two different mount shapes on the same claim is not an inconsistency:

- **slskd mounts the claim whole** at `/data` because a `subPath` mount returns
  `EXDEV` on `link(2)`, which would break the hardlink import
  (`apps/media/slskd/base/helm-release.yaml:292-303`).
- **soularr mounts one directory read-only**, so it cannot write and cannot
  hardlink from here at all — the `EXDEV` constraint belongs to the writer, and a
  reader never needs the rest of the tree.

**Path semantics worth knowing before debugging.** `config.ini` configures *each
peer in its own container*: `[Slskd] download_dir = /data/soulseek/complete` is the
path **inside slskd**, and `[Lidarr] download_dir = /data/soulseek/complete` is the
path **inside Lidarr** (`config.ini.tmpl:18-20`, `:32-33`). soularr's own
`/downloads` mount is not referenced by the template.

## Cadence

`SCRIPT_INTERVAL=3600` (`helm-release.yaml:100-101`). S1 caps the bridge's poll at
≤3600 s, and an hour is also the right idle cadence: soularr's only observable
output while idle is one failed-sync line, and the upstream 5-minute default would
put 288 identical lines per day into VictoriaLogs for a loop that cannot succeed
until L3b lands. `stalled_timeout = 3600` (`config.ini.tmpl:35-36`) is upstream's
own guard against waiting forever on a stalled transfer and is unrelated to the
poll interval.

`disable_sync = False` is left at upstream's default on purpose
(`config.ini.tmpl:21-23`): with Lidarr absent nothing would be synced anyway, and
turning it off would hide the very failure T3 wants to see in the logs.

## Probes: exemption, deliberate

All three probes are disabled (`helm-release.yaml:122-128`) with the reason in the
manifest (`:112-121`). There is **no endpoint to probe**: the container is a
supervisor loop whose child process legitimately does not exist between intervals,
and the only HTTP surface is the deliberately disabled web UI. A liveness probe
would have to test either "bash is alive" — true even when every sync fails, i.e.
useless — or `pgrep soularr.py`, which is false between intervals and would restart
a healthy pod on a schedule.

**The observable is silence in the logs, and VictoriaLogs sees it.** A pod that
never logs its interval line is the incident; a probe that always passes would only
make it harder to notice.

## The Lidarr coupling (L3b) — read this before authoring Lidarr

The loop is half a system. L3b cannot land Lidarr without honouring four
constraints, three of which are already written into this envelope:

1. **Same claim, mounted the same way.** Lidarr mounts `qbittorrent-data` at `/data`
   as **one** mount — no `subPath` — so `link(2)` works across
   `/data/soulseek/complete` → `/data/media`
   (`config.ini.tmpl:18-20`, `apps/media/slskd/base/helm-release.yaml:292-303`).
2. **`download_dir` is `/data/soulseek/complete` *inside the Lidarr container***,
   which is what `config.ini.tmpl:20` already declares. A path that only exists in
   soularr's or slskd's namespace makes every import fail with
   `path does not exist`.
3. **Same `568:568` + `fsGroup` identity**, because the files are written by slskd
   with `umask 002` (`apps/media/slskd/base/helm-release.yaml:109-110`).
4. **One addition this slice still cannot make**: `LIDARR_API_KEY`. The egress
   lane `soularr → lidarr:8686` is now open (`networking/cnp.yaml`, 2026-11-14,
   when Lidarr actually landed — measured first as a *timeout*, because policy
   DENY reads like one); Lidarr's own CNP already allows the family on 8686, so
   that half is closed. The key is not: `apps/media/lidarr/` carries no
   `security/` and `media/lidarr-secrets` does not exist, so there is nothing to
   project — a `secretKeyRef` against a missing Secret would turn this pod's
   honest timeout into a `CreateContainerConfigError`. Follow prowlarr's
   precedent: a `k8s/media/lidarr` payload with `api_key` (app-minted on first
   boot, generator `preserve`) plus the `secretKeyRef` here, in one diff.

## Exposure: none, by decision

No `Service` and no `HTTPRoute` (`helm-release.yaml:146-149`;
`networking/kustomization.yaml:4-7` ships only the CNP). `WEBUI_ENABLED=false`
(`helm-release.yaml:102-107`): the optional web UI is a second listening surface
with its own port and no consumer here. Turning it on is a **UI decision** — route,
`ReferenceGrant` and a CNP ingress lane — never a side effect of the bridge landing.

On the policy side that is consistent: the CNP has no `ingress:` key at all (absent,
not empty) and no probe lane, since probes are disabled
(`networking/cnp.yaml:10-16`). Its single egress lane is slskd on 5030 in this
namespace, matched by namespace-prefixed name labels (ADR-040); DNS is inherited
from the cluster-wide baseline and never duplicated here.

## Verification

Acceptance is by effect, not by manifest shape. The ladder that gates a diff in this
directory (`odd/tasks/soulseek-lane.md` §Checks): `scripts/validate-kustomize.sh`
(L1 build, including the generated `soularr-config` ConfigMap),
`scripts/validate-kubeconform.sh` (L2/L3), the `scripts/check-values-subset.sh`
GATE (every value key must exist in the app-template schema), and
`scripts/check-base-integrity.sh --base forgejo/main` before any push. soularr has
no `ExternalSecret` of its own, so it contributes no `remoteRef` to
`scripts/validate-secrets-contract.sh` — it only consumes the Secret slskd owns, in
the same namespace.

Post-merge acceptance is **T3, with no downloads**: the renderer's stderr shows the
config written and the Lidarr key reported as unset, `/data/config.ini` exists with
`[Slskd] host_url = http://slskd.media.svc.cluster.local:5030`, the pod stays
`Running` across at least one interval while logging a failed Lidarr sync, and
`/downloads` lists the same entries slskd sees under `/data/soulseek/complete`.
Restarts are not incidents here: the config is rebuilt on every start.
